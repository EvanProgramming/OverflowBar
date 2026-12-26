import XCTest
@testable import OverflowBar

@MainActor
final class PermissionRecoveryTests: XCTestCase {
    func testAnAnsweredScreenPromptUsesAFreshRequesterAfterConfirmedRepair() async {
        guard #unavailable(macOS 27) else { return }
        var sequence = [String]()
        var grant = false
        let manager = PermissionManager(checkAccessibility: { true }, checkScreenRecording: { false },
            registerApplication: { _ in sequence.append("register") },
            promptForScreenRecording: { sequence.append("initial") },
            resetPermission: { _ in sequence.append("reset"); return true },
            checkCaptureWorker: { grant },
            requestFromCaptureWorker: { sequence.append("replacement"); return true })
        manager.request(.screenRecording)
        await manager.repair(.screenRecording)
        XCTAssertEqual(sequence, ["register", "initial", "reset", "register", "replacement"])
        XCTAssertFalse(manager.screenRecordingGranted)
        XCTAssertFalse(manager.canOfferRepair(.screenRecording))
        await manager.repair(.screenRecording)
        XCTAssertEqual(sequence.filter { $0 == "reset" }.count, 1)
        grant = true
        await manager.refreshAfterActivation()
        XCTAssertTrue(manager.screenRecordingGranted)
        manager.stopGuidance()
    }

    func testUpgradedPreviewsOnlyOfferRepairForAPreviouslyApprovedCopy() async {
        guard #unavailable(macOS 27) else { return }
        let suite = "OverflowBarTests.\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let defaults = UserDefaults(suiteName: suite)!
        let old = PreferencesStore(defaults: defaults, buildIdentity: "old")
        let current = PreferencesStore(defaults: defaults, buildIdentity: "current")
        var recording = false
        var prompts = 0
        let manager = PermissionManager(preferences: current, checkAccessibility: { true },
            checkScreenRecording: { recording }, registerApplication: { _ in },
            promptForScreenRecording: { prompts += 1 }, resetPermission: { _ in true },
            checkCaptureWorker: { false }, requestFromCaptureWorker: { XCTFail(); return false })
        XCTAssertFalse(manager.suggestsRepair(.screenRecording))
        old.noteApproval(.screenRecording)
        XCTAssertTrue(manager.suggestsRepair(.screenRecording))
        await manager.repair(.screenRecording)
        XCTAssertEqual(prompts, 1)
        XCTAssertFalse(manager.suggestsRepair(.screenRecording))
        recording = true
        manager.refresh()
        XCTAssertFalse(current.approvedOnOlderBuild(.screenRecording))
        manager.stopGuidance()
    }

    func testRebuiltAdHocAppDetectsAnOlderApprovalEvenWhenTheVersionDidNotChange() {
        let suite = "OverflowBarTests.\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let defaults = UserDefaults(suiteName: suite)!
        let first = PreferencesStore(defaults: defaults, buildIdentity: "24-original")
        first.noteApproval(.accessibility)
        first.noteApproval(.screenRecording)
        XCTAssertFalse(first.approvedOnOlderBuild(.accessibility))
        let update = PreferencesStore(defaults: defaults, buildIdentity: "24-rebuilt")
        XCTAssertTrue(update.approvedOnOlderBuild(.accessibility))
        XCTAssertTrue(update.approvedOnOlderBuild(.screenRecording))
        update.noteApproval(.accessibility)
        XCTAssertFalse(update.approvedOnOlderBuild(.accessibility))
        XCTAssertTrue(update.approvedOnOlderBuild(.screenRecording))
    }

    func testOnlyRecentPreviewRequestsRestorePermissionsOnceOnRelaunch() {
        guard #unavailable(macOS 27) else { return }
        let suite = "OverflowBarTests.\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let defaults = UserDefaults(suiteName: suite)!
        let preferences = PreferencesStore(defaults: defaults)
        let manager = PermissionManager(preferences: preferences, checkAccessibility: { false },
            checkScreenRecording: { false }, registerApplication: { _ in },
            promptForAccessibility: {}, promptForScreenRecording: {})
        manager.request(.accessibility)
        XCTAssertFalse(preferences.consumePreviewReturn())
        manager.request(.screenRecording)
        manager.stopGuidance()
        let nextLaunch = PreferencesStore(defaults: defaults)
        XCTAssertTrue(nextLaunch.consumePreviewReturn())
        XCTAssertFalse(nextLaunch.consumePreviewReturn())
        let start = Date()
        preferences.notePreviewRequest(at: start)
        XCTAssertFalse(nextLaunch.consumePreviewReturn(at: start.addingTimeInterval(300)))
        preferences.notePreviewRequest(at: start)
        preferences.cancelPreviewReturn()
        XCTAssertFalse(nextLaunch.consumePreviewReturn())
    }

    func testUpdateOffersRecoveryForKnownPreviousApprovalButNotAFreshDenial() {
        guard !GuidedPermission.accessibility.usesPicker else { return }
        let suite = "OverflowBarTests.\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let defaults = UserDefaults(suiteName: suite)!
        defaults.set(true, forKey: "hasCompletedOnboarding.1.5.0")
        let prefs = PreferencesStore(defaults: defaults)
        var trusted = false
        let permissions = PermissionManager(preferences: prefs, checkAccessibility: { trusted },
                                            checkScreenRecording: { false })
        let gate = OnboardingGate(preferences: prefs, permissions: permissions)
        XCTAssertFalse(gate.canUseMenuBar())
        XCTAssertEqual(gate.primaryAction, .repair)
        XCTAssertFalse(permissions.suggestsRepair(.screenRecording))
        trusted = true
        permissions.refresh()
        XCTAssertTrue(gate.finish())
        trusted = false
        XCTAssertFalse(gate.canUseMenuBar())
        XCTAssertEqual(gate.primaryAction, .request)
    }

    func testRepairDoesNotForgetAGrantVisibleOnlyToTheCaptureService() async {
        guard #unavailable(macOS 27) else { return }
        var resets = 0
        var workerIsAllowed = true
        let manager = PermissionManager(checkAccessibility: { true }, checkScreenRecording: { false },
            registerApplication: { _ in }, promptForScreenRecording: {},
            resetPermission: { _ in resets += 1; return true }, checkCaptureWorker: { workerIsAllowed })
        await manager.repair(.screenRecording)
        XCTAssertEqual(resets, 0)
        XCTAssertTrue(manager.screenRecordingGranted)
        workerIsAllowed = false
        await manager.refreshAfterActivation()
        XCTAssertFalse(manager.screenRecordingGranted)
        manager.stopGuidance()
    }

    func testRepairSkipsResetIfTheCaptureHelperCannotConfirmADenial() async {
        guard #unavailable(macOS 27) else { return }
        var resets = 0
        let manager = PermissionManager(checkAccessibility: { true }, checkScreenRecording: { false },
            registerApplication: { _ in }, promptForScreenRecording: {},
            resetPermission: { _ in resets += 1; return true }, checkCaptureWorker: { nil })
        await manager.repair(.screenRecording)
        XCTAssertEqual(resets, 0)
        XCTAssertEqual(manager.failedRepair, .screenRecording)
        manager.stopGuidance()
    }

    func testResetIsRestrictedToOneServiceAndTheShippingBundle() {
        let bundle = "com.overflowbar.mac26.v6"
        XCTAssertEqual(PermissionRecovery.arguments(for: .accessibility, bundleID: bundle),
                       ["reset", "Accessibility", bundle])
        XCTAssertEqual(PermissionRecovery.arguments(for: .screenRecording, bundleID: bundle),
                       ["reset", "ScreenCapture", bundle])
        for invalid in [nil, "", "other.app", "com.overflowbar.mac26.v6.CaptureWorker"] {
            XCTAssertNil(PermissionRecovery.arguments(for: .accessibility, bundleID: invalid))
            XCTAssertNil(PermissionRecovery.arguments(for: .screenRecording, bundleID: invalid))
        }
    }

    func testRecoveryRechecksAccessBeforeResetAndRequiresActualApprovalAfterward() async {
        guard !GuidedPermission.accessibility.usesPicker else { return }
        var trusted = false
        var resets = [GuidedPermission]()
        var prompts = 0
        let manager = PermissionManager(
            checkAccessibility: { trusted }, checkScreenRecording: { false },
            registerApplication: { XCTAssertEqual($0, Bundle.main.bundleURL) },
            promptForAccessibility: { prompts += 1 },
            promptForScreenRecording: { XCTFail() },
            resetPermission: { resets.append($0); return true })
        manager.refresh()
        XCTAssertTrue(resets.isEmpty)
        // Approval can arrive while the confirmation sheet is open.
        trusted = true
        await manager.repair(.accessibility)
        XCTAssertTrue(resets.isEmpty)
        XCTAssertEqual(prompts, 0)

        trusted = false
        await manager.repair(.accessibility)
        XCTAssertEqual(resets, [.accessibility])
        XCTAssertEqual(prompts, 1)
        XCTAssertFalse(manager.accessibilityGranted)
        XCTAssertFalse(manager.hasRequestedScreenRecording)
        trusted = true
        manager.refresh()
        XCTAssertTrue(manager.accessibilityGranted)
        manager.stopGuidance()
    }

    func testFailedRepairDoesNotPromptOrReportSuccess() async {
        guard #unavailable(macOS 27) else { return }
        var attempted: GuidedPermission?
        let manager = PermissionManager(
            checkAccessibility: { true }, checkScreenRecording: { false },
            registerApplication: { _ in }, promptForAccessibility: { XCTFail() },
            promptForScreenRecording: { XCTFail() },
            resetPermission: { attempted = $0; return false }, checkCaptureWorker: { false })
        await manager.repair(.screenRecording)
        XCTAssertEqual(attempted, .screenRecording)
        XCTAssertEqual(manager.failedRepair, .screenRecording)
        XCTAssertTrue(manager.accessibilityGranted)
        XCTAssertFalse(manager.screenRecordingGranted)
        XCTAssertNil(manager.repairing)
    }

    func testRepairDoesNotLoopOrRepeatANativeRequestAfterLeavingSettings() async {
        guard #unavailable(macOS 27) else { return }
        var requests = 0
        var resets = 0
        var resume: CheckedContinuation<Bool, Never>?
        let started = expectation(description: "Recovery started")
        let manager = PermissionManager(
            checkAccessibility: { true }, checkScreenRecording: { false },
            registerApplication: { _ in }, promptForAccessibility: { XCTFail() },
            promptForScreenRecording: { requests += 1 },
            resetPermission: { _ in
                resets += 1
                return await withCheckedContinuation { resume = $0; started.fulfill() }
            }, checkCaptureWorker: { false })
        let repair = Task { await manager.repair(.screenRecording) }
        await fulfillment(of: [started], timeout: 1)
        await manager.repair(.screenRecording)
        manager.stopGuidance()
        resume?.resume(returning: true)
        await repair.value
        XCTAssertEqual(resets, 1)
        XCTAssertEqual(requests, 0)
        XCTAssertNil(manager.repairing)
    }
}
