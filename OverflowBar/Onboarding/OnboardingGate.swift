import Combine

/// Setup can be replayed without replacing a saved layout or an in-progress edit.
@MainActor
final class OnboardingGate: ObservableObject {
    enum Mode { case introduction, restoreAccess, review }
    enum Action { case request, repair, settings, choose, resume, done }
    var primaryAction: Action {
        guard permissions.accessibilityGranted else {
            if mode == .restoreAccess, permissions.suggestsRepair(.accessibility) { return .repair }
            return permissions.accessibilityStatus == .idle && !GuidedPermission.accessibility.usesPicker
                ? .request : .settings
        }
        switch mode {
        case .review: return .done
        case .restoreAccess: return .resume
        default: return .choose
        }
    }

    private let preferences: PreferencesStore
    let permissions: PermissionManager
    @Published private(set) var mode: Mode?

    init(preferences: PreferencesStore, permissions: PermissionManager) {
        self.preferences = preferences
        self.permissions = permissions
    }

    /// Require confirmation before moving icons after access returns.
    func canUseMenuBar() -> Bool {
        guard mode == nil || mode == .review else { return false }
        if !preferences.hasCompletedOnboarding {
            mode = .introduction
        } else if !permissions.verifyAccessibility() {
            mode = .restoreAccess
        }
        return mode == nil || mode == .review
    }

    func review() {
        if canUseMenuBar() { mode = .review }
    }

    func finish() -> Bool {
        guard mode != nil, permissions.verifyAccessibility() else { return false }
        if mode == .introduction { preferences.setInitialPlacementPreference() }
        preferences.hasCompletedOnboarding = true
        mode = nil
        return true
    }

    func cancelReview() -> Bool {
        guard mode == .review, canUseMenuBar() else { return false }
        mode = nil
        return true
    }
}
