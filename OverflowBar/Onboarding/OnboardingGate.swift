import Combine

/// Setup can be replayed without replacing a saved layout or an in-progress edit.
@MainActor
final class OnboardingGate: ObservableObject {
    enum Mode { case introduction, restoreAccess, review }

    private let preferences: PreferencesStore
    let permissions: PermissionManager
    @Published private(set) var mode: Mode?

    init(preferences: PreferencesStore, permissions: PermissionManager) {
        self.preferences = preferences
        self.permissions = permissions
    }

    /// Require an explicit Continue after access returns, even if an older build
    /// marked setup complete without ever requesting access.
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
