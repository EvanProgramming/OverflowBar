import Foundation

final class PreferencesStore {
    private let layoutManagementKey = "layoutManagementEnabled"
    private let migrationKey = "didMigrateLegacyPreferencesV1"
    private let v15MigrationKey = "didMigrateManualGroupingV15"
    private let explanationKey = "showManualGroupingExplanationV15"
    private let legacyBundleIdentifiers = ["com.overflowbar.app", "com.overflowbar.mac26", "com.overflowbar.mac26.compat", "com.overflowbar.mac26.v2", "com.overflowbar.mac26.v3", "com.overflowbar.mac26.v4", "com.overflowbar.mac26.v5"]
    private let defaults: UserDefaults

    private var onboardingCompletedKey: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        return "hasCompletedOnboarding.\(version)"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if defaults === UserDefaults.standard {
            migrateLegacyOnboarding()
            migrateToNativeEngine()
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

    private let openCountKey = "successfulSecondRowOpens"
    private let activeDaysKey = "secondRowActiveDays"
    private let lastDayKey = "lastSecondRowDay"
    private let offeredKey = "didOfferGitHubStar"
    private let opensNeeded = 10
    private let daysNeeded = 3

    func recordSuccessfulSecondRowOpen(on date: Date = .now) {
        guard !defaults.bool(forKey: offeredKey) else { return }
        let opens = defaults.integer(forKey: openCountKey)
        if opens < opensNeeded { defaults.set(opens + 1, forKey: openCountKey) }

        let days = defaults.integer(forKey: activeDaysKey)
        guard days < daysNeeded else { return }
        let day = Calendar.current.startOfDay(for: date)
        if let previous = defaults.object(forKey: lastDayKey) as? Date, day <= previous { return }
        defaults.set(days + 1, forKey: activeDaysKey)
        if days + 1 == daysNeeded {
            defaults.removeObject(forKey: lastDayKey)
        } else {
            defaults.set(day, forKey: lastDayKey)
        }
    }

    func takeGitHubInvitation() -> Bool {
        guard !defaults.bool(forKey: offeredKey),
              defaults.integer(forKey: openCountKey) >= opensNeeded,
              defaults.integer(forKey: activeDaysKey) >= daysNeeded else { return false }
        defaults.set(true, forKey: offeredKey)
        [openCountKey, activeDaysKey, lastDayKey].forEach(defaults.removeObject(forKey:))
        return true
    }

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
