import AppKit
import Combine
import XCTest
@testable import OverflowBar

@MainActor
private final class TestGuide: PermissionGuiding {
    var opens = true
    var showing = false
    var requests: [GuidedPermission] = []
    var returnedToApp = false

    func open(_ permission: GuidedPermission) -> Bool {
        requests.append(permission)
        showing = opens
        return opens
    }

    func followSettings() -> Bool { showing }
    func dismiss(returnToApp: Bool) {
        showing = false
        returnedToApp = returnToApp
    }
}

@MainActor
final class PermissionManagerTests: XCTestCase {
    func testClickOpensGuideAndGrantReturnsWithoutSkippingContinue() async {
        let guide = TestGuide()
        var trusted = false
        var registered: URL?
        let permissions = PermissionManager(
            checkAccessibility: { trusted }, checkScreenRecording: { false },
            registerApplication: { registered = $0 },
            promptForAccessibility: { XCTFail("Opening Settings should not stack a prompt over the guide") },
            guide: guide, pollInterval: .milliseconds(5))
        let suite = "OverflowBarTests.\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let gate = OnboardingGate(preferences: PreferencesStore(defaults: UserDefaults(suiteName: suite)!),
                                  permissions: permissions)
        XCTAssertFalse(gate.canUseMenuBar())
        XCTAssertTrue(guide.requests.isEmpty)
        permissions.request(.accessibility)
        XCTAssertEqual(guide.requests, [.accessibility])
        XCTAssertEqual(registered, Bundle.main.bundleURL)
        XCTAssertTrue(guide.showing)
        XCTAssertFalse(gate.finish())
        let granted = expectation(description: "Grant in System Settings")
        let observation = permissions.$accessibilityStatus.filter { $0 == .enabled }.sink { _ in granted.fulfill() }
        defer { observation.cancel() }
        trusted = true
        await fulfillment(of: [granted], timeout: 2)
        XCTAssertFalse(guide.showing)
        XCTAssertTrue(guide.returnedToApp)
        XCTAssertFalse(gate.canUseMenuBar())
        XCTAssertTrue(gate.finish())
        permissions.request(.accessibility)
        XCTAssertEqual(guide.requests.count, 1)
    }

    func testScreenRecordingIsOptInAndCanBeDismissedOrRetriedIndependently() async {
        guard #unavailable(macOS 27) else { return }
        let guide = TestGuide()
        var allowed = false
        let permissions = PermissionManager(
            checkAccessibility: { true }, checkScreenRecording: { allowed },
            registerApplication: { _ in XCTFail() }, promptForAccessibility: { XCTFail() },
            guide: guide, pollInterval: .milliseconds(5))
        XCTAssertTrue(guide.requests.isEmpty)
        permissions.request(.screenRecording)
        permissions.stopGuidance()
        XCTAssertFalse(guide.showing)
        XCTAssertTrue(permissions.accessibilityGranted)
        XCTAssertFalse(permissions.screenRecordingGranted)
        permissions.request(.screenRecording)
        let granted = expectation(description: "Screen Recording grant")
        let observation = permissions.$screenRecordingGranted.filter { $0 }.sink { _ in granted.fulfill() }
        defer { observation.cancel() }
        allowed = true
        await fulfillment(of: [granted], timeout: 2)
        XCTAssertEqual(guide.requests, [.screenRecording, .screenRecording])
        XCTAssertTrue(guide.returnedToApp)
        XCTAssertFalse(guide.showing)
    }

    func testRegistersRunningBundleBeforeFallbackPromptAndDetectsGrantWithoutReactivation() async {
        let guide = TestGuide()
        guide.opens = false
        var calls: [String] = []
        var trusted = false
        let permissions = PermissionManager(
            checkAccessibility: { trusted },
            registerApplication: { url in
                XCTAssertEqual(url, Bundle.main.bundleURL)
                calls.append("register")
            },
            promptForAccessibility: { calls.append("prompt") },
            guide: guide, pollInterval: .milliseconds(5)
        )
        let granted = expectation(description: "Delayed system grant")
        let observation = permissions.$accessibilityStatus.filter { $0 == .enabled }.sink { _ in granted.fulfill() }
        defer { observation.cancel() }

        permissions.request(.accessibility)
        XCTAssertEqual(calls, ["register", "prompt"])
        XCTAssertEqual(permissions.accessibilityStatus, .waiting)
        XCTAssertFalse(permissions.accessibilityGranted)

        trusted = true
        await fulfillment(of: [granted], timeout: 2)
        XCTAssertTrue(permissions.accessibilityGranted)

        trusted = false
        permissions.refresh()
        XCTAssertFalse(permissions.accessibilityGranted)
        XCTAssertEqual(permissions.accessibilityStatus, .idle)
    }

    func testARequestStillDeniedByMacOSOffersRecovery() async {
        let guide = TestGuide()
        let permissions = PermissionManager(
            checkAccessibility: { false },
            checkScreenRecording: { false },
            registerApplication: { _ in },
            promptForAccessibility: {},
            guide: guide, pollInterval: .milliseconds(1)
        )
        let timedOut = expectation(description: "System grant did not arrive")
        let observation = permissions.$accessibilityStatus.filter { $0 == .unavailable }.sink { _ in timedOut.fulfill() }
        defer { observation.cancel() }

        permissions.request(.accessibility)
        await fulfillment(of: [timedOut], timeout: 2)
        XCTAssertFalse(permissions.accessibilityGranted)
        XCTAssertFalse(guide.showing)
        XCTAssertFalse(guide.returnedToApp)
    }

    func testDismissingAndReopeningTheGuideCannotGrantAccess() async {
        let guide = TestGuide()
        let permissions = PermissionManager(
            checkAccessibility: { false }, checkScreenRecording: { false },
            registerApplication: { _ in }, promptForAccessibility: { XCTFail() },
            guide: guide, pollInterval: .milliseconds(5))
        permissions.request(.accessibility)
        let dismissed = expectation(description: "Guide dismissed")
        let observation = permissions.$accessibilityStatus.first { $0 == .unavailable }.sink { _ in dismissed.fulfill() }
        defer { observation.cancel() }
        guide.showing = false
        await fulfillment(of: [dismissed], timeout: 2)
        XCTAssertFalse(permissions.accessibilityGranted)
        permissions.request(.accessibility)
        XCTAssertTrue(guide.showing)
        XCTAssertEqual(guide.requests, [.accessibility, .accessibility])
        permissions.stopGuidance()
        XCTAssertFalse(guide.showing)
    }

    func testGuideUsesSettingsWindowOnItsOwnDisplayAndAvoidsClipping() throws {
        func window(_ pid: Int, _ layer: Int, _ bounds: CGRect) -> [String: Any] {
            [kCGWindowOwnerPID as String: NSNumber(value: pid), kCGWindowLayer as String: layer,
             kCGWindowBounds as String: bounds.dictionaryRepresentation]
        }
        let screen = CGRect(x: -1440, y: 100, width: 1440, height: 900)
        let windows = [window(2, 0, screen), window(1, 24, screen),
                       window(1, 0, CGRect(x: -900, y: 170, width: 240, height: 160)),
                       window(1, 0, CGRect(x: -1100, y: 150, width: 700, height: 600))]
        let settings = try XCTUnwrap(PermissionGuide.settingsFrame(windows: windows, pid: 1, primaryHeight: 1080))
        XCTAssertEqual(settings, CGRect(x: -1100, y: 330, width: 700, height: 600))
        let size = CGSize(width: 360, height: 72)
        let origin = PermissionGuide.origin(size: size, below: settings, visible: screen)
        XCTAssertEqual(origin.x + size.width / 2, settings.midX)
        XCTAssertEqual(origin.y + size.height, settings.minY - 8)
        let low = settings.offsetBy(dx: 0, dy: -225)
        let guide = CGRect(origin: PermissionGuide.origin(size: size, below: low, visible: screen), size: size)
        XCTAssertTrue(screen.contains(guide))
        XCTAssertFalse(low.intersects(guide))
        let fallback = PermissionGuide.origin(size: size, below: nil, visible: screen)
        XCTAssertTrue(screen.contains(CGRect(origin: fallback, size: size)))
    }
}
