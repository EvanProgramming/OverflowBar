import XCTest
@testable import OverflowBar

@MainActor
final class OnboardingFlowTests: XCTestCase {
    private var trusted = false
    private var suite = ""
    private var preferences: PreferencesStore!
    private var permissions: PermissionManager!
    private var gate: OnboardingGate!

    override func setUp() async throws {
        suite = "OverflowBarTests.\(UUID().uuidString)"
        preferences = PreferencesStore(defaults: UserDefaults(suiteName: suite)!)
        permissions = PermissionManager(checkAccessibility: { [unowned self] in self.trusted }, checkScreenRecording: { false },
                                        registerApplication: { _ in }, promptForAccessibility: {})
        gate = OnboardingGate(preferences: preferences, permissions: permissions)
    }

    override func tearDown() async throws {
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    func testUpdateKeepsCompletedSetupAndOnlyAsksForMissingAccess() {
        let defaults = UserDefaults(suiteName: suite)!
        defaults.set(true, forKey: "didMigrateNativeEngineV15")
        defaults.set(true, forKey: "hasCompletedOnboarding.1.5.0")
        defaults.set(true, forKey: "hasCompletedOnboarding.1.5.1")
        defaults.set(["music", "mail"], forKey: "selectedNativeItemsV15")
        let upgraded = PreferencesStore(defaults: defaults)
        trusted = true
        let updatedGate = OnboardingGate(preferences: upgraded, permissions: permissions)
        XCTAssertTrue(updatedGate.canUseMenuBar())
        XCTAssertNil(updatedGate.mode)

        trusted = false
        XCTAssertFalse(updatedGate.canUseMenuBar())
        XCTAssertEqual(updatedGate.mode, .restoreAccess)
        XCTAssertEqual(upgraded.selectedNativeItems, ["music", "mail"])
        upgraded.hasCompletedOnboarding = false
        XCTAssertFalse(PreferencesStore(defaults: defaults).hasCompletedOnboarding)
    }

    func testOldEngineAndIncompleteSetupDoNotCountAsCompletingNativeSetup() {
        let defaults = UserDefaults(suiteName: suite)!
        defaults.set(true, forKey: "didMigrateNativeEngineV15")
        defaults.set(true, forKey: "hasCompletedOnboarding.1.0.19")
        defaults.set(false, forKey: "hasCompletedOnboarding.1.5.1")
        defaults.set(true, forKey: "hasCompletedOnboarding.unrelated")
        XCTAssertFalse(PreferencesStore(defaults: defaults).hasCompletedOnboarding)
    }

    func testFirstLaunchWithNoIconsCannotSkipOrFinishWithoutAccess() {
        XCTAssertFalse(gate.canUseMenuBar())
        XCTAssertEqual(gate.mode, .introduction)
        gate.review()
        XCTAssertFalse(gate.cancelReview())
        XCTAssertFalse(gate.finish())
        XCTAssertFalse(preferences.hasCompletedOnboarding)
        XCTAssertFalse(gate.canUseMenuBar())
    }

    func testSetupPresentsOneUsefulActionForEachAccessState() {
        XCTAssertFalse(gate.canUseMenuBar())
        XCTAssertEqual(gate.primaryAction, GuidedPermission.accessibility.usesPicker ? .settings : .request)
        if !GuidedPermission.accessibility.usesPicker {
            permissions.request(.accessibility)
            XCTAssertEqual(gate.primaryAction, .settings)
            permissions.stopGuidance()
            XCTAssertEqual(gate.primaryAction, .settings)
        }
        trusted = true
        permissions.refresh()
        XCTAssertEqual(gate.primaryAction, .choose)
        XCTAssertTrue(gate.finish())
        gate.review()
        XCTAssertEqual(gate.primaryAction, .done)
        trusted = false
        XCTAssertFalse(gate.canUseMenuBar())
        trusted = true
        permissions.refresh()
        XCTAssertEqual(gate.primaryAction, .resume)
    }

    func testAccessLostDuringReviewStaysLockedUntilTheUserConfirmsAgain() {
        preferences.hasCompletedOnboarding = true
        trusted = true
        gate.review()
        XCTAssertEqual(gate.mode, .review)
        trusted = false
        XCTAssertFalse(gate.canUseMenuBar())
        XCTAssertEqual(gate.mode, .restoreAccess)
        trusted = true
        permissions.refresh()
        XCTAssertFalse(gate.canUseMenuBar())
        XCTAssertFalse(gate.cancelReview())
        XCTAssertTrue(gate.finish())
        XCTAssertTrue(gate.canUseMenuBar())
    }

    func testFirstLaunchWithPriorSystemAccessStillRequiresContinue() {
        trusted = true
        XCTAssertFalse(gate.canUseMenuBar())
        XCTAssertEqual(gate.mode, .introduction)
        XCTAssertTrue(gate.finish())
        XCTAssertFalse(permissions.screenRecordingGranted)
        XCTAssertFalse(permissions.hasRequestedScreenRecording)
        XCTAssertTrue(preferences.hasCompletedOnboarding)
        XCTAssertFalse(preferences.movesNewIcons)
        XCTAssertTrue(gate.canUseMenuBar())
        XCTAssertNil(gate.mode)
    }

    func testFinishRechecksTheSystemRatherThanTrustingCachedStatus() {
        XCTAssertFalse(gate.canUseMenuBar())
        trusted = true
        permissions.refresh()
        XCTAssertTrue(permissions.accessibilityGranted)
        trusted = false
        XCTAssertFalse(gate.finish())
        XCTAssertFalse(permissions.accessibilityGranted)
        XCTAssertFalse(preferences.hasCompletedOnboarding)
    }

    func testRestoringAccessRequiresContinueAndKeepsSavedLayout() {
        preferences.hasCompletedOnboarding = true
        preferences.selectedNativeItems = ["one", "two"]
        preferences.layoutManagementEnabled = true
        XCTAssertFalse(gate.canUseMenuBar())
        XCTAssertEqual(gate.mode, .restoreAccess)
        trusted = true
        XCTAssertFalse(gate.canUseMenuBar())
        XCTAssertFalse(gate.cancelReview())
        XCTAssertTrue(gate.finish())
        XCTAssertTrue(gate.canUseMenuBar())
        XCTAssertEqual(preferences.selectedNativeItems, ["one", "two"])
        XCTAssertTrue(preferences.layoutManagementEnabled)
        XCTAssertTrue(preferences.movesNewIcons)
    }

    func testRevocationLocksAnOpenSessionAndAReplayCannotBypassIt() {
        preferences.hasCompletedOnboarding = true
        trusted = true
        XCTAssertTrue(gate.canUseMenuBar())
        gate.review()
        XCTAssertEqual(gate.mode, .review)
        XCTAssertTrue(gate.cancelReview())
        gate.review()
        trusted = false
        XCTAssertFalse(gate.cancelReview())
        XCTAssertEqual(gate.mode, .restoreAccess)
        XCTAssertFalse(gate.canUseMenuBar())
        XCTAssertFalse(gate.finish())
    }
}
