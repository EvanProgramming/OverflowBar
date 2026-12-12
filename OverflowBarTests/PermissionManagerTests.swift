import Combine
import XCTest
@testable import OverflowBar

@MainActor
final class PermissionManagerTests: XCTestCase {
    func testRegistersRunningBundleBeforePromptAndDetectsGrantWithoutReactivation() async {
        var calls: [String] = []
        var trusted = false
        let permissions = PermissionManager(
            checkAccessibility: { trusted },
            registerApplication: { url in
                XCTAssertEqual(url, Bundle.main.bundleURL)
                calls.append("register")
            },
            promptForAccessibility: { calls.append("prompt") },
            accessibilityPollInterval: .milliseconds(5)
        )
        let granted = expectation(description: "Delayed system grant")
        let observation = permissions.$accessibilityStatus.filter { $0 == .enabled }.sink { _ in granted.fulfill() }
        defer { observation.cancel() }

        permissions.requestAccessibility()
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
        let permissions = PermissionManager(
            checkAccessibility: { false },
            registerApplication: { _ in },
            promptForAccessibility: {},
            accessibilityPollInterval: .milliseconds(1)
        )
        let timedOut = expectation(description: "System grant did not arrive")
        let observation = permissions.$accessibilityStatus.filter { $0 == .unavailable }.sink { _ in timedOut.fulfill() }
        defer { observation.cancel() }

        permissions.requestAccessibility()
        await fulfillment(of: [timedOut], timeout: 2)
        XCTAssertFalse(permissions.accessibilityGranted)
    }
}
