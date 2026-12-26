import Foundation

final class PreferencesStore {
    struct LayoutEdit: Codable {
        let id: String
        let selected: Bool
    }
    static let moveNewIconsKey = "moveNewIconsToSecondRow"

    var prefersLivePreviews: Bool {
        get { defaults.object(forKey: "showLiveIconPreviews") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "showLiveIconPreviews") }
    }

    var movesNewIcons: Bool {
        // Preserve automatic placement for existing layouts. A new user
        // starts with only the icons they choose in the editor.
        defaults.object(forKey: Self.moveNewIconsKey) as? Bool ?? true
    }

    func setInitialPlacementPreference() {
        if defaults.object(forKey: Self.moveNewIconsKey) == nil, selectedNativeItems.isEmpty {
            defaults.set(false, forKey: Self.moveNewIconsKey)
        }
    }

    private func draftKey(forApps: Bool) -> String {
        forApps ? "menuBarAppDraft" : "menuBarIconDraft"
    }

    func draft(forApps: Bool) -> [LayoutEdit] {
        guard let data = defaults.data(forKey: draftKey(forApps: forApps)) else { return [] }
        return (try? PropertyListDecoder().decode([LayoutEdit].self, from: data)) ?? []
    }

    func saveDraft(_ edits: [LayoutEdit], forApps: Bool) {
        let key = draftKey(forApps: forApps)
        if edits.isEmpty { defaults.removeObject(forKey: key) }
        else { defaults.set(try? PropertyListEncoder().encode(edits), forKey: key) }
    }

    private let layoutManagementKey = "layoutManagementEnabled"
    private let migrationKey = "didMigrateLegacyPreferencesV1"
    private let v15MigrationKey = "didMigrateManualGroupingV15"
    private let explanationKey = "showManualGroupingExplanationV15"
    private let legacyBundleIdentifiers = ["com.overflowbar.app", "com.overflowbar.mac26", "com.overflowbar.mac26.compat", "com.overflowbar.mac26.v2", "com.overflowbar.mac26.v3", "com.overflowbar.mac26.v4", "com.overflowbar.mac26.v5"]
    private let defaults: UserDefaults

    // Setup belongs to the native menu bar engine, not to a particular release.
    private let onboardingCompletedKey = "hasCompletedNativeOnboarding"
    private let build: String?
    private static let runningBuild: String? = {
        // Two local community builds can share a version while having distinct
        // ad hoc designated requirements. Use the public requirement only as a
        // UI hint. A successful OS permission check always takes precedence.
        if let requirement = try? PeerSigning.requirement(for: Bundle.main.bundleURL),
           requirement.hasPrefix("cdhash ") { return requirement }
        return Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
    }()

    // This hint changes the suggested action only. Access is always checked with macOS.
    func approvedOnOlderBuild(_ permission: GuidedPermission) -> Bool {
        guard let build else { return false }
        let last = defaults.string(forKey: approvalKey(permission))
        if let last { return last != build }
        // Releases before we recorded build numbers required Accessibility to finish setup.
        return permission == .accessibility && hasCompletedOnboarding
    }

    func noteApproval(_ permission: GuidedPermission) {
        if let build { defaults.set(build, forKey: approvalKey(permission)) }
    }

    private func approvalKey(_ permission: GuidedPermission) -> String {
        permission == .accessibility ? "lastAccessibilityBuild" : "lastPreviewBuild"
    }

    // System Settings can relaunch the app immediately after a Screen Recording
    // decision. Return to Permissions once, without changing normal startup.
    private let previewRequestKey = "pendingPreviewRequest"

    func notePreviewRequest(at date: Date = Date()) {
        defaults.set(date, forKey: previewRequestKey)
    }

    func cancelPreviewReturn() {
        defaults.removeObject(forKey: previewRequestKey)
    }

    func consumePreviewReturn(at date: Date = Date()) -> Bool {
        guard let requested = defaults.object(forKey: previewRequestKey) as? Date else { return false }
        cancelPreviewReturn()
        return (0..<180).contains(date.timeIntervalSince(requested))
    }

    init(defaults: UserDefaults = .standard, buildIdentity: String? = nil) {
        self.build = buildIdentity ?? Self.runningBuild
        self.defaults = defaults
        if defaults === UserDefaults.standard {
            migrateLegacyOnboarding()
            migrateToNativeEngine()
        }
        if defaults.object(forKey: onboardingCompletedKey) == nil {
            let prefix = "hasCompletedOnboarding."
            let completed = defaults.dictionaryRepresentation().contains { key, value in
                guard key.hasPrefix(prefix), value as? Bool == true else { return false }
                let version = String(key.dropFirst(prefix.count))
                return version.wholeMatch(of: #/[0-9]+\.[0-9]+\.[0-9]+/#) != nil &&
                    version.compare("1.5.0", options: .numeric) != .orderedAscending
            }
            if completed { hasCompletedOnboarding = true }
        }
    }

    var layoutManagementEnabled: Bool {
        get { defaults.bool(forKey: layoutManagementKey) }
        set { defaults.set(newValue, forKey: layoutManagementKey) }
    }

    var needsManualGroupingExplanation: Bool {
        get { defaults.bool(forKey: explanationKey) }
        set { defaults.set(newValue, forKey: explanationKey) }
    }

    var hasCompletedOnboarding: Bool {
        get { defaults.bool(forKey: onboardingCompletedKey) }
        set { defaults.set(newValue, forKey: onboardingCompletedKey) }
    }

    lazy var usage = UsageStore(defaults: defaults)

    private func migrateLegacyOnboarding() {
        guard defaults.object(forKey: migrationKey) == nil,
              let bundleIdentifier = Bundle.main.bundleIdentifier,
              !legacyBundleIdentifiers.contains(bundleIdentifier) else { return }
        for identifier in legacyBundleIdentifiers {
            guard let legacy = UserDefaults(suiteName: identifier),
                  legacy.dictionaryRepresentation().contains(where: { key, value in
                      key.hasPrefix("hasCompletedOnboarding.") && (value as? Bool) == true
                  }) else { continue }
            hasCompletedOnboarding = true
            break
        }
        defaults.set(true, forKey: migrationKey)
    }

    func migrateToManualGrouping() {
        guard !defaults.bool(forKey: v15MigrationKey) else { return }
        let obsoleteKeys = ["selectedMenuBarItems", "knownMenuBarItemsV1", "knownMenuBarWindowIDsV1", "deselectedMenuBarItemsV1", "didApplyDefaultLayoutV4"]
        let hadPriorSetup = defaults.dictionaryRepresentation().contains { key, value in
            key.hasPrefix("hasCompletedOnboarding.") && (value as? Bool) == true
        }
        obsoleteKeys.forEach(defaults.removeObject(forKey:))
        defaults.set(false, forKey: layoutManagementKey)
        defaults.set(true, forKey: v15MigrationKey)
        if hadPriorSetup {
            hasCompletedOnboarding = true
            needsManualGroupingExplanation = true
        }
    }

    var mac27HiddenApplications: [String] {
        get { defaults.stringArray(forKey: "mac27HiddenApplications") ?? [] }
        set { defaults.set(newValue, forKey: "mac27HiddenApplications") }
    }

    var selectedNativeItems: [String] {
        get { defaults.stringArray(forKey: "selectedNativeItemsV15") ?? [] }
        set { defaults.set(newValue, forKey: "selectedNativeItemsV15") }
    }
    var verifiedNativeOrder: [String] {
        get { defaults.stringArray(forKey: "verifiedNativeOrderV15") ?? [] }
        set { defaults.set(newValue, forKey: "verifiedNativeOrderV15") }
    }
    var knownNativeItems: [String]? {
        get { defaults.object(forKey: "knownNativeItemsV15") as? [String] }
        set { defaults.set(newValue, forKey: "knownNativeItemsV15") }
    }
    var nativeSelectionMigrationPending: Bool {
        // A saved empty row is intentional. Only infer a group for older installs.
        defaults.object(forKey: "selectedNativeItemsV15") == nil &&
            !defaults.bool(forKey: "didResolveNativeSelectionV15") &&
            (defaults.object(forKey: "selectedMenuBarItems") != nil || defaults.bool(forKey: v15MigrationKey))
    }
    func importNativeSelection(resolvedIDs: Set<String>, observedGroup: [String]) {
        guard nativeSelectionMigrationPending, selectedNativeItems.isEmpty else { return }
        let legacy = defaults.stringArray(forKey: "selectedMenuBarItems")
        selectedNativeItems = (legacy ?? observedGroup).filter { resolvedIDs.contains($0) }
        defaults.set(true, forKey: "didResolveNativeSelectionV15")
    }
    func migrateToNativeEngine() {
        guard !defaults.bool(forKey: "didMigrateNativeEngineV15") else { return }
        defaults.set(false, forKey: layoutManagementKey)
        defaults.set(true, forKey: "didMigrateNativeEngineV15")
        defaults.set(false, forKey: explanationKey)
        defaults.set(false, forKey: onboardingCompletedKey)
    }

    func resetLayoutState() {
        ["selectedMenuBarItems", "knownMenuBarItemsV1", "knownMenuBarWindowIDsV1", "deselectedMenuBarItemsV1"].forEach(defaults.removeObject(forKey:))
        defaults.set(false, forKey: layoutManagementKey)
    }
}
