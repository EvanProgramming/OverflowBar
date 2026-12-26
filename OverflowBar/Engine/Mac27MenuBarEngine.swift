import AppKit
import ApplicationServices

@MainActor protocol AppHidingEngine: MenuBarEngine {
    var hasPendingRestoration: Bool { get }
    func restoreForQuit() async
    func openSettings()
}

@MainActor final class Mac27MenuBarEngine: AppHidingEngine {
    private let worker = EngineWorkerClient()
    private lazy var journal = Mac27SwitchJournal(
        url: URL.applicationSupportDirectory.appendingPathComponent("OverflowBar/MenuBarSwitchRecovery.json")
    ) { [weak self] target, expected, desired in
        guard let self else { throw CancellationError() }
        return try await self.accessSwitch(MenuBarSwitchRequest(target: target, expected: expected, desired: desired))
    }
    private var settingsForSession: NSRunningApplication?
    private var launchedSettingsForSession = false
    private var rehideTask: Task<Void, Never>?
    var waitingForMenuDismissal: Bool { rehideTask != nil }
    private var temporarilyRevealed: MenuBarSwitchTarget?
    private var busy = false
    private var isStopping = false
    private var ownedThisSession: Set<MenuBarSwitchTarget> = []
    private var manuallyRevealed: Set<MenuBarSwitchTarget> = []
    private var switchTargetsBySource: [String: MenuBarSwitchTarget] = [:]
    private(set) var records: [EngineItemRecord] = []
    var visibility: ((Bool) -> Void)?
    var message: ((String) -> Void)?
    var progress: ((String?) -> Void)?
    var recoveryRequired: (() -> Void)?

    var hasPendingRestoration: Bool { journal.needsRecovery }

    func discover() async throws -> [EngineItemRecord] {
        let live = try await worker.discover()
        var retainedBundles = Set(journal.pending.map(\.bundleIdentifier))
        retainedBundles.formUnion(switchTargetsBySource.compactMap { source, target in
            journal.pending.contains(target) ? source : nil
        })
        let liveBundles = Set(live.compactMap(\.bundleIdentifier))
        records = live + records.filter { previous in
            guard let bundle = previous.bundleIdentifier else { return false }
            return retainedBundles.contains(bundle) && !liveBundles.contains(bundle)
        }
        return records
    }

    func apply(selected: [String], hidden: Bool, automatic: Bool) async throws {
        guard !busy, !isStopping else { throw EngineError.busy }
        busy = true
        rehideTask?.cancel()
        let previousRehide = rehideTask
        // A previous rehide may already be verifying a write.
        await previousRehide?.value
        defer {
            busy = false
            visibility?(!journal.pending.isEmpty)
        }
        do {
            try await applySwitches(selected: selected, hidden: hidden, automatic: automatic)
        } catch {
            await finishSettingsSession()
            throw error
        }
        await finishSettingsSession()
    }

    private func applySwitches(selected: [String], hidden: Bool, automatic: Bool) async throws {
        if !automatic { manuallyRevealed.removeAll() }
        let wanted = hidden ? Set(selected) : []
        switchTargetsBySource = switchTargetsBySource.filter {
            wanted.contains($0.key) && journal.pending.contains($0.value)
        }
        var failures: [String] = []
        if hidden {
            guard AXIsProcessTrusted() else { throw EngineError.permission }
            for source in wanted.sorted() where switchTargetsBySource[source] == nil {
                try Task.checkCancellation()
                guard !isStopping else { throw CancellationError() }
                guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: source)
                    .first(where: { !$0.isTerminated }), let name = app.localizedName else {
                    failures.append(source)
                    continue
                }
                let candidate = MenuBarSwitchTarget(bundleIdentifier: source, name: name)
                guard candidate.isThirdParty else { failures.append(name); continue }
                do {
                    let request = MenuBarSwitchRequest(target: candidate, expected: nil, desired: nil,
                                                       allowsContainingApplication: true)
                    let state = try await accessSwitch(request)
                    guard let owner = state.resolvedTarget, owner.isThirdParty else { throw EngineError.unresolved }
                    switchTargetsBySource[source] = owner
                } catch {
                    failures.append(name)
                }
            }
        }
        let targets = Set(switchTargetsBySource.values)
        manuallyRevealed.formIntersection(targets)
        for target in journal.pending where !targets.contains(target) || !ownedThisSession.contains(target) {
            do {
                try await journal.restore(target)
                ownedThisSession.remove(target)
                if temporarilyRevealed == target { temporarilyRevealed = nil }
            } catch { failures.append(target.name) }
        }
        guard hidden else {
            if journal.needsRecovery { throw EngineError.settingsSwitchUnavailable }
            return
        }
        guard !journal.pending.contains(where: { !ownedThisSession.contains($0) }) else { throw EngineError.settingsSwitchUnavailable }
        if let target = temporarilyRevealed {
            try await journal.rehide(target)
            temporarilyRevealed = nil
        }
        for target in targets.sorted(by: { $0.bundleIdentifier < $1.bundleIdentifier }) {
            try Task.checkCancellation()
            guard !isStopping else { throw CancellationError() }
            guard !manuallyRevealed.contains(target) else { continue }
            do {
                // A selection change only needs to update the affected apps.
                // An explicit retry still checks for changes in System Settings.
                if journal.pending.contains(target) {
                    if !automatic { try await journal.rehide(target) }
                } else if try await journal.hide(target) {
                    ownedThisSession.insert(target)
                }
            } catch {
                failures.append(target.name)
            }
        }
        if !failures.isEmpty { throw Mac27SwitchFailure(apps: failures) }
    }

    func capture(_ items: [EngineItemRecord]) async -> [EngineCaptureFrame] { [] }

    func activate(_ id: String, button: CGMouseButton) async -> MenuBarActivationResult {
        guard !busy, !isStopping, rehideTask == nil else {
            message?("Finish using the open menu before selecting another icon.")
            return .unavailable
        }
        busy = true
        defer { busy = false }
        var revealed: MenuBarSwitchTarget?
        do {
            guard let saved = records.first(where: { $0.id == id && !$0.isOwnControl }) else { throw EngineError.unresolved }
            try Task.checkCancellation()
            guard !isStopping else { throw CancellationError() }
            let switchBundle = saved.bundleIdentifier.map { switchTargetsBySource[$0]?.bundleIdentifier ?? $0 }
            if let target = journal.pending.first(where: { $0.bundleIdentifier == switchBundle }) {
                temporarilyRevealed = target
                if try await journal.revealTemporarily(target) {
                    revealed = target
                } else {
                    try leaveAccessible(target)
                }
                await finishSettingsSession()
            }
            try Task.checkCancellation()
            guard !isStopping else { throw CancellationError() }
            let observation = revealed.map { _ in Mac27MenuObservation(item: saved) }
            let before = observation == nil ? [] : interfaceWindows(for: saved)
            let activated = await worker.activateMac27Item(saved, contextMenu: button == .right)
            if activated == false { throw EngineError.unresolved }
            if let revealed, let observation, !isStopping {
                observation.beginObservingDismissal()
                monitorDismissal(for: revealed, item: saved, before: before, observation: observation)
            }
            guard activated == true else {
                message?("The app took too long to confirm that it opened. You can open the icon from the menu bar if needed.")
                return .unobserved
            }
            return .activated
        } catch {
            if !isStopping, !(error is CancellationError) {
                if let revealed { try? leaveAccessible(revealed) }
                await finishSettingsSession()
                message?("Open the original in the menu bar or its overflow. For a hidden app, use Restore Originals if the switch needs recovery.")
                return .manualFallback
            }
            await finishSettingsSession()
            return .unavailable
        }
    }

    private func interfaceWindows(for item: EngineItemRecord) -> Set<CGWindowID> {
        let rows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as? [[String: Any]] ?? []
        return Set(rows.compactMap { row in
            guard let owner = row[kCGWindowOwnerPID as String] as? Int32,
                  owner == item.sourcePID || owner == item.ownerPID,
                  let layer = row[kCGWindowLayer as String] as? Int, layer > 0,
                  let frame = NativeWindowBridge.bounds(row), frame.height >= 24, frame.width > 4,
                  owner == item.sourcePID || item.frame.isEmpty ||
                    frame.intersects(item.frame.insetBy(dx: -350, dy: -180)) else { return nil }
            return row[kCGWindowNumber as String] as? CGWindowID
        })
    }

    private func monitorDismissal(for target: MenuBarSwitchTarget, item: EngineItemRecord,
                                  before: Set<CGWindowID>, observation: Mac27MenuObservation) {
        rehideTask = Task { [weak self] in
            guard let self else { return }
            defer { self.rehideTask = nil }
            do {
                var dismissal = Mac27MenuDismissal()
                let started = ContinuousClock.now
                let fastPollingUntil = started.advanced(by: .seconds(5))
                let deadline = started.advanced(by: .seconds(120))
                while ContinuousClock.now < deadline {
                    try Task.checkCancellation()
                    let isVisible = observation.menuIsOpen || !self.interfaceWindows(for: item).isSubset(of: before)
                    if dismissal.shouldRehide(interfaceVisible: isVisible, menuClosed: observation.menuClosed,
                                               dismissalInput: observation.dismissalInput) {
                        try await self.journal.rehide(target)
                        self.temporarilyRevealed = nil
                        break
                    }
                    try await Task.sleep(for: .milliseconds(ContinuousClock.now < fastPollingUntil ? 100 : 250))
                }
                try Task.checkCancellation()
                if self.temporarilyRevealed == target { try self.leaveAccessible(target) }
            } catch {
                if !Task.isCancelled, !self.isStopping {
                    // A failed readback does not tell us whether the rehide
                    // took effect. Keep recovery pending until restored.
                    do {
                        try await self.journal.restore(target)
                        self.temporarilyRevealed = nil
                        self.ownedThisSession.remove(target)
                        self.manuallyRevealed.insert(target)
                        self.visibility?(!self.journal.pending.isEmpty)
                        self.recoveryRequired?()
                        self.message?("The original stayed accessible. Use Retry Hiding to hide it again.")
                    } catch {
                        self.message?("The app’s switch needs recovery. In Menu Bar Layout, choose Layout Actions → Restore Originals.")
                    }
                }
            }
            await self.finishSettingsSession()
        }
    }

    private func leaveAccessible(_ target: MenuBarSwitchTarget) throws {
        try journal.relinquish(target)
        if temporarilyRevealed == target { temporarilyRevealed = nil }
        manuallyRevealed.insert(target)
        ownedThisSession.remove(target)
        visibility?(!journal.pending.isEmpty)
        recoveryRequired?()
    }

    func cancel() { rehideTask?.cancel() }

    func restoreForQuit() async {
        isStopping = true
        rehideTask?.cancel()
        await rehideTask?.value
        while busy && !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(50))
        }
        for target in journal.pending {
            guard !Task.isCancelled else { break }
            try? await journal.restore(target)
        }
        await finishSettingsSession()
    }

    func openSettings() {
        NSWorkspace.shared.open(MenuBarSwitchTarget.paneURL)
    }

    private func accessSwitch(_ request: MenuBarSwitchRequest) async throws -> MenuBarSwitchState {
        try await openSettingsInBackgroundIfNeeded()
        return try await worker.menuBarSwitch(request)
    }

    private func openSettingsInBackgroundIfNeeded() async throws {
        guard AXIsProcessTrusted() else { throw EngineError.permission }
        if let settingsForSession, !settingsForSession.isTerminated { return }
        let existing = NSRunningApplication.runningApplications(withBundleIdentifier: MenuBarSwitchTarget.settingsBundle).first
        let options = NSWorkspace.OpenConfiguration()
        options.activates = false
        options.addsToRecentItems = false
        let url = MenuBarSwitchTarget.paneURL
        let settings = try await NSWorkspace.shared.open(url, configuration: options)
        guard settings.bundleIdentifier == MenuBarSwitchTarget.settingsBundle else { throw EngineError.settingsSwitchUnavailable }
        settingsForSession = settings
        launchedSettingsForSession = existing == nil
    }

    private func finishSettingsSession() async {
        guard let settings = settingsForSession else { return }
        let launched = launchedSettingsForSession
        settingsForSession = nil
        launchedSettingsForSession = false
        await worker.closeMenuBarControls(windowOwner: settings.processIdentifier)
        if launched, !settings.isTerminated, settings.terminate() {
            let deadline = ContinuousClock.now.advanced(by: .milliseconds(350))
            while !settings.isTerminated, ContinuousClock.now < deadline, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(30))
            }
        }
    }
}

private struct Mac27SwitchFailure: LocalizedError {
    let apps: [String]
    var errorDescription: String? {
        "Couldn’t verify visibility for \(apps.joined(separator: ", ")). Check their switches under Menu Bar Controls in System Settings."
    }
}
