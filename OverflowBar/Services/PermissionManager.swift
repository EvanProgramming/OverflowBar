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
    private let accessibilityPollInterval: Duration
    private var accessibilityPoll: Task<Void, Never>?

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
        accessibilityPollInterval: Duration = .seconds(1)
    ) {
        self.checkAccessibility = checkAccessibility
        self.checkScreenRecording = checkScreenRecording
        self.registerApplication = registerApplication
        self.promptForAccessibility = promptForAccessibility
        self.accessibilityPollInterval = accessibilityPollInterval
        refresh()
    }

    deinit { accessibilityPoll?.cancel() }

    func refresh() {
        verifyAccessibility()
        let granted = checkScreenRecording()
        if screenRecordingGranted != granted { screenRecordingGranted = granted }
    }

    func requestAccessibility() {
        guard prepareAccessibilityRequest() else { return }
        promptForAccessibility()
    }

    @discardableResult
    func verifyAccessibility() -> Bool {
        if checkAccessibility() {
            if accessibilityStatus != .enabled { accessibilityStatus = .enabled }
            accessibilityPoll?.cancel()
            accessibilityPoll = nil
        } else if accessibilityStatus == .enabled {
            accessibilityStatus = .idle
        }
        return accessibilityGranted
    }

    private func prepareAccessibilityRequest() -> Bool {
        guard !verifyAccessibility() else { return false }

        // The system prompt looks up the bundle identifier in Launch Services.
        registerApplication(Bundle.main.bundleURL)
        accessibilityPoll?.cancel()
        accessibilityStatus = .waiting
        accessibilityPoll = Task { [weak self, accessibilityPollInterval] in
            for _ in 0..<60 {
                do { try await Task.sleep(for: accessibilityPollInterval) }
                catch { return }
                guard !Task.isCancelled, let self else { return }
                if self.verifyAccessibility() { return }
            }
            self?.accessibilityStatus = .unavailable
            self?.accessibilityPoll = nil
        }
        return true
    }

    func requestScreenRecording() {
        refresh()
        guard !screenRecordingGranted else { return }
        hasRequestedScreenRecording = true
        SCShareableContent.getWithCompletionHandler { _, _ in
            Task { @MainActor in self.refresh() }
        }
    }

    func openAccessibilitySettings() {
        _ = prepareAccessibilityRequest()
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    func revealCurrentApplication() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    func openScreenRecordingSettings() { open("x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") }

    private func open(_ url: String) { guard let url = URL(string: url) else { return }; NSWorkspace.shared.open(url) }
}
