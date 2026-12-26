import AppKit
import Combine
import OSLog

@MainActor final class MenuBarItemStore: ObservableObject {
    @Published private(set) var items: [MenuBarItem] = []
    @Published var lastActivationError: String?
    var usage: UsageStore { preferences.usage }
    @Published private(set) var groupHidden = false
    @Published private(set) var layoutManagementEnabled = false
    @Published private(set) var layoutOperationMessage: String?
    @Published private(set) var unavailablePreviewIDs: Set<String> = []
    @Published private(set) var operationProgress: String?
    var nativeOperationInProgress: Bool { operationProgress != nil || activationTask != nil }
    @Published private(set) var selectedIDs: [String]
    @Published private var pendingIconEdits: [PreferencesStore.LayoutEdit] = [] {
        didSet { preferences.saveDraft(pendingIconEdits, forApps: usesAppHiding) }
    }
    var pendingChangeCount: Int { pendingIconEdits.count }
    let layoutUndoManager = UndoManager()
    private let preferences: PreferencesStore
    private let engine: MenuBarEngine
    private let supportsHiding: Bool
    private let mac27: AppHidingEngine?
    private var pendingAppHiding: Set<String> = []
    @Published private(set) var hiddenApplications: Set<String> = []
    var usesAppHiding: Bool { mac27 != nil }
    var hasPendingRestoration: Bool { mac27?.hasPendingRestoration == true }
    var hidableApplications: [MenuBarSwitchTarget] {
        Set(items.compactMap { item -> MenuBarSwitchTarget? in
            guard !item.isProtectedSystemItem, let record = item.nativeRecord else { return nil }
            return MenuBarSwitchTarget(item: record, appName: item.ownerName)
        }).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    private var records: [String: EngineItemRecord] = [:]
    private var dividerFrame: CGRect?
    private var refreshTask: Task<Void, Never>?
    private var captureTask: Task<Void, Never>?
    @Published private var activationTask: Task<Void, Never>?
    var onControlsRecoveryRequested: (() -> Void)?
    var onShowPanelRequested: (() -> Void)?
    var refreshPreviewAccess: (() async -> Void)?
    var onPreviewAccessChanged: (() -> Void)?
    @Published private(set) var livePreviewsEnabled = false
    private var previewCounts: (loaded: Int, total: Int)?
    private var screenRecordingAllowed = false
    @Published var prefersLivePreviews: Bool {
        didSet {
            preferences.prefersLivePreviews = prefersLivePreviews
            updatePreviewAccess()
        }
    }
    var hasMenuBarAccess: () -> Bool = { true }
    private var layoutTask: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?
    private let captureCallbacks = CaptureCompletionQueue()
    private var captureGeneration = 0
    private var refreshRequested = false
    @Published private(set) var isLoadingInventory = true
    @Published private(set) var discoveryMessage: String?
    private var needsReapply = true
    @Published private var automaticManagementSuspended = false
    private var checkedStartupControls = false
    private var retriedAutomaticPlacement = false
    private var previousSignature: Set<String> = []
    private var observers: [NSObjectProtocol] = []
    private var timer: Timer?
    var onLayoutStateChanged: (() -> Void)?
    init(preferences: PreferencesStore = PreferencesStore(), engine: MenuBarEngine? = nil, supportsHiding: Bool? = nil) {
        self.preferences = preferences
        prefersLivePreviews = preferences.prefersLivePreviews
        let legacyHiding = supportsHiding ?? MenuBarGroupGeometry.supportsHiding(osMajorVersion: ProcessInfo.processInfo.operatingSystemVersion.majorVersion)
        self.supportsHiding = legacyHiding
        let testing = NSClassFromString("XCTestCase") != nil ||
            ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        if let suppliedMac27Engine = engine as? AppHidingEngine {
            mac27 = suppliedMac27Engine
        } else if #available(macOS 27.0, *), engine == nil, supportsHiding == nil, !testing {
            mac27 = Mac27MenuBarEngine()
        } else {
            mac27 = nil
        }
        self.engine = engine ?? mac27 ?? NativeMenuBarEngine()
        selectedIDs = preferences.selectedNativeItems
        hiddenApplications = Set(preferences.mac27HiddenApplications)
        pendingIconEdits = preferences.draft(forApps: mac27 != nil)
        if mac27 != nil {
            pendingAppHiding = hiddenApplications
        } else if legacyHiding {
            restoreNativeHiding()
        } else if !testing || supportsHiding != nil {
            preferences.layoutManagementEnabled = false
        }
        self.engine.visibility = { [weak self] hidden in
            guard let self else { return }
            self.groupHidden = hidden
            if hidden && !self.usesAppHiding {
                // A temporary reveal can finish after the original click. The
                // verified layout supersedes its manual-opening instructions.
                self.automaticManagementSuspended = false
                self.dismissActivationFeedback()
            }
            self.onLayoutStateChanged?()
        }
        self.engine.message = { [weak self] text in self?.lastActivationError = text }
        self.engine.progress = { [weak self] text in self?.operationProgress = text }
        self.engine.recoveryRequired = { [weak self] in self?.automaticManagementSuspended = true }
    }
    private func restoreNativeHiding() {
        // Older layouts could keep a second copy in the menu bar.
        if !selectedIDs.isEmpty { preferences.layoutManagementEnabled = true }
        layoutManagementEnabled = preferences.layoutManagementEnabled
    }

    var preferencesExplanationPending: Bool { false }
    private var appliedSelection: [String] { usesAppHiding ? hiddenApplications.sorted() : selectedIDs }
    var pendingSelectionOrder: [String] {
        var selection = appliedSelection
        for edit in pendingIconEdits {
            if edit.selected {
                if !selection.contains(edit.id) { selection.append(edit.id) }
            } else {
                selection.removeAll { $0 == edit.id }
            }
        }
        return selection
    }
    var pendingSelectionIDs: Set<String> { Set(pendingSelectionOrder) }
    var hasPendingMenuBarChanges: Bool { pendingSelectionOrder != appliedSelection }
    var canApplyMenuBarChanges: Bool {
        hasPendingMenuBarChanges && !nativeOperationInProgress && layoutTask == nil && retryTask == nil
    }
    var canRetryHiding: Bool {
        guard activationTask == nil, retryTask == nil else { return false }
        return usesAppHiding ? !hiddenApplications.isEmpty && operationProgress == nil : supportsHiding && !selectedIDs.isEmpty
    }
    var canRestoreOriginals: Bool {
        !nativeOperationInProgress && (groupHidden || layoutManagementEnabled || hasPendingRestoration)
    }
    var hideActionTitle: String {
        if layoutOperationMessage != nil { return "Retry Hiding" }
        if !layoutManagementEnabled { return "Hide Originals" }
        return automaticManagementSuspended ? "Retry Hiding" : "Reapply Layout"
    }
    var offersHideAction: Bool {
        canRetryHiding && !nativeOperationInProgress && !hasPendingMenuBarChanges &&
            (!layoutManagementEnabled || layoutOperationMessage != nil || automaticManagementSuspended)
    }
    var overflowItems: [MenuBarItem] {
        if usesAppHiding {
            return items.filter { item in
                guard let application = item.layoutSelectionID(usesAppHiding: true) else { return false }
                return hiddenApplications.contains(application)
            }
        }
        return selectedIDs.compactMap { id in
            items.first { $0.nativeRecord?.persistentID == id }
        }
    }
    func startMonitoring() {
        if hasPendingRestoration { beginAppLayout(hidden: false, automatic: true) }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in Task { @MainActor in self?.refresh() } }
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification, NSWorkspace.didWakeNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.requestAutomaticReapply() }
            })
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.requestAutomaticReapply(resetDividerFrame: true) }
        })
    }
    private func requestAutomaticReapply(resetDividerFrame: Bool = false) {
        if resetDividerFrame { dividerFrame = nil }
        needsReapply = true; previousSignature = []; refresh()
    }
    func pauseForSetup() {
        cancelMenuBarWork()
        previousSignature = []
        needsReapply = true
    }
    private func cancelMenuBarWork() {
        refreshTask?.cancel()
        retryTask?.cancel()
        activationTask?.cancel()
        layoutTask?.cancel()
        cancelPendingCapture()
        engine.cancel()
    }
    func refresh() {
        guard hasMenuBarAccess() else { return }
        // A menu can launch another app. Its launch notification must not move
        // the icon that is still anchoring the open menu. The next poll resumes.
        guard !engine.waitingForMenuDismissal else { return }
        guard refreshTask == nil, layoutTask == nil, !nativeOperationInProgress else { refreshRequested = true; return }
        refreshTask = Task { [weak self] in
            guard let self else { return }
            defer {
                self.refreshTask = nil
                if self.refreshRequested { self.refreshRequested = false; self.refresh() }
            }
            do {
                try Task.checkCancellation()
                var snapshot = try await self.engine.discover()
                guard !Task.isCancelled else { return }
                if !self.usesAppHiding, NativeLayoutPolicy.hasUnresolvedSelection(
                    previous: self.selectedIDs.compactMap { self.records[$0] }, current: snapshot
                ) {
                    // Keep the last coherent preview through one animation.
                    // A second unresolved reading is shown as unavailable.
                    try await Task.sleep(for: .milliseconds(500))
                    guard self.hasMenuBarAccess(), !self.engine.waitingForMenuDismissal else { return }
                    guard self.layoutTask == nil, !self.nativeOperationInProgress else {
                        self.refreshRequested = true
                        return
                    }
                    snapshot = try await self.engine.discover()
                }
                guard !Task.isCancelled, !self.engine.waitingForMenuDismissal else { return }
                guard self.layoutTask == nil, !self.nativeOperationInProgress else {
                    self.refreshRequested = true
                    return
                }
                // A saved icon may arrive well after its app launched, or return
                // in a new window. Wait for the usual two matching snapshots.
                if !self.usesAppHiding, !self.needsReapply, self.layoutManagementEnabled,
                   !self.automaticManagementSuspended, snapshot.contains(where: { record in
                       guard let id = record.persistentID, self.selectedIDs.contains(id),
                             !record.isOwnControl, !MenuBarSystemItemClassifier.isProtected(record.title, owner: record.bundleIdentifier)
                       else { return false }
                       return self.records[id]?.windowID != record.windowID
                   }) {
                    self.needsReapply = true
                }
                self.updateInventory(snapshot)
                if self.usesAppHiding {
                    if !self.pendingAppHiding.isEmpty, !self.automaticManagementSuspended {
                        self.beginAppLayout(hidden: true, automatic: true)
                    }
                    return
                }
                let eligibleIDs = snapshot.compactMap { record -> String? in
                    guard let id = record.persistentID, !record.isOwnControl,
                          !MenuBarSystemItemClassifier.isProtected(record.title, owner: record.bundleIdentifier) else { return nil }
                    return id
                }
                let savedKnownIDs = self.preferences.knownNativeItems
                let priorOrder = self.preferences.verifiedNativeOrder
                var knownIDs = Set(savedKnownIDs ?? (priorOrder.isEmpty ? eligibleIDs : priorOrder))
                let newIDs = savedKnownIDs == nil && priorOrder.isEmpty ? [] : eligibleIDs.filter { !knownIDs.contains($0) }
                knownIDs.formUnion(eligibleIDs)
                if knownIDs != Set(savedKnownIDs ?? []) { self.preferences.knownNativeItems = knownIDs.sorted() }
                let mayPlaceNewItems = self.preferences.movesNewIcons && self.layoutManagementEnabled &&
                    !self.hasPendingMenuBarChanges && !self.automaticManagementSuspended && !self.nativeOperationInProgress
                let newlySelected = mayPlaceNewItems ? newIDs.filter { !self.selectedIDs.contains($0) } : []
                if !newlySelected.isEmpty {
                    self.selectedIDs.append(contentsOf: newlySelected)
                    self.preferences.selectedNativeItems = self.selectedIDs
                    self.needsReapply = false
                    self.applyLayout(automatic: true)
                }
                let signature = Set(snapshot.map { "\($0.windowID)|\($0.persistentID ?? "?")|\(Int($0.frame.minX))|\(Int($0.frame.minY))" })
                if signature == self.previousSignature, self.preferences.nativeSelectionMigrationPending,
                   let divider = snapshot.first(where: { $0.isOwnControl && $0.accessibilityIdentifier == "OverflowBarHiddenSection" }),
                   snapshot.filter({ !$0.isOwnControl && $0.displayID == divider.displayID }).allSatisfy({ $0.persistentID != nil }) {
                    let group = snapshot.filter { !$0.isOwnControl && !MenuBarSystemItemClassifier.isProtected($0.title, owner: $0.bundleIdentifier) && $0.displayID == divider.displayID && $0.frame.maxX <= divider.frame.minX }.sorted { $0.frame.minX < $1.frame.minX }.map(\.id)
                    self.preferences.importNativeSelection(resolvedIDs: Set(snapshot.compactMap(\.persistentID)), observedGroup: group)
                    self.selectedIDs = self.preferences.selectedNativeItems
                    if self.supportsHiding { self.restoreNativeHiding() }
                }
                let resolvedIDs = Set(snapshot.compactMap(\.persistentID))
                let hasDivider = snapshot.contains { $0.isOwnControl && $0.accessibilityIdentifier == "OverflowBarHiddenSection" }
                let hasArrow = snapshot.contains { $0.isOwnControl && $0.accessibilityIdentifier == "OverflowBarControlItem" }
                // A window title is often unavailable without Screen Recording.
                // Use the same Accessibility identities as the layout engine,
                // and wait for two matching inventories before rebuilding a host.
                if !self.checkedStartupControls && self.supportsHiding {
                    if hasDivider && hasArrow {
                        self.checkedStartupControls = true
                    } else if !signature.isEmpty, signature == self.previousSignature,
                              !self.nativeOperationInProgress, let recover = self.onControlsRecoveryRequested {
                        self.checkedStartupControls = true
                        self.previousSignature = []
                        recover()
                        return
                    }
                }
                if self.layoutTask == nil, self.needsReapply && signature == self.previousSignature && !signature.isEmpty,
                   let divider = snapshot.first(where: { $0.isOwnControl && $0.accessibilityIdentifier == "OverflowBarHiddenSection" }),
                   NativeLayoutPolicy.isReadyToReapply(selected: Set(self.selectedIDs), resolved: resolvedIDs, hasDivider: hasDivider, hasArrow: hasArrow) {
                    self.needsReapply = false
                    let items = snapshot.filter { !$0.isOwnControl && $0.displayID == divider.displayID }.map { (id: $0.id, frame: $0.frame) }
                    let dividerFrame = MenuBarGroupGeometry.membershipFrame(compactFrame: self.dividerFrame, currentFrame: divider.frame) ?? divider.frame
                    let layoutStillHidden = NativeLayoutPolicy.hiddenPlacementIsVerified(groupHidden: self.groupHidden, items: items, divider: dividerFrame, selected: Set(self.selectedIDs))
                    if !layoutStillHidden && !self.automaticManagementSuspended && self.layoutManagementEnabled && !self.selectedIDs.isEmpty { self.applyLayout(automatic: true) }
                }
                self.previousSignature = signature
            } catch {
                guard !Task.isCancelled else { return }
                self.isLoadingInventory = false
                self.discoveryMessage = "Couldn’t refresh menu bar icons."
            }
        }
    }
    func updateInventory(_ snapshot: [EngineItemRecord]) {
        if isLoadingInventory { isLoadingInventory = false }
        if discoveryMessage != nil { discoveryMessage = nil }
        let old = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let publicItems = snapshot.filter { !$0.isOwnControl }
        records = Dictionary(snapshot.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        items = publicItems.map { record in
            let app = record.sourcePID.flatMap(NSRunningApplication.init(processIdentifier:))
            let ownerName = app?.localizedName ?? (record.persistentID == nil ? "Unknown item" : record.bundleIdentifier.map { String($0.split(separator: ".").last ?? "App").capitalized } ?? "macOS")
            let isProtected = usesAppHiding
                ? record.bundleIdentifier?.lowercased().hasPrefix("com.apple.") == true
                : MenuBarSystemItemClassifier.isProtected(record.title, owner: record.bundleIdentifier)
            let previous = old[record.id]
            let image = previous?.windowID == record.captureWindowID ? previous?.iconImage : nil
            let item = MenuBarItem(id: record.id, title: record.title, ownerName: ownerName, bundleIdentifier: record.bundleIdentifier, frame: record.frame, axElement: nil, iconImage: image, applicationIcon: app?.icon, supportsPressAction: record.supportsPress, windowID: record.captureWindowID, ownerPID: record.ownerPID, isProtectedSystemItem: isProtected)
            item.nativeRecord = record
            return item
        }.sorted { $0.frame.minX < $1.frame.minX }
    }
    func setSelected(_ item: MenuBarItem, selected: Bool) {
        guard !nativeOperationInProgress, let selectionID = item.layoutSelectionID(usesAppHiding: usesAppHiding),
              pendingSelectionIDs.contains(selectionID) != selected else { return }
        var edits = pendingIconEdits.filter { $0.id != selectionID }
        if appliedSelection.contains(selectionID) != selected {
            edits.append(.init(id: selectionID, selected: selected))
        }
        replaceDraft(edits, action: selected ? "Move to Second Row" : "Move to Menu Bar")
    }

    private func replaceDraft(_ edits: [PreferencesStore.LayoutEdit], action: String) {
        let previous = pendingIconEdits
        layoutUndoManager.registerUndo(withTarget: self) { store in
            store.replaceDraft(previous, action: action)
        }
        layoutUndoManager.setActionName(action)
        pendingIconEdits = edits
    }

    func applyMenuBarChanges() {
        guard canApplyMenuBarChanges, hasMenuBarAccess() else { return }
        let selection = pendingSelectionOrder
        clearDraftAndHistory()
        commitSelection(selection)
    }

    func dismissActivationFeedback() {
        if lastActivationError != nil { lastActivationError = nil }
    }

    func discardMenuBarChanges() {
        guard !pendingIconEdits.isEmpty else { return }
        dismissActivationFeedback()
        replaceDraft([], action: "Discard Changes")
    }

    private func clearDraftAndHistory() {
        dismissActivationFeedback()
        layoutUndoManager.removeAllActions(withTarget: self)
        pendingIconEdits = []
    }

    private func commitSelection(_ ids: [String]) {
        let wasManagingLayout = layoutManagementEnabled || groupHidden
        if usesAppHiding {
            hiddenApplications = Set(ids)
            preferences.mac27HiddenApplications = hiddenApplications.sorted()
            if !hiddenApplications.isEmpty || wasManagingLayout {
                beginAppLayout(hidden: !hiddenApplications.isEmpty)
            }
            return
        }
        selectedIDs = ids
        cancelPendingCapture()
        for item in items where !ids.contains(item.id) && item.iconImage != nil { item.iconImage = nil }
        unavailablePreviewIDs.formIntersection(ids)
        preferences.selectedNativeItems = ids
        layoutManagementEnabled = supportsHiding && !ids.isEmpty
        preferences.layoutManagementEnabled = layoutManagementEnabled
        automaticManagementSuspended = !layoutManagementEnabled
        if layoutManagementEnabled || wasManagingLayout { applyLayout(automatic: false) }
        else { layoutOperationMessage = supportsHiding ? nil : "Hiding icons is unavailable on this macOS version." }
    }
    func setLayoutManagementEnabled(_ enabled: Bool) {
        guard hasMenuBarAccess() else { return }
        dismissActivationFeedback()
        if usesAppHiding {
            beginAppLayout(hidden: enabled && !hiddenApplications.isEmpty)
            return
        }
        if !supportsHiding {
            layoutManagementEnabled = false
            preferences.layoutManagementEnabled = false
            automaticManagementSuspended = true
            layoutOperationMessage = "Hiding icons is unavailable on this macOS version."
            return
        }
        if !enabled { cancelActiveOperation() }
        layoutManagementEnabled = enabled && !selectedIDs.isEmpty
        automaticManagementSuspended = !layoutManagementEnabled
        preferences.layoutManagementEnabled = layoutManagementEnabled
        applyLayout(automatic: false)
    }
    func openSystemMenuBarSettings() {
        dismissActivationFeedback()
        mac27?.openSettings()
    }

    private func beginAppLayout(hidden: Bool, automatic: Bool = false) {
        guard let mac27, layoutTask == nil, activationTask == nil else { return }
        // Keep saved apps pending until their icons have been discovered. Only
        // an explicit restore should cancel this work during startup recovery.
        if hidden && !pendingAppHiding.isEmpty {
            pendingAppHiding.formIntersection(hiddenApplications)
            let available = hidableApplications.map(\.bundleIdentifier)
            if automatic && pendingAppHiding.isDisjoint(with: available) { return }
            pendingAppHiding.subtract(available)
        } else if !hidden && !automatic {
            pendingAppHiding.removeAll()
        }
        if !automatic { automaticManagementSuspended = !hidden }
        layoutManagementEnabled = hidden
        operationProgress = hidden ? "Updating app visibility" : "Restoring original icons"
        let applications = hiddenApplications.subtracting(pendingAppHiding).sorted()
        layoutTask = Task { [weak self] in
            guard let self else { return }
            defer {
                self.layoutTask = nil
                self.operationProgress = nil
                self.refresh()
            }
            do {
                try Task.checkCancellation()
                try await mac27.apply(selected: applications, hidden: hidden, automatic: automatic)
                guard !Task.isCancelled else { return }
                self.layoutOperationMessage = nil
            } catch {
                guard !Task.isCancelled else { return }
                self.pendingAppHiding.removeAll()
                self.layoutOperationMessage = error.localizedDescription
            }
        }
    }

    private func applyLayout(automatic: Bool) {
        guard supportsHiding else { return }
        guard layoutTask == nil else { layoutOperationMessage = "A layout operation is already running. Cancel it before changing selection."; return }
        if !automatic { retriedAutomaticPlacement = false }
        operationProgress = "Finding menu bar icons"
        let selection = selectedIDs
        let hidden = layoutManagementEnabled && !selection.isEmpty
        layoutTask = Task { [weak self] in
            guard let self else { return }
            defer {
                self.layoutTask = nil
                self.operationProgress = nil
                if self.refreshRequested { self.refreshRequested = false; self.refresh() }
            }
            do {
                try Task.checkCancellation()
                try await self.engine.apply(selected: selection, hidden: hidden, automatic: automatic)
                guard !Task.isCancelled else { return }
                self.retriedAutomaticPlacement = false
                // Revealing uses the existing positions without rediscovery.
                if hidden { self.updateInventory(self.engine.records) }
                self.layoutOperationMessage = nil
            } catch {
                // A setup pause must not suspend automatic hiding after access returns.
                guard !Task.isCancelled else { return }
                // Control Center can still be arranging its icons after login.
                // Give a failed move one more settled inventory, subject to the
                // engine's move limits. Never repeat a manual action or a denial.
                if automatic, hidden, case EngineError.moveFailed = error,
                   !self.retriedAutomaticPlacement, !self.automaticManagementSuspended,
                   self.selectedIDs == selection, self.layoutManagementEnabled {
                    self.retriedAutomaticPlacement = true
                    self.previousSignature = []
                    self.needsReapply = true
                    return
                }
                self.automaticManagementSuspended = true
                self.layoutOperationMessage = error.localizedDescription
            }
        }
    }
    func retryHidingSelectedIcons() {
        guard canRetryHiding, hasMenuBarAccess() else { return }
        dismissActivationFeedback()
        if usesAppHiding { beginAppLayout(hidden: true); return }
        retryTask = Task { [weak self] in
            guard let self else { return }
            defer { self.retryTask = nil }
            guard !Task.isCancelled else { return }
            let currentLayout = self.layoutTask
            currentLayout?.cancel()
            self.engine.cancel()
            await currentLayout?.value
            guard !Task.isCancelled else { return }
            self.setLayoutManagementEnabled(true)
            let retryLayout = self.layoutTask
            await retryLayout?.value
        }
    }
    func cancelOperation() {
        dismissActivationFeedback()
        cancelActiveOperation()
        layoutOperationMessage = usesAppHiding ? "Canceled. Choose Restore Originals to undo any changes." : "Canceled. Menu bar icons are visible."
    }
    private func cancelActiveOperation() {
        automaticManagementSuspended = true
        activationTask?.cancel(); layoutTask?.cancel(); cancelPendingCapture(); engine.cancel()
    }
    func restoreAllAndDisable() {
        guard hasMenuBarAccess() else { return }
        clearDraftAndHistory()
        if usesAppHiding {
            hiddenApplications = []
            preferences.mac27HiddenApplications = []
            preferences.saveDraft([], forApps: false)
            selectedIDs = []
            preferences.selectedNativeItems = []
            beginAppLayout(hidden: false)
            return
        }
        onControlsRecoveryRequested?()
        preferences.resetLayoutState()
        preferences.selectedNativeItems = []
        selectedIDs = []
        setLayoutManagementEnabled(false)
    }
    func prepareForTermination(completion: @escaping () -> Void) {
        cancelMenuBarWork()
        if let mac27 {
            Task {
                await mac27.restoreForQuit()
                completion()
            }
        } else {
            completion()
        }
    }
    func cancelPendingCapture() {
        previewCounts = nil
        captureGeneration += 1; captureTask?.cancel(); captureTask = nil; captureCallbacks.cancel()
    }
    func setScreenRecordingAllowed(_ allowed: Bool) {
        screenRecordingAllowed = allowed
        updatePreviewAccess()
    }

    private func updatePreviewAccess() {
        let enabled = screenRecordingAllowed && prefersLivePreviews
        guard !usesAppHiding, enabled != livePreviewsEnabled else { return }
        livePreviewsEnabled = enabled
        if !enabled {
            cancelPendingCapture()
            for item in items where item.iconImage != nil { item.iconImage = nil }
            unavailablePreviewIDs = []
        }
        onPreviewAccessChanged?()
    }

    func refreshImages(completion: (() -> Void)? = nil) {
        guard livePreviewsEnabled, hasMenuBarAccess() else { completion?(); return }
        captureCallbacks.append(completion)
        guard captureTask == nil else { return }
        let selected = overflowItems.compactMap(\.nativeRecord)
        guard !selected.isEmpty else { captureCallbacks.complete(); return }
        captureGeneration += 1; let generation = captureGeneration
        captureTask = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            let frames = await self.engine.capture(selected)
            guard self.captureGeneration == generation else { return }
            self.captureTask = nil
            var capturedIDs = Set<String>()
            for frame in frames {
                guard let provider = CGDataProvider(data: frame.pixels as CFData),
                      let image = CGImage(width: frame.width, height: frame.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: frame.bytesPerRow, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { continue }
                let captured = NSImage(cgImage: image, size: CGSize(width: Double(frame.width) / frame.scale, height: Double(frame.height) / frame.scale))
                captured.isTemplate = EngineCaptureFrame.isMonochrome(frame.pixels)
                if let source = selected.first(where: { $0.captureWindowID == frame.windowID }),
                   let item = self.overflowItems.first(where: { $0.id == source.id && $0.windowID == frame.windowID }) {
                    item.iconImage = captured
                    capturedIDs.insert(item.id)
                }
            }
            if self.previewCounts?.loaded != capturedIDs.count || self.previewCounts?.total != selected.count {
                self.previewCounts = (capturedIDs.count, selected.count)
                Logger(subsystem: "com.overflowbar.app", category: "previews")
                    .info("Loaded \(capturedIDs.count, privacy: .public) of \(selected.count, privacy: .public) icon previews")
            }
            self.unavailablePreviewIDs = Set(selected.map(\.id)).subtracting(capturedIDs)
            for item in self.overflowItems where self.unavailablePreviewIDs.contains(item.id) && item.iconImage != nil {
                item.iconImage = nil
            }
            self.objectWillChange.send(); self.captureCallbacks.complete()
        }
    }
    func activate(_ item: MenuBarItem, mouseButton: CGMouseButton = .left, completion: ((MenuBarActivationResult) -> Void)? = nil) {
        guard hasMenuBarAccess() else { completion?(.unavailable); return }
        guard !nativeOperationInProgress else { completion?(.unavailable); return }
        lastActivationError = nil
        activationTask = Task { [weak self] in
            guard let self else { completion?(.unavailable); return }
            defer {
                self.activationTask = nil
                if self.refreshRequested { self.refreshRequested = false; self.refresh() }
            }
            guard !Task.isCancelled else { completion?(.unavailable); return }
            let result = await self.engine.activate(item.id, button: mouseButton)
            guard !Task.isCancelled else { completion?(.unavailable); return }
            if result == .activated {
                self.usage.recordOpen(bundleID: item.bundleIdentifier)
            } else if result != .unavailable {
                self.automaticManagementSuspended = true
            }
            if !self.usesAppHiding, self.lastActivationError == nil {
                self.lastActivationError = result.layoutMessage(groupHidden: self.groupHidden, ownerName: item.ownerName)
            }
            if !self.usesAppHiding, result == .unobserved { self.lastActivationError = "If the menu didn’t open, click the original icon in the menu bar." }
            completion?(result)
        }
    }
    func revealOriginals() { setLayoutManagementEnabled(false) }
    func refreshIfWindowSetChanged(immediate: Bool = false) { refresh() }
    func nativeControlFrame(_ name: String) -> CGRect? {
        guard let item = engine.records.first(where: { $0.isOwnControl && $0.accessibilityIdentifier == name }),
              let display = item.displayID,
              let screen = NSScreen.screens.first(where: { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == display }) else { return nil }
        let bounds = CGDisplayBounds(display)
        return CGRect(x: screen.frame.minX + item.frame.minX - bounds.minX, y: screen.frame.maxY - item.frame.maxY + bounds.minY, width: item.frame.width, height: item.frame.height)
    }
    func updateDividerFrame(_ frame: CGRect?) { dividerFrame = frame }
    func updateStatusItemWindowIDs(control: CGWindowID?, hidden: CGWindowID?) { refresh() }
    func showManualGroupingExplanation() { }
    deinit {
        timer?.invalidate()
        for observer in observers { NotificationCenter.default.removeObserver(observer); NSWorkspace.shared.notificationCenter.removeObserver(observer) }
    }
}

extension MenuBarItem {
    func layoutSelectionID(usesAppHiding: Bool) -> String? {
        guard !isProtectedSystemItem, let nativeRecord else { return nil }
        if usesAppHiding {
            return MenuBarSwitchTarget(item: nativeRecord, appName: ownerName)?.bundleIdentifier
        }
        return nativeRecord.persistentID
    }
}
