import AppKit
import SwiftUI
import XCTest
@testable import OverflowBar

@MainActor
final class MenuBarItemStoreTests: XCTestCase {
    func testOnlyConfirmedSecondRowOpensCountTowardTheGitHubInvitation() async throws {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        preferences.selectedNativeItems = ["selected"]
        let engine = StoreTestEngine(items: [item("selected")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.updateInventory(engine.items)
        let icon = try XCTUnwrap(store.overflowItems.first)
        for outcome in [MenuBarActivationResult.unavailable, .unobserved, .manualFallback,
                        .awaitingManualInterface, .itemChanged, .activated] {
            engine.activationResult = outcome
            await withCheckedContinuation { done in
                store.activate(icon) { _ in done.resume() }
            }
        }
        XCTAssertEqual(defaults.integer(forKey: "successfulSecondRowOpens"), 1)
    }

    func testGitHubInvitationStopsCountingAndForgetsTheDayOnceEligible() throws {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let today = Calendar.current.startOfDay(for: Date())
        let yesterday = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: -1, to: today))
        let lastWeek = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: -7, to: today))
        for _ in 0..<15 { preferences.recordSuccessfulSecondRowOpen(on: lastWeek) }
        XCTAssertEqual(defaults.integer(forKey: "successfulSecondRowOpens"), 10)
        XCTAssertFalse(preferences.takeGitHubInvitation())
        preferences.recordSuccessfulSecondRowOpen(on: yesterday)
        preferences.recordSuccessfulSecondRowOpen(on: lastWeek)
        XCTAssertEqual(defaults.integer(forKey: "secondRowActiveDays"), 2)
        preferences.recordSuccessfulSecondRowOpen(on: today)
        XCTAssertNil(defaults.object(forKey: "lastSecondRowDay"))
        let eligible = defaults.persistentDomain(forName: suite) as NSDictionary?
        preferences.recordSuccessfulSecondRowOpen(on: today.addingTimeInterval(86400 * 5))
        XCTAssertEqual(defaults.persistentDomain(forName: suite) as NSDictionary?, eligible)
    }

    func testOpeningLayoutOffersGitHubOnlyOnceAfterTenOpensOnThreeDays() throws {
        let (preferences, suite) = makePreferences()
        let frameName = "OverflowBar.InvitationTest." + UUID().uuidString
        defer {
            UserDefaults.standard.removePersistentDomain(forName: suite)
            NSWindow.removeFrame(usingName: frameName)
        }
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        preferences.selectedNativeItems = ["selected"]
        let engine = StoreTestEngine(items: [item("selected")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.updateInventory(engine.items)
        let permissions = PermissionManager(checkAccessibility: { true }, registerApplication: { _ in }, promptForAccessibility: {})
        let controller = LayoutWindowController(store: store, permissions: permissions, frameAutosaveName: frameName) {}
        defer { controller.close() }
        let today = Date()
        for day in [-2, -1, 0, 0, 0, 0, 0, 0, 0] {
            preferences.recordSuccessfulSecondRowOpen(on: try XCTUnwrap(Calendar.current.date(byAdding: .day, value: day, to: today)))
        }
        controller.showWindow(nil)
        XCTAssertFalse(store.showsGitHubInvitation)
        XCTAssertFalse(defaults.bool(forKey: "didOfferGitHubStar"))
        controller.close()
        preferences.recordSuccessfulSecondRowOpen(on: today)
        XCTAssertFalse(defaults.bool(forKey: "didOfferGitHubStar"))
        controller.showWindow(nil)
        XCTAssertTrue(store.showsGitHubInvitation)
        XCTAssertTrue(defaults.bool(forKey: "didOfferGitHubStar"))
        XCTAssertNil(defaults.object(forKey: "successfulSecondRowOpens"))
        XCTAssertNil(defaults.object(forKey: "secondRowActiveDays"))
        controller.showWindow(nil)
        XCTAssertTrue(store.showsGitHubInvitation)
        controller.close()
        controller.showWindow(nil)
        XCTAssertFalse(store.showsGitHubInvitation)
        let relaunched = PreferencesStore(defaults: defaults)
        relaunched.recordSuccessfulSecondRowOpen(on: today.addingTimeInterval(86400))
        XCTAssertNil(defaults.object(forKey: "successfulSecondRowOpens"))
    }

    func testGitHubInvitationWaitsForAnUninterruptedLayoutVisit() throws {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(10, forKey: "successfulSecondRowOpens")
        defaults.set(3, forKey: "secondRowActiveDays")
        preferences.selectedNativeItems = ["selected"]
        let engine = StoreTestEngine(items: [item("selected")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.updateInventory(engine.items)
        store.lastActivationError = "Try again"
        store.prepareLayoutVisit()
        XCTAssertFalse(store.showsGitHubInvitation)
        store.dismissActivationFeedback()
        store.setSelected(try XCTUnwrap(store.items.first), selected: false)
        store.prepareLayoutVisit()
        XCTAssertFalse(store.showsGitHubInvitation)
        store.discardMenuBarChanges()
        // The permission gate may open setup. Merely showing a link must never invoke it.
        store.hasMenuBarAccess = { XCTFail("Unexpected permission check"); return false }
        store.prepareLayoutVisit()
        XCTAssertTrue(store.showsGitHubInvitation)
    }

    func testPermissionAndInventoryChangesPreserveLayoutWindowSize() async throws {
        let (preferences, suite) = makePreferences()
        let frameName = "OverflowBar.WindowTest." + UUID().uuidString
        defer {
            UserDefaults.standard.removePersistentDomain(forName: suite)
            NSWindow.removeFrame(usingName: frameName)
        }
        let engine = StoreTestEngine(items: [])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        var access = false
        let permissions = PermissionManager(checkAccessibility: { access }, registerApplication: { _ in }, promptForAccessibility: {})
        let controller = LayoutWindowController(store: store, permissions: permissions, frameAutosaveName: frameName) {}
        let window = try XCTUnwrap(controller.window)
        let host = try XCTUnwrap(window.contentView as? NSHostingView<LayoutEditorView>)
        window.setContentSize(NSSize(width: 520, height: 380))
        host.layoutSubtreeIfNeeded()
        let userFrame = window.frame

        access = true
        engine.items = (0..<80).map { item("entry-\($0)") }
        permissions.refresh()
        store.refresh()
        func containsPopulatedTable(_ view: NSView) -> Bool {
            if let table = view as? NSTableView { return table.numberOfRows == 80 }
            return view.subviews.contains(where: containsPopulatedTable)
        }
        await waitUntil {
            host.layoutSubtreeIfNeeded()
            return containsPopulatedTable(host)
        }
        XCTAssertEqual(host.sizingOptions, [])
        XCTAssertEqual(window.frame.size, userFrame.size)
        window.setContentSize(window.contentMinSize)
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(window.contentRect(forFrameRect: window.frame).size, window.contentMinSize)
    }

    func testRestoredLayoutWindowFitsTheCurrentDisplay() {
        let display = CGRect(x: -1280, y: 40, width: 1280, height: 740)
        let userFrame = CGRect(x: -1080, y: 200, width: 615, height: 487)
        XCTAssertEqual(LayoutWindowController.fitting(userFrame, in: display, defaultHeight: 566), userFrame)

        let oversized = CGRect(x: -810, y: -620, width: 670, height: 1400)
        let fitted = LayoutWindowController.fitting(oversized, in: display, defaultHeight: 566)
        XCTAssertEqual(fitted, CGRect(x: -810, y: 214, width: 670, height: 566))

        let onDisconnectedScreen = CGRect(x: 2000, y: 60, width: 700, height: 440)
        let recovered = LayoutWindowController.fitting(onDisconnectedScreen, in: display, defaultHeight: 566)
        XCTAssertEqual(recovered.size, onDisconnectedScreen.size)
        XCTAssertEqual(recovered.midX, display.midX)
        XCTAssertEqual(recovered.midY, display.midY)
    }

    func testFirstInventorySeedsKnownItemsInsteadOfSelectingEverything() async {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.layoutManagementEnabled = true
        let engine = StoreTestEngine(items: [item("existing")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)

        store.refresh()
        await waitUntil { preferences.knownNativeItems != nil }

        XCTAssertEqual(preferences.knownNativeItems, ["existing"])
        XCTAssertTrue(store.selectedIDs.isEmpty)
        XCTAssertTrue(engine.appliedSelections.isEmpty)
    }

    func testApplyingFirstSelectionAlwaysHidesOriginalsAndReversingDraftDoesNothing() async throws {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let engine = StoreTestEngine(items: [item("first"), item("second")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.updateInventory(engine.items)
        let first = try XCTUnwrap(store.items.first)
        let second = try XCTUnwrap(store.items.last)

        store.setSelected(first, selected: true)
        XCTAssertTrue(store.canApplyMenuBarChanges)
        store.setSelected(first, selected: false)
        XCTAssertFalse(store.hasPendingMenuBarChanges)
        store.setSelected(first, selected: true)
        store.setSelected(second, selected: true)
        XCTAssertFalse(preferences.layoutManagementEnabled)
        XCTAssertTrue(preferences.selectedNativeItems.isEmpty)
        XCTAssertEqual(engine.applyCount, 0)

        store.applyMenuBarChanges()
        await waitUntil { store.groupHidden }
        XCTAssertEqual(engine.appliedSelections, [[first.id, second.id]])
        XCTAssertEqual(preferences.selectedNativeItems, [first.id, second.id])
        XCTAssertTrue(preferences.layoutManagementEnabled)
    }

    func testLosingAccessPausesDiscoveryAndActionsWithoutDiscardingDraft() async throws {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.selectedNativeItems = ["first"]
        preferences.layoutManagementEnabled = true
        let engine = StoreTestEngine(items: [item("first"), item("second")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.updateInventory(engine.items)
        let second = try XCTUnwrap(store.items.first { $0.id == "second" })
        store.setSelected(second, selected: true)
        store.hasMenuBarAccess = { false }
        store.pauseForSetup()
        store.refresh()
        store.applyMenuBarChanges()
        store.retryHidingSelectedIcons()
        store.revealOriginals()
        store.restoreAllAndDisable()
        var response: MenuBarActivationResult?
        store.activate(second) { response = $0 }
        await Task.yield()

        XCTAssertEqual(response, .unavailable)
        XCTAssertTrue(engine.records.isEmpty)
        XCTAssertEqual(engine.applyCount, 0)
        XCTAssertEqual(preferences.selectedNativeItems, ["first"])
        XCTAssertTrue(preferences.layoutManagementEnabled)
        XCTAssertEqual(store.pendingSelectionOrder, ["first", "second"])
        store.hasMenuBarAccess = { true }
        store.applyMenuBarChanges()
        await waitUntil { engine.applyCount == 1 }
        XCTAssertEqual(engine.appliedSelections, [["first", "second"]])
    }

    func testSetupCancelsQueuedWorkBeforeItReachesTheEngine() async throws {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.selectedNativeItems = ["first"]
        let engine = StoreTestEngine(items: [item("first")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.updateInventory(engine.items)
        let first = try XCTUnwrap(store.items.first)
        var completedPreviews = 0

        // Revoke in the same main actor turn, before any queued job starts.
        store.refresh()
        store.refreshImages { completedPreviews += 1 }
        store.activate(first)
        store.hasMenuBarAccess = { false }
        store.pauseForSetup()
        await waitUntil { !store.nativeOperationInProgress }
        XCTAssertTrue(engine.records.isEmpty)
        XCTAssertEqual(engine.captureCount, 0)
        XCTAssertEqual(engine.activationCount, 0)
        XCTAssertEqual(completedPreviews, 1)

        store.hasMenuBarAccess = { true }
        store.setLayoutManagementEnabled(true)
        store.hasMenuBarAccess = { false }
        store.pauseForSetup()
        await waitUntil { !store.nativeOperationInProgress }
        XCTAssertEqual(engine.applyCount, 0)
        XCTAssertTrue(preferences.layoutManagementEnabled)
    }

    func testFreshLayoutDoesNotHideIconsBasedOnDividerPosition() async {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let engine = StoreTestEngine(items: [item("existing")] + layoutControls)
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.refresh()
        store.refresh()
        await waitUntil { engine.discoverCount == 2 }
        XCTAssertTrue(store.selectedIDs.isEmpty)
        XCTAssertTrue(engine.appliedSelections.isEmpty)
    }

    func testLegacySelectionHidesOnImportAndClearedRowStaysEmptyAfterRelaunch() async throws {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(["saved"], forKey: "selectedMenuBarItems")
        let engine = StoreTestEngine(items: [item("saved")] + layoutControls)
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.refresh()
        store.refresh()
        await waitUntil { store.groupHidden }
        XCTAssertEqual(engine.appliedSelections, [["saved"]])

        store.setSelected(try XCTUnwrap(store.items.first), selected: false)
        store.applyMenuBarChanges()
        await waitUntil { !store.nativeOperationInProgress }
        let relaunched = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        relaunched.refresh()
        relaunched.refresh()
        await waitUntil { engine.discoverCount == 4 }
        XCTAssertTrue(relaunched.selectedIDs.isEmpty)
        XCTAssertFalse(relaunched.layoutManagementEnabled)
        XCTAssertEqual(engine.appliedSelections, [["saved"], []])
    }

    func testSavedLayoutHidesDespiteLegacyOptOutAndCanRetryAfterReveal() async {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.selectedNativeItems = ["saved"]
        preferences.layoutManagementEnabled = false
        let engine = StoreTestEngine(items: [item("saved")] + layoutControls)
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)

        store.refresh()
        store.refresh()
        await waitUntil { store.groupHidden }
        XCTAssertEqual(engine.appliedSelections, [["saved"]])

        store.revealOriginals()
        await waitUntil { !store.nativeOperationInProgress }
        XCTAssertFalse(store.groupHidden)
        XCTAssertTrue(store.canRetryHiding)
        store.retryHidingSelectedIcons()
        await waitUntil { store.groupHidden }
        XCTAssertEqual(engine.appliedSelections, [["saved"], [], ["saved"]])
        XCTAssertTrue(preferences.layoutManagementEnabled)
    }

    func testAccessLostDuringLayoutCanResumeAfterConfirmation() async {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.selectedNativeItems = ["first"]
        let engine = StoreTestEngine(items: [item("first")] + layoutControls)
        engine.waitForCancel = true
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)

        store.setLayoutManagementEnabled(true)
        await waitUntil { engine.applyCount == 1 }
        store.hasMenuBarAccess = { false }
        store.pauseForSetup()
        await waitUntil { !store.nativeOperationInProgress }
        XCTAssertFalse(store.groupHidden)
        XCTAssertTrue(preferences.layoutManagementEnabled)
        XCTAssertNil(store.layoutOperationMessage)

        store.hasMenuBarAccess = { true }
        // Automatic layout waits for two matching inventories before moving icons.
        store.refresh()
        store.refresh()
        await waitUntil { store.groupHidden }
        XCTAssertEqual(engine.appliedSelections, [["first"], ["first"]])
        XCTAssertEqual(engine.maximumConcurrentApplies, 1)
    }

    func testSavedVerifiedOrderIdentifiesNewItemsAndPersistsKnowledge() async {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.layoutManagementEnabled = true
        preferences.verifiedNativeOrder = ["existing"]
        let engine = StoreTestEngine(items: [item("existing"), item("new")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)

        store.refresh()
        await waitUntil { engine.appliedSelections.count == 1 }

        XCTAssertEqual(store.selectedIDs, ["new"])
        XCTAssertEqual(preferences.selectedNativeItems, ["new"])
        XCTAssertEqual(preferences.knownNativeItems, ["existing", "new"])
        XCTAssertEqual(engine.appliedSelections, [["new"]])

        let relaunchedEngine = StoreTestEngine(items: [item("existing"), item("new")])
        let relaunchedStore = MenuBarItemStore(preferences: preferences, engine: relaunchedEngine, supportsHiding: true)
        relaunchedStore.refresh()
        await waitUntil { relaunchedStore.items.count == 2 }
        XCTAssertTrue(relaunchedEngine.appliedSelections.isEmpty)
    }

    func testItemsDiscoveredWhileHidingIsOffAreRecordedButNotSelectedLater() async {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let engine = StoreTestEngine(items: [item("existing")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.refresh()
        await waitUntil { preferences.knownNativeItems != nil }

        engine.items = [item("existing"), item("visible-new-item")]
        store.refresh()
        await waitUntil { preferences.knownNativeItems?.contains("visible-new-item") == true }

        XCTAssertFalse(store.selectedIDs.contains("visible-new-item"))
        XCTAssertTrue(engine.appliedSelections.isEmpty)
    }

    func testNewUnprotectedStableItemsAreSelectedWhenHidingIsEnabled() async {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.layoutManagementEnabled = true
        let engine = StoreTestEngine(items: [item("existing")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.refresh()
        await waitUntil { preferences.knownNativeItems != nil }

        engine.items = [item("existing"), item("new"), item(nil), item("protected", title: "Item-11", bundle: "com.apple.controlcenter")]
        store.refresh()
        await waitUntil { engine.appliedSelections.count == 1 }

        XCTAssertEqual(store.selectedIDs, ["new"])
        XCTAssertEqual(preferences.knownNativeItems, ["existing", "new"])
        XCTAssertEqual(engine.appliedSelections, [["new"]])
    }

    func testRetryCancelsTheCurrentLayoutAndReappliesSavedSelectionOnce() async {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.selectedNativeItems = ["selected"]
        preferences.layoutManagementEnabled = true
        let engine = StoreTestEngine(items: [])
        engine.waitForCancel = true
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)

        store.setLayoutManagementEnabled(true)
        await waitUntil { engine.applyCount == 1 }
        store.lastActivationError = "Previous activation failed"
        store.retryHidingSelectedIcons()
        XCTAssertNil(store.lastActivationError)
        await waitUntil { engine.applyCount == 2 && store.canRetryHiding }

        XCTAssertEqual(engine.appliedSelections, [["selected"], ["selected"]])
        XCTAssertEqual(engine.maximumConcurrentApplies, 1)
        XCTAssertEqual(preferences.selectedNativeItems, ["selected"])
        XCTAssertTrue(preferences.layoutManagementEnabled)
    }

    func testChangingSeveralIconTogglesAppliesOneLayoutOnlyAfterApply() async throws {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.layoutManagementEnabled = true
        preferences.selectedNativeItems = ["original"]
        let engine = StoreTestEngine(items: [item("original"), item("new")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.refresh()
        await waitUntil { store.items.count == 2 }
        let original = try XCTUnwrap(store.items.first { $0.id == "original" })
        let new = try XCTUnwrap(store.items.first { $0.id == "new" })

        store.setSelected(new, selected: true)
        store.setSelected(original, selected: false)

        XCTAssertEqual(store.pendingSelectionIDs, ["new"])
        XCTAssertEqual(store.selectedIDs, ["original"])
        XCTAssertEqual(store.overflowItems.map(\.id), ["original"])
        XCTAssertEqual(preferences.selectedNativeItems, ["original"])
        XCTAssertTrue(engine.appliedSelections.isEmpty)

        store.lastActivationError = "Previous activation failed"
        store.applyMenuBarChanges()
        XCTAssertNil(store.lastActivationError)
        store.applyMenuBarChanges()
        await waitUntil { engine.applyCount == 1 }
        XCTAssertEqual(engine.appliedSelections, [["new"]])
        XCTAssertEqual(store.selectedIDs, ["new"])
        XCTAssertEqual(preferences.selectedNativeItems, ["new"])
        XCTAssertFalse(store.canApplyMenuBarChanges)
    }

    func testMac27RecoversInterruptedSwitchesBeforeHidingSavedApps() async {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let app = "com.example.music"
        preferences.mac27HiddenApplications = [app]
        let engine = AppHidingTestEngine(items: [item("music", bundle: app)])
        engine.hasPendingRestoration = true
        let store = MenuBarItemStore(preferences: preferences, engine: engine)
        store.startMonitoring()
        await waitUntil { store.groupHidden }
        XCTAssertEqual(engine.appliedSelections, [[], [app]])
    }

    func testMac27HidesSavedAppsAsTheyAppearAndRespectsRestoreOriginals() async {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let app = "com.example.music"
        let other = "com.example.other"
        preferences.mac27HiddenApplications = [app, other]
        let engine = AppHidingTestEngine(items: [item("music", bundle: app)])
        let store = MenuBarItemStore(preferences: preferences, engine: engine)
        store.refresh()
        await waitUntil { store.groupHidden }
        XCTAssertEqual(engine.appliedSelections, [[app]])

        engine.items.append(item("other", bundle: other))
        store.refresh()
        await waitUntil { engine.applyCount == 2 }
        store.revealOriginals()
        await waitUntil { !store.nativeOperationInProgress }
        let beforeRefresh = engine.discoverCount
        store.refresh()
        await waitUntil { engine.discoverCount > beforeRefresh }
        XCTAssertEqual(engine.appliedSelections, [[app], [app, other], []])
        XCTAssertFalse(store.groupHidden)
        XCTAssertTrue(store.canRetryHiding)
    }

    func testMac27ShelfUsesAppliedAppLocationsWithLegacyIconPreferences() throws {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let legacyID = "com.example.legacy|status"
        let selectedBundle = "com.example.music"
        let first = item("com.example.music|play", bundle: selectedBundle)
        var second = item(nil, bundle: selectedBundle)
        second.sessionItemID = "music-session"
        second.frame.origin.x = 40
        let protected = item("com.apple.controlcenter|clock", bundle: "com.apple.controlcenter")
        let legacy = item(legacyID, bundle: "com.example.legacy")
        let own = item("overflowbar|control", bundle: "com.overflowbar.mac26.v6")
        preferences.selectedNativeItems = [legacyID, first.id]
        preferences.mac27HiddenApplications = [selectedBundle, "com.apple.controlcenter", "com.overflowbar.mac26.v6"]
        let store = MenuBarItemStore(preferences: preferences, engine: AppHidingTestEngine(items: []))
        store.updateInventory([legacy, own, protected, second, first])

        XCTAssertEqual(store.overflowItems.map(\.id), [first.id, second.id])
        let music = try XCTUnwrap(store.items.first { $0.id == first.id })
        store.setSelected(music, selected: false)
        XCTAssertEqual(store.overflowItems.map(\.id), [first.id, second.id])
        store.applyMenuBarChanges()
        XCTAssertTrue(store.overflowItems.isEmpty)
        XCTAssertEqual(preferences.selectedNativeItems, [legacyID, first.id])

        let legacyStore = MenuBarItemStore(preferences: preferences, engine: StoreTestEngine(items: []), supportsHiding: true)
        legacyStore.updateInventory([first, legacy])
        XCTAssertEqual(legacyStore.overflowItems.map(\.id), [legacyID, first.id])
    }

    func testDiscardRestoresAppliedChoicesAndHidingWithoutTouchingEngine() async throws {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.selectedNativeItems = ["original"]
        preferences.layoutManagementEnabled = true
        let engine = StoreTestEngine(items: [item("original"), item("new")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.refresh()
        await waitUntil { store.items.count == 2 }

        let new = try XCTUnwrap(store.items.first { $0.id == "new" })
        store.setSelected(new, selected: true)
        XCTAssertTrue(store.hasPendingMenuBarChanges)

        store.discardMenuBarChanges()

        XCTAssertEqual(store.pendingSelectionIDs, ["original"])
        XCTAssertTrue(store.layoutManagementEnabled)
        XCTAssertFalse(store.hasPendingMenuBarChanges)
        XCTAssertEqual(preferences.selectedNativeItems, ["original"])
        XCTAssertTrue(engine.appliedSelections.isEmpty)
    }

    func testMissingCaptureIsAssociatedWithTheUnavailableSelectedIcon() async {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.selectedNativeItems = ["selected"]
        let engine = StoreTestEngine(items: [item("selected"), item("visible")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.refresh()
        await waitUntil { store.items.count == 2 }

        await withCheckedContinuation { done in
            store.refreshImages { done.resume() }
        }

        XCTAssertEqual(store.unavailablePreviewIDs, ["selected"])
    }

    func testRemovingLastIconRestoresOriginalOnlyAfterApply() async throws {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.selectedNativeItems = ["original"]
        preferences.layoutManagementEnabled = true
        let engine = StoreTestEngine(items: [item("original")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        engine.visibility?(true)
        store.updateInventory(engine.items)
        store.setSelected(try XCTUnwrap(store.items.first), selected: false)

        XCTAssertTrue(store.pendingSelectionIDs.isEmpty)
        XCTAssertTrue(store.layoutManagementEnabled)
        XCTAssertTrue(store.groupHidden)
        XCTAssertTrue(preferences.layoutManagementEnabled)
        XCTAssertTrue(engine.appliedSelections.isEmpty)

        store.applyMenuBarChanges()
        await waitUntil { engine.applyCount == 1 }
        XCTAssertEqual(engine.appliedSelections, [[]])
        XCTAssertTrue(preferences.selectedNativeItems.isEmpty)
        XCTAssertFalse(store.canRetryHiding)
        XCTAssertFalse(store.groupHidden)
        XCTAssertFalse(preferences.layoutManagementEnabled)
    }

    func testUnsupportedSystemDisablesSavedLayoutWithoutReentrantCancellation() {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.selectedNativeItems = ["selected"]
        preferences.layoutManagementEnabled = true
        let engine = StoreTestEngine(items: [])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: false)
        store.onLayoutStateChanged = { store.setLayoutManagementEnabled(false) }
        engine.visibility?(false)
        store.setLayoutManagementEnabled(false)
        store.setLayoutManagementEnabled(true)
        XCTAssertEqual(engine.cancelCount, 0)
        XCTAssertEqual(store.layoutOperationMessage, "Hiding icons is unavailable on this macOS version.")
        XCTAssertFalse(store.layoutManagementEnabled)
        XCTAssertFalse(preferences.layoutManagementEnabled)
        XCTAssertFalse(store.groupHidden)
        XCTAssertTrue(engine.appliedSelections.isEmpty)
    }

    private func makePreferences() -> (PreferencesStore, String) {
        let suite = "OverflowBarTests.\(UUID().uuidString)"
        return (PreferencesStore(defaults: UserDefaults(suiteName: suite)!), suite)
    }

    private var layoutControls: [EngineItemRecord] {
        ["OverflowBarHiddenSection", "OverflowBarControlItem"].map { name in
            var control = item(name)
            control.accessibilityIdentifier = name
            control.isOwnControl = true
            return control
        }
    }

    private func item(_ id: String?, title: String = "Example", bundle: String = "com.example.app") -> EngineItemRecord {
        EngineItemRecord(persistentID: id, title: title, bundleIdentifier: bundle, sourcePID: 1, ownerPID: 1, windowID: UInt32(abs(id?.hashValue ?? 1) % Int(UInt32.max)), frame: .zero, displayID: 1, accessibilityIdentifier: nil, supportsPress: false, isElectron: false, isOwnControl: false)
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<1000 {
            if condition() { return }
            await Task.yield()
        }
        XCTFail("Timed out waiting for the store")
    }
}

@MainActor
class StoreTestEngine: MenuBarEngine {
    var items: [EngineItemRecord]
    private(set) var records: [EngineItemRecord] = []
    private(set) var appliedSelections: [[String]] = []
    private(set) var discoverCount = 0
    private(set) var applyCount = 0
    private(set) var captureCount = 0
    private(set) var activationCount = 0
    var activationResult: MenuBarActivationResult = .activated
    private(set) var maximumConcurrentApplies = 0
    private var activeApplies = 0
    var waitForCancel = false
    private(set) var cancelCount = 0
    private var applyContinuation: CheckedContinuation<Void, Never>?
    var visibility: ((Bool) -> Void)?
    var message: ((String) -> Void)?
    var progress: ((String?) -> Void)?
    var recoveryRequired: (() -> Void)?

    init(items: [EngineItemRecord]) { self.items = items }
    func discover() async throws -> [EngineItemRecord] {
        discoverCount += 1
        records = items
        return items
    }
    func apply(selected: [String], hidden: Bool, automatic: Bool) async throws {
        applyCount += 1
        activeApplies += 1
        maximumConcurrentApplies = max(maximumConcurrentApplies, activeApplies)
        appliedSelections.append(hidden ? selected : [])
        if waitForCancel && applyCount == 1 { await withCheckedContinuation { applyContinuation = $0 } }
        activeApplies -= 1
        try Task.checkCancellation()
        visibility?(hidden)
    }
    func capture(_ items: [EngineItemRecord]) async -> [EngineCaptureFrame] {
        captureCount += 1
        return []
    }
    func activate(_ id: String, button: CGMouseButton) async -> MenuBarActivationResult {
        activationCount += 1
        return activationResult
    }
    func cancel() { cancelCount += 1; applyContinuation?.resume(); applyContinuation = nil; visibility?(false) }
}

@MainActor
final class AppHidingTestEngine: StoreTestEngine, AppHidingEngine {
    var hasPendingRestoration = false
    func restoreForQuit() async {}
    func openSettings() {}
}
