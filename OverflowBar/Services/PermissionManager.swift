import AppKit
import ApplicationServices
import CoreGraphics
import CoreServices
import OSLog
import ScreenCaptureKit

@MainActor
final class PermissionManager: ObservableObject {
    enum AccessibilityStatus {
        case idle, waiting, unavailable, enabled
    }

    @Published private(set) var accessibilityStatus: AccessibilityStatus = .idle
    @Published private(set) var screenRecordingGranted = false
    @Published private(set) var hasRequestedScreenRecording = false
    var accessibilityGranted: Bool { accessibilityStatus == .enabled }

    private let checkAccessibility: () -> Bool
    private let checkScreenRecording: () -> Bool
    private let registerApplication: (URL) -> Void
    private let promptForAccessibility: () -> Void
    private let guide: PermissionGuiding
    private let pollInterval: Duration
    private var poll: Task<Void, Never>?

    init(
        checkAccessibility: @escaping () -> Bool = { AXIsProcessTrusted() },
        checkScreenRecording: @escaping () -> Bool = {
            if #available(macOS 27, *) { return false }
            return CGPreflightScreenCaptureAccess()
        },
        registerApplication: @escaping (URL) -> Void = { url in
            let status = LSRegisterURL(url as CFURL, true)
            if status != noErr {
                Logger(subsystem: "com.overflowbar.app", category: "permissions")
                    .error("Launch Services registration for Accessibility failed: \(status, privacy: .public)")
            }
        },
        promptForAccessibility: @escaping () -> Void = {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
            _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
        },
        guide: PermissionGuiding? = nil,
        pollInterval: Duration = .milliseconds(500)
    ) {
        self.checkAccessibility = checkAccessibility
        self.checkScreenRecording = checkScreenRecording
        self.registerApplication = registerApplication
        self.promptForAccessibility = promptForAccessibility
        self.guide = guide ?? PermissionGuide()
        self.pollInterval = pollInterval
        refresh()
    }

    deinit { poll?.cancel() }

    func refresh() {
        verifyAccessibility()
        let granted = checkScreenRecording()
        if screenRecordingGranted != granted { screenRecordingGranted = granted }
    }

    @discardableResult
    func verifyAccessibility() -> Bool {
        if checkAccessibility() {
            if accessibilityStatus != .enabled { accessibilityStatus = .enabled }
        } else if accessibilityStatus == .enabled {
            accessibilityStatus = .idle
        }
        return accessibilityGranted
    }

    func request(_ permission: GuidedPermission) {
        refresh()
        switch permission {
        case .accessibility:
            guard !accessibilityGranted else { return }
            registerApplication(Bundle.main.bundleURL)
        case .screenRecording:
            if #available(macOS 27, *) { return }
            guard !screenRecordingGranted else { return }
            hasRequestedScreenRecording = true
        }

        stopGuidance()
        if permission == .accessibility { accessibilityStatus = .waiting }
        let opened = guide.open(permission)
        if !opened {
            // Keep the native prompt available if the Settings URL fails.
            switch permission {
            case .accessibility: promptForAccessibility()
            case .screenRecording:
                SCShareableContent.getWithCompletionHandler { [weak self] _, _ in
                    Task { @MainActor in self?.refresh() }
                }
            }
        }
        poll = Task { [weak self, pollInterval] in
            for _ in 0..<120 {
                do { try await Task.sleep(for: pollInterval) }
                catch { return }
                guard let self, !Task.isCancelled else { return }
                if permission == .accessibility { self.verifyAccessibility() }
                else { self.refresh() }
                let granted = permission == .accessibility ? self.accessibilityGranted : self.screenRecordingGranted
                if granted || (opened && !self.guide.followSettings()) {
                    self.stopGuidance(returnToApp: granted)
                    return
                }
            }
            self?.stopGuidance()
        }
    }

    func stopGuidance(returnToApp: Bool = false) {
        poll?.cancel()
        poll = nil
        guide.dismiss(returnToApp: returnToApp)
        if accessibilityStatus == .waiting { accessibilityStatus = .unavailable }
    }

    func revealCurrentApplication() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }
}
