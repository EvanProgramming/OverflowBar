import AppKit
import SwiftUI
import XCTest
@testable import OverflowBar

@MainActor
final class MenuBarItemStoreTests: XCTestCase {
    func testSelectionSummaryOnlyCountsAvailableChoicesAndKeepsAbsentItemsSaved() throws {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.selectedNativeItems = ["one", "two", "later"]
        preferences.mac27HiddenApplications = ["com.example.app", "com.example.later"]
        let items = [item("one"), item("two")]
        let store = MenuBarItemStore(preferences: preferences, engine: StoreTestEngine(items: items), supportsHiding: true)
        store.updateInventory(items)
        XCTAssertEqual(store.layoutSelectionSummary, "2 icons in the row")
        store.setSelected(try XCTUnwrap(store.items.first), selected: false)
        XCTAssertEqual(store.layoutSelectionSummary, "1 change to apply")
        store.discardMenuBarChanges()
        store.updateInventory([])
        XCTAssertEqual(store.layoutSelectionSummary, "Waiting for saved icons")
        XCTAssertEqual(preferences.selectedNativeItems, ["one", "two", "later"])
        let apps = MenuBarItemStore(preferences: preferences, engine: AppHidingTestEngine(items: items))
        apps.updateInventory(items)
        XCTAssertEqual(apps.layoutSelectionSummary, "1 app in the row")
    }

    func testRestoringOriginalsWhileWaitingToRetryIsFinal() async {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.selectedNativeItems = ["saved"]
        let engine = StoreTestEngine(items: [item("saved")] + layoutControls)
        engine.applyError = EngineError.moveFailed
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.refresh()
        store.refresh()
        await waitUntil { engine.applyCount == 1 && !store.nativeOperationInProgress }
        engine.applyError = nil
        store.revealOriginals()
        await waitUntil { engine.applyCount == 2 && !store.nativeOperationInProgress }
        store.refresh()
        store.refresh()
        await waitUntil { engine.discoverCount >= 4 }
        XCTAssertEqual(engine.appliedSelections, [["saved"], []])
        XCTAssertFalse(store.groupHidden)
        XCTAssertNil(store.layoutOperationMessage)
        XCTAssertEqual(store.hideActionTitle, "Hide Originals")
        XCTAssertTrue(store.offersHideAction)
    }

    func testAutomaticPlacementLeavesAnOpenMenuAloneAndResumesOnDismissal() async {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.selectedNativeItems = ["saved"]
        preferences.knownNativeItems = ["saved"]
        let engine = StoreTestEngine(items: [item("saved"), item("new")] + layoutControls)
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        engine.waitingForMenuDismissal = true
        store.refresh()
        store.refresh()
        for _ in 0..<10 { await Task.yield() }
        XCTAssertEqual(engine.discoverCount, 0)
        XCTAssertEqual(engine.applyCount, 0)
        XCTAssertEqual(store.selectedIDs, ["saved"])
        engine.waitingForMenuDismissal = false
        store.refresh()
        await waitUntil { store.groupHidden }
        XCTAssertEqual(engine.appliedSelections, [["saved", "new"]])
    }

    func testVisibilityChangeRechecksUnresolvedWindowsWithoutFlashingAnEmptyRow() async throws {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let saved = item("saved")
        preferences.selectedNativeItems = ["saved"]
        var inMotion = saved
        inMotion.persistentID = nil
        let engine = StoreTestEngine(items: [inMotion] + layoutControls)
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.updateInventory([saved] + layoutControls)
        engine.visibility?(true)
        let settled = expectation(description: "The next displayed inventory has settled")
        let observer = store.$items.dropFirst().sink { _ in settled.fulfill() }
        store.refresh()
        await waitUntil { engine.discoverCount == 1 }
        XCTAssertEqual(store.layoutSelectionSummary, "1 icon in the row")
        engine.items = [saved] + layoutControls
        await fulfillment(of: [settled], timeout: 3)
        observer.cancel()
        XCTAssertEqual(engine.discoverCount, 2)
        XCTAssertEqual(store.layoutSelectionSummary, "1 icon in the row")
        XCTAssertEqual(engine.applyCount, 0)
        // Closing the app removes the actual window. Its choice stays saved.
        engine.items = layoutControls
        store.refresh()
        await waitUntil { engine.discoverCount >= 3 }
        XCTAssertTrue(store.overflowItems.isEmpty)
        XCTAssertEqual(store.selectedIDs, ["saved"])
    }

    func testSavedIconAppearingAfterLaunchWaitsForStablePlacementAndMovesOnlyOnce() async {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.selectedNativeItems = ["first", "late"]
        preferences.knownNativeItems = ["first", "late"]
        let engine = StoreTestEngine(items: [item("first")] + layoutControls)
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.refresh()
        store.refresh()
        await waitUntil { engine.applyCount == 1 && !store.nativeOperationInProgress }
        var late = item("late")
        late.frame = CGRect(x: 100, y: 0, width: 26, height: 25)
        engine.items.append(late)
        store.refresh()
        await waitUntil { engine.discoverCount == 3 }
        XCTAssertEqual(engine.applyCount, 1)
        store.refresh()
        store.refresh()
        await waitUntil { engine.discoverCount >= 5 && !store.nativeOperationInProgress }
        XCTAssertEqual(engine.appliedSelections, [["first", "late"], ["first", "late"]])
        XCTAssertEqual(preferences.selectedNativeItems, ["first", "late"])
    }

    func testStartupWaitsForMissingControlsAndRecoversOnlyOnceWithoutCanceling() async {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.selectedNativeItems = ["saved"]
        let engine = StoreTestEngine(items: [item("saved")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        var recoveries = 0
        store.onControlsRecoveryRequested = { recoveries += 1 }
        store.refresh()
        await waitUntil { engine.discoverCount == 1 }
        XCTAssertEqual(recoveries, 0)
        store.refresh()
        store.refresh()
        await waitUntil { engine.discoverCount == 3 }
        XCTAssertEqual(recoveries, 1)
        engine.items += layoutControls
        store.refresh()
        store.refresh()
        await waitUntil { store.groupHidden }
        XCTAssertEqual(engine.cancelCount, 0)
        XCTAssertNil(store.layoutOperationMessage)
        XCTAssertEqual(engine.appliedSelections, [["saved"]])
    }

    func testIdentifiedControlsNeedNoRecoveryEvenIfWindowTitlesWereUnavailable() async {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let engine = StoreTestEngine(items: [item("saved")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.onControlsRecoveryRequested = { XCTFail("Both controls are identified by Accessibility") }
        store.refresh()
        await waitUntil { engine.discoverCount == 1 }
        engine.items += layoutControls
        store.refresh()
        store.refresh()
        await waitUntil { engine.discoverCount == 3 }
        XCTAssertNil(store.layoutOperationMessage)
    }

    func testFailedAutomaticMoveGetsOnlyOneRetryAfterStableDiscovery() async {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.selectedNativeItems = ["saved"]
        let engine = StoreTestEngine(items: [item("saved")] + layoutControls)
        engine.applyError = EngineError.moveFailed
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        for count in 1...7 {
            store.refresh()
            await waitUntil { engine.discoverCount == count && !store.nativeOperationInProgress }
            XCTAssertEqual(engine.applyCount, min(count / 2, 2))
        }
        XCTAssertNotNil(store.layoutOperationMessage)
        engine.applyError = nil
        store.retryHidingSelectedIcons()
        await waitUntil { store.groupHidden }
        XCTAssertNil(store.layoutOperationMessage)
        XCTAssertEqual(engine.applyCount, 3)
    }

    func testUndoAndRedoPreserveDraftOrderWithoutMovingActualIcons() throws {
        let (preferences, suite) = makePreferences()
        defer {
            UserDefaults.standard.removePersistentDomain(forName: suite)
            NSWindow.removeFrame(usingName: suite)
        }
        let engine = StoreTestEngine(items: [item("one"), item("two")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        let permissions = PermissionManager(checkAccessibility: { true }, checkScreenRecording: { false })
        let controller = LayoutWindowController(store: store, permissions: permissions, frameAutosaveName: suite) {}
        let undo = try XCTUnwrap(controller.window?.undoManager)
        undo.groupsByEvent = false
        store.updateInventory(engine.items)
        for id in ["two", "one"] {
            undo.beginUndoGrouping()
            store.setSelected(try XCTUnwrap(store.items.first { $0.id == id }), selected: true)
            undo.endUndoGrouping()
        }
        XCTAssertTrue(undo.canUndo)
        undo.undo()
        XCTAssertEqual(store.pendingSelectionOrder, ["two"])
        XCTAssertEqual(preferences.draft(forApps: false).map(\.id), ["two"])
        undo.redo()
        XCTAssertEqual(store.pendingSelectionOrder, ["two", "one"])
        XCTAssertTrue(engine.appliedSelections.isEmpty)
        let menu = LayoutWindowController.menuBarCommands(usesAppHiding: false)
        let open = try XCTUnwrap(menu.items.first)
        XCTAssertFalse(controller.validateMenuItem(open))
        undo.beginUndoGrouping()
        store.discardMenuBarChanges()
        undo.endUndoGrouping()
        XCTAssertTrue(controller.validateMenuItem(open))
        undo.undo()
        XCTAssertEqual(store.pendingSelectionOrder, ["two", "one"])
        store.applyMenuBarChanges()
        XCTAssertFalse(undo.canUndo)
        XCTAssertFalse(undo.canRedo)
        XCTAssertTrue(preferences.draft(forApps: false).isEmpty)
    }

    func testAnotherClickWhileOpeningDoesNotStartASecondActionOrLoseCompletion() async throws {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let engine = StoreTestEngine(items: [item("one")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.updateInventory(engine.items)
        let icon = try XCTUnwrap(store.items.first)
        var results: [MenuBarActivationResult] = []
        store.activate(icon) { results.append($0) }
        store.activate(icon) { results.append($0) }
        await waitUntil { !store.nativeOperationInProgress }
        XCTAssertEqual(engine.activationCount, 1)
        XCTAssertEqual(results, [.unavailable, .activated])
        XCTAssertNil(store.lastActivationError)
    }

    func testTransientMenuFeedbackDoesNotLeaveRetryAfterSuccessfulRestoration() async throws {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.selectedNativeItems = ["saved"]
        let engine = StoreTestEngine(items: [item("saved")] + layoutControls)
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.updateInventory(engine.items)
        let icon = try XCTUnwrap(store.overflowItems.first)
        engine.visibility?(true)
        engine.activationResult = .unavailable
        store.activate(icon)
        await waitUntil { !store.nativeOperationInProgress }
        XCTAssertFalse(store.offersHideAction, "An open menu is not a failed layout")
        engine.visibility?(false)
        engine.activationResult = .awaitingManualInterface
        store.activate(icon)
        await waitUntil { !store.nativeOperationInProgress }
        XCTAssertTrue(store.lastActivationError?.contains(icon.ownerName) == true)
        engine.visibility?(true)
        XCTAssertNil(store.lastActivationError)
        XCTAssertFalse(store.offersHideAction)
        XCTAssertTrue(store.groupHidden)
    }

    func testFailedRefreshAndRemovalCannotLeaveAStaleStatusImage() async throws {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.selectedNativeItems = ["one"]
        let engine = StoreTestEngine(items: [item("one")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.updateInventory(engine.items)
        store.setScreenRecordingAllowed(true)
        let icon = try XCTUnwrap(store.items.first)
        icon.iconImage = NSImage(size: .init(width: 16, height: 16))
        await withCheckedContinuation { done in store.refreshImages { done.resume() } }
        XCTAssertNil(icon.iconImage)
        XCTAssertEqual(store.unavailablePreviewIDs, ["one"])
        icon.iconImage = NSImage(size: .init(width: 16, height: 16))
        store.setSelected(icon, selected: false)
        store.applyMenuBarChanges()
        XCTAssertNil(icon.iconImage)
        XCTAssertTrue(store.unavailablePreviewIDs.isEmpty)
    }

    func testFailedDiscoveryCanBeRetriedWithoutLosingTheLastGoodLayout() async {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let engine = StoreTestEngine(items: [item("mail")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        XCTAssertTrue(store.isLoadingInventory)
        store.refresh()
        await waitUntil { store.items.count == 1 }
        XCTAssertFalse(store.isLoadingInventory)
        XCTAssertNil(store.layoutOperationMessage)
        engine.discoveryError = EngineError.deadline
        store.refresh()
        await waitUntil { engine.discoverCount == 2 }
        XCTAssertNotNil(store.discoveryMessage)
        XCTAssertEqual(store.items.map(\.id), ["mail"])
        engine.discoveryError = nil
        store.refresh()
        await waitUntil { engine.discoverCount == 3 }
        XCTAssertNil(store.discoveryMessage)
        XCTAssertNil(store.layoutOperationMessage)
    }
    func testLocalPreviewChoiceSurvivesLaunchAndDoesNotReplaceSystemPermission() async {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.selectedNativeItems = ["mail"]
        let engine = StoreTestEngine(items: [item("mail")])
        let first = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        first.setScreenRecordingAllowed(true)
        first.prefersLivePreviews = false
        XCTAssertFalse(first.livePreviewsEnabled)
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.updateInventory(engine.items)
        store.setScreenRecordingAllowed(true)
        await withCheckedContinuation { done in store.refreshImages { done.resume() } }
        XCTAssertEqual(engine.captureCount, 0)
        store.setScreenRecordingAllowed(false)
        store.prefersLivePreviews = true
        XCTAssertFalse(store.livePreviewsEnabled)
        store.setScreenRecordingAllowed(true)
        XCTAssertTrue(store.livePreviewsEnabled)
    }

    func testRestartRestoresEditsAsADraftAndDiscardClearsThemAcrossLaunches() throws {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.selectedNativeItems = ["mail", "music"]
        let engine = StoreTestEngine(items: [item("mail"), item("sync"), item("notes")])
        func launch() -> MenuBarItemStore {
            let store = MenuBarItemStore(preferences: PreferencesStore(defaults: UserDefaults(suiteName: suite)!),
                                         engine: engine, supportsHiding: true)
            store.updateInventory(engine.items)
            return store
        }
        let editing = launch()
        for id in ["notes", "mail", "sync"] {
            editing.setSelected(try XCTUnwrap(editing.items.first { $0.id == id }), selected: id != "mail")
        }
        let restored = launch()
        XCTAssertEqual(restored.selectedIDs, ["mail", "music"])
        XCTAssertEqual(restored.pendingSelectionOrder, ["music", "notes", "sync"])
        XCTAssertTrue(restored.canApplyMenuBarChanges)
        XCTAssertTrue(engine.appliedSelections.isEmpty)
        let other = MenuBarItemStore(preferences: preferences, engine: AppHidingTestEngine(items: []))
        XCTAssertFalse(other.hasPendingMenuBarChanges)
        restored.discardMenuBarChanges()
        XCTAssertEqual(launch().pendingSelectionOrder, ["mail", "music"])
    }

    func testAutomaticDiscoveryDoesNotApplyNewChoicesInTheMiddleOfEditing() async throws {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.selectedNativeItems = ["mail"]
        preferences.knownNativeItems = ["mail", "music"]
        let engine = StoreTestEngine(items: [item("mail"), item("music")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.updateInventory(engine.items)
        store.setSelected(try XCTUnwrap(store.items.first { $0.id == "music" }), selected: true)
        engine.items.append(item("new"))
        store.refresh()
        await waitUntil { store.items.count == 3 }
        XCTAssertEqual(preferences.selectedNativeItems, ["mail"])
        XCTAssertEqual(store.pendingSelectionOrder, ["mail", "music"])
        XCTAssertTrue(engine.appliedSelections.isEmpty)
    }

    func testUserCanKeepNewItemsInTheMenuBarWhileHidingChosenItems() async {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        UserDefaults(suiteName: suite)!.set(false, forKey: "moveNewIconsToSecondRow")
        preferences.selectedNativeItems = ["mail"]
        preferences.knownNativeItems = ["mail"]
        let engine = StoreTestEngine(items: [item("mail"), item("new")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.refresh()
        await waitUntil { store.items.count == 2 }
        XCTAssertEqual(store.selectedIDs, ["mail"])
        XCTAssertTrue(store.layoutManagementEnabled)
        XCTAssertTrue(engine.appliedSelections.isEmpty)
    }

    func testOnlyConfirmedSecondRowOpensCountTowardTheGitHubInvitation() async throws {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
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
        let year = Calendar(identifier: .gregorian).component(.year, from: Date())
        let activity = try XCTUnwrap(store.usage.years[year])
        XCTAssertEqual(activity.opens, 1)
        XCTAssertEqual(activity.rankedApps.first?.id, "com.example.app")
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
        XCTAssertEqual(host.sizingOptions, [.minSize])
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
        store.setScreenRecordingAllowed(true)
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
        XCTAssertFalse(store.offersHideAction)
        XCTAssertEqual(store.hideActionTitle, "Reapply Layout")
        engine.recoveryRequired?()
        XCTAssertTrue(store.offersHideAction)
        XCTAssertEqual(store.hideActionTitle, "Retry Hiding")

        store.revealOriginals()
        XCTAssertNil(store.layoutOperationMessage)
        await waitUntil { !store.nativeOperationInProgress }
        XCTAssertFalse(store.groupHidden)
        XCTAssertTrue(store.canRetryHiding)
        store.retryHidingSelectedIcons()
        await waitUntil { store.groupHidden }
        XCTAssertEqual(engine.appliedSelections, [["saved"], [], ["saved"]])
        XCTAssertFalse(store.offersHideAction)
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

    func testGrantAndRevocationSwitchArtworkWithoutRestartingOrLosingDraftEdits() async throws {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.selectedNativeItems = ["selected"]
        let engine = StoreTestEngine(items: [item("selected"), item("other")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.updateInventory(engine.items)
        let selected = try XCTUnwrap(store.overflowItems.first)
        store.setSelected(try XCTUnwrap(store.items.first { $0.id == "other" }), selected: true)
        await withCheckedContinuation { done in store.refreshImages { done.resume() } }
        XCTAssertEqual(engine.captureCount, 0)
        XCTAssertTrue(store.unavailablePreviewIDs.isEmpty)

        engine.frames = [EngineCaptureFrame(windowID: try XCTUnwrap(selected.windowID), width: 1, height: 1,
                                           bytesPerRow: 4, scale: 1, pixels: Data([0, 0, 0, 255]))]
        store.setScreenRecordingAllowed(true)
        await withCheckedContinuation { done in store.refreshImages { done.resume() } }
        XCTAssertEqual(engine.captureCount, 1)
        XCTAssertNotNil(selected.iconImage)
        var completed = 0
        store.refreshImages { completed += 1 }
        store.setScreenRecordingAllowed(false)
        await Task.yield()
        XCTAssertEqual(completed, 1)
        XCTAssertNil(selected.iconImage)
        XCTAssertEqual(engine.captureCount, 1)
        XCTAssertEqual(store.pendingSelectionOrder, ["selected", "other"])
        XCTAssertEqual(store.selectedIDs, ["selected"])
        XCTAssertTrue(engine.appliedSelections.isEmpty)
    }

    func testMissingCaptureIsAssociatedWithTheUnavailableSelectedIcon() async {
        let (preferences, suite) = makePreferences()
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        preferences.selectedNativeItems = ["selected"]
        let engine = StoreTestEngine(items: [item("selected"), item("visible")])
        let store = MenuBarItemStore(preferences: preferences, engine: engine, supportsHiding: true)
        store.setScreenRecordingAllowed(true)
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
    var waitingForMenuDismissal = false
    var discoveryError: Error?
    var applyError: Error?
    var items: [EngineItemRecord]
    private(set) var records: [EngineItemRecord] = []
    private(set) var appliedSelections: [[String]] = []
    private(set) var discoverCount = 0
    private(set) var applyCount = 0
    private(set) var captureCount = 0
    var frames: [EngineCaptureFrame] = []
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
        if let discoveryError { throw discoveryError }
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
        if let applyError { throw applyError }
        visibility?(hidden)
    }
    func capture(_ items: [EngineItemRecord]) async -> [EngineCaptureFrame] {
        captureCount += 1
        return frames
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
