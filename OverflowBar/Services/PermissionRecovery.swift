import Foundation

/// An old ad-hoc build can be listed as enabled while this build is denied.
/// Only the user-confirmed Repair action forgets that single decision. macOS
/// remains responsible for asking for and granting access to the running copy.
enum PermissionRecovery {
    static func arguments(for permission: GuidedPermission, bundleID: String?) -> [String]? {
        // Omitting the bundle argument would reset a service for every application.
        guard let bundleID, bundleID == "com.overflowbar.mac26.v6" else { return nil }
        let service = permission == .accessibility ? "Accessibility" : "ScreenCapture"
        return ["reset", service, bundleID]
    }

    static func reset(_ permission: GuidedPermission) async -> Bool {
        guard let arguments = arguments(for: permission, bundleID: Bundle.main.bundleIdentifier),
              !Task.isCancelled else { return false }
        let command = Process()
        command.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        command.arguments = arguments
        command.standardOutput = FileHandle.nullDevice
        command.standardError = FileHandle.nullDevice
        do { try command.run() } catch { return false }
        let timeout = DispatchWorkItem { if command.isRunning { command.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 8, execute: timeout)
        defer { timeout.cancel() }
        command.waitUntilExit()
        return command.terminationReason == .exit && command.terminationStatus == 0
    }
}
