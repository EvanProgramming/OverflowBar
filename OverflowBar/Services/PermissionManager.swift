import AppKit
import ApplicationServices
import CoreGraphics
import CoreServices
import OSLog

@MainActor
final class PermissionManager: ObservableObject {
    enum AccessibilityStatus {
        case idle, waiting, unavailable, enabled
    }

    @Published private(set) var accessibilityStatus: AccessibilityStatus = .idle
    @Published private(set) var screenRecordingGranted = false {
        didSet { if screenRecordingGranted { preferences?.noteApproval(.screenRecording) } }
    }
    @Published private(set) var hasRequestedScreenRecording = false
    @Published private(set) var repairing: GuidedPermission?
    @Published private(set) var failedRepair: GuidedPermission?
    @Published private var repaired = Set<GuidedPermission>()
    var accessibilityGranted: Bool { accessibilityStatus == .enabled }

    private let preferences: PreferencesStore?
    private let checkAccessibility: () -> Bool
    private let checkScreenRecording: () -> Bool
    private let checkCaptureWorker: @MainActor () async -> Bool?
    private let requestFromCaptureWorker: @MainActor () async -> Bool
    private var askedForCaptureInHost = false
    private var verifiedByWorker = false
    private var probeGeneration = 0
    private let registerApplication: (URL) -> Void
    private let promptForAccessibility: () -> Void
    private let promptForScreenRecording: () -> Void
    private let resetPermission: (GuidedPermission) async -> Bool
    private let guide: PermissionGuiding
    private let pollInterval: Duration
    private var poll: Task<Void, Never>?
    private var guidanceGeneration = 0

    init(
        preferences: PreferencesStore? = nil,
        checkAccessibility: @escaping () -> Bool = { AXIsProcessTrusted() },
        checkScreenRecording: @escaping () -> Bool = {
            if #available(macOS 27, *) { return false }
            return CGPreflightScreenCaptureAccess()
        },
        registerApplication: @escaping (URL) -> Void = { url in
            let status = LSRegisterURL(url as CFURL, true)
            if status != noErr {
                Logger(subsystem: "com.overflowbar.app", category: "permissions")
                    .error("Launch Services registration failed: \(status, privacy: .public)")
            }
        },
        promptForAccessibility: @escaping () -> Void = {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
            _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
        },
        promptForScreenRecording: @escaping () -> Void = {
            // A system prompt may take an arbitrary amount of time.
            DispatchQueue.global(qos: .userInitiated).async { _ = CGRequestScreenCaptureAccess() }
        },
        resetPermission: @escaping (GuidedPermission) async -> Bool = PermissionRecovery.reset,
        checkCaptureWorker: @escaping @MainActor () async -> Bool? = {
            let client = EngineWorkerClient()
            defer { client.cancel() }
            return await client.preflightCapture()
        },
        requestFromCaptureWorker: @escaping @MainActor () async -> Bool = {
            let client = EngineWorkerClient()
            defer { client.cancel() }
            return await client.requestCapturePermission()
        },
        guide: PermissionGuiding? = nil,
        pollInterval: Duration = .milliseconds(500)
    ) {
        self.preferences = preferences
        self.checkAccessibility = checkAccessibility
        self.checkScreenRecording = checkScreenRecording
        self.checkCaptureWorker = checkCaptureWorker
        self.requestFromCaptureWorker = requestFromCaptureWorker
        self.registerApplication = registerApplication
        self.promptForAccessibility = promptForAccessibility
        self.promptForScreenRecording = promptForScreenRecording
        self.resetPermission = resetPermission
        self.guide = guide ?? PermissionGuide()
        self.pollInterval = pollInterval
        refresh()
    }

    deinit { poll?.cancel() }

    func canOfferRepair(_ permission: GuidedPermission) -> Bool {
        if #available(macOS 27, *), permission == .screenRecording { return false }
        return !permission.usesPicker && !granted(permission) && !repaired.contains(permission)
    }

    func suggestsRepair(_ permission: GuidedPermission) -> Bool {
        guard canOfferRepair(permission), failedRepair != permission,
              preferences?.approvedOnOlderBuild(permission) == true else { return false }
        return permission == .accessibility ? accessibilityStatus == .idle : !hasRequestedScreenRecording
    }

    /// A running app may still see the old decision after a grant. Ask the
    /// capture process itself, without reading any pixels or prompting again.
    func refreshAfterActivation() async {
        refresh()
        guard #unavailable(macOS 27), hasRequestedScreenRecording || verifiedByWorker, repairing == nil,
              !screenRecordingGranted || verifiedByWorker else { return }
        probeGeneration += 1
        let generation = probeGeneration
        guard let allowed = await checkCaptureWorker(), generation == probeGeneration,
              !Task.isCancelled else { return }
        verifiedByWorker = allowed
        if screenRecordingGranted != allowed { screenRecordingGranted = allowed }
    }

    func refresh() {
        verifyAccessibility()
        let granted = checkScreenRecording()
        if granted {
            verifiedByWorker = false
            probeGeneration += 1
        } else if verifiedByWorker {
            // refreshAfterActivation rechecks the authority that reported the grant.
            return
        }
        if screenRecordingGranted != granted { screenRecordingGranted = granted }
    }

    @discardableResult
    func verifyAccessibility() -> Bool {
        if checkAccessibility() {
            if accessibilityStatus != .enabled {
                preferences?.noteApproval(.accessibility)
                accessibilityStatus = .enabled
            }
        } else if accessibilityStatus == .enabled {
            accessibilityStatus = .idle
        }
        return accessibilityGranted
    }

    func request(_ permission: GuidedPermission) {
        let asked = permission == .accessibility ? accessibilityStatus != .idle : hasRequestedScreenRecording
        begin(permission, inSettings: asked || permission.usesPicker)
    }

    func openSettings(_ permission: GuidedPermission) {
        begin(permission, inSettings: true)
    }

    /// Only called from the confirmation sheet, never at launch or on a timer.
    func repair(_ permission: GuidedPermission) async {
        guard repairing == nil, !Task.isCancelled else { return }
        refresh()
        guard canOfferRepair(permission) else { return }
        stopGuidance()
        let generation = guidanceGeneration
        failedRepair = nil
        repairing = permission
        defer { if repairing != nil { repairing = nil } }
        if permission == .screenRecording {
            // The switch can change while the alert is open. A transport error
            // isn't confirmation that the actual capture process lacks access.
            let decision = await checkCaptureWorker()
            guard generation == guidanceGeneration, !Task.isCancelled else { return }
            refresh()
            guard !screenRecordingGranted else { return }
            guard let decision else { failedRepair = permission; return }
            if decision {
                verifiedByWorker = true
                screenRecordingGranted = true
                return
            }
        }
        let success = await resetPermission(permission)
        guard generation == guidanceGeneration, !Task.isCancelled else { return }
        refresh()
        guard !granted(permission) else { return }
        guard success else { failedRepair = permission; return }
        repaired.insert(permission)
        repairing = nil
        // Core Graphics can cache an answered request in this process. Only
        // after an explicit repair, use the authenticated capture service to
        // make the replacement request when the host has already asked.
        let useWorker = permission == .screenRecording && askedForCaptureInHost
        begin(permission, inSettings: false, deferPrompt: useWorker)
        if useWorker, !screenRecordingGranted {
            let requestGeneration = guidanceGeneration
            let sent = await requestFromCaptureWorker()
            guard requestGeneration == guidanceGeneration, !Task.isCancelled else { return }
            if !sent && !screenRecordingGranted { promptForScreenRecording() }
        }
    }

    private func granted(_ permission: GuidedPermission) -> Bool {
        permission == .accessibility ? accessibilityGranted : screenRecordingGranted
    }

    private func begin(_ permission: GuidedPermission, inSettings: Bool, deferPrompt: Bool = false) {
        refresh()
        if #available(macOS 27, *), permission == .screenRecording { return }
        guard repairing == nil, !granted(permission) else { return }
        stopGuidance()
        failedRepair = nil
        registerApplication(Bundle.main.bundleURL)
        guide.rememberSource()
        if permission == .accessibility {
            accessibilityStatus = .waiting
        } else {
            preferences?.notePreviewRequest()
            hasRequestedScreenRecording = true
        }
        // The system request lists the actual running app. Opening Settings
        // separately is a fallback for a previously answered or missed prompt.
        let opened = inSettings && guide.open(permission)
        if !opened && !deferPrompt {
            switch permission {
            case .accessibility: promptForAccessibility()
            case .screenRecording:
                askedForCaptureInHost = true
                promptForScreenRecording()
            }
        }
        poll = Task { [weak self, pollInterval] in
            // Keep the floating guide brief. Local authentication can take
            // longer, so continue passively while the permission view is open.
            // Closing the view or changing tabs cancels both phases.
            let guideTicks = 120
            for tick in 1...(guideTicks + 270) {
                let guiding = tick <= guideTicks
                do { try await Task.sleep(for: guiding ? pollInterval : pollInterval * 4) }
                catch { return }
                guard let self, !Task.isCancelled else { return }
                if permission == .accessibility {
                    self.verifyAccessibility()
                } else if tick.isMultiple(of: guiding ? 6 : 3) {
                    await self.refreshAfterActivation()
                    guard !Task.isCancelled else { return }
                } else {
                    self.refresh()
                }
                let granted = self.granted(permission)
                // Settings can be opened by macOS's own alert or by our retry.
                if granted || (guiding && !self.guide.followSettings(for: permission)) {
                    // System Settings may still be asking whether to quit. Never
                    // cover that choice just because a preview is already usable.
                    self.stopGuidance(returnToApp: granted && permission == .accessibility)
                    return
                }
                if permission == .screenRecording, tick >= guideTicks, (tick - guideTicks).isMultiple(of: 30) {
                    // Keep the one-time return current through slow authentication.
                    self.preferences?.notePreviewRequest()
                }
                if tick == guideTicks {
                    self.guide.dismiss(returnToApp: false)
                    if self.accessibilityStatus == .waiting { self.accessibilityStatus = .unavailable }
                }
            }
            self?.stopGuidance()
        }
    }

    func stopGuidance(returnToApp: Bool = false) {
        guidanceGeneration += 1
        probeGeneration += 1
        poll?.cancel()
        poll = nil
        guide.dismiss(returnToApp: returnToApp)
        if accessibilityStatus == .waiting { accessibilityStatus = .unavailable }
    }
}
