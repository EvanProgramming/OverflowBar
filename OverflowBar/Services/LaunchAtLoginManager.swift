import Combine
import ServiceManagement

@MainActor
final class LaunchAtLoginManager: ObservableObject {
    @Published private(set) var isEnabled = false
    @Published private(set) var errorMessage: String?

    private let status: () -> SMAppService.Status
    private let change: (Bool) throws -> Void
    private var failedRequest: Bool?
    @Published private(set) var needsApproval = false

    init(status: @escaping () -> SMAppService.Status = { SMAppService.mainApp.status },
         change: @escaping (Bool) throws -> Void = { enabled in
             if enabled { try SMAppService.mainApp.register() }
             else { try SMAppService.mainApp.unregister() }
         }) {
        self.status = status
        self.change = change
        refresh()
    }

    func refresh() {
        let current = status()
        isEnabled = current == .enabled
        needsApproval = current == .requiresApproval
        if needsApproval || failedRequest == isEnabled {
            failedRequest = nil
            errorMessage = nil
        }
    }

    func setEnabled(_ enabled: Bool) {
        if enabled && needsApproval {
            openSettings()
            return
        }
        do {
            try change(enabled)
            failedRequest = nil
            errorMessage = nil
        } catch {
            failedRequest = enabled
            errorMessage = "Couldn’t change this setting. Try again or check Login Items."
        }
        refresh()
    }

    func openSettings() { SMAppService.openSystemSettingsLoginItems() }
}
