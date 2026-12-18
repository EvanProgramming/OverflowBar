import XCTest
@testable import OverflowBar

final class Mac27InventoryTests: XCTestCase {
    func testSameUnnamedIconFromThreeSourcesMergesIntoOne() {
        let direct = item()
        var primary = item()
        primary.frame = CGRect(x: 900, y: 0, width: 24, height: 26)
        var secondary = primary
        secondary.frame.origin.x = 2_700
        XCTAssertEqual(Mac27ItemIdentity.match(direct, among: [primary], allowUnlabelledMatch: true), 0)
        XCTAssertEqual(Mac27ItemIdentity.match(primary, among: [secondary], allowUnlabelledMatch: true), 0)
    }

    func testMatchingKeepsDifferentIconsFromTheSameApp() {
        var first = item()
        first.accessibilityIdentifier = "sync"
        var second = item()
        second.accessibilityIdentifier = "activity"
        XCTAssertNil(Mac27ItemIdentity.match(first, among: [second], allowUnlabelledMatch: true))
    }

    func testMenuBarControlsSectionRequiresItsOwnHeadingAndRecognizesOnOff() {
        XCTAssertTrue(MenuBarControlsSheet.isLauncher(role: "AXButton", labels: ["Menu Bar Controls…"], titles: ["Menu Bar Controls"]))
        XCTAssertTrue(MenuBarControlsSheet.isHeading(role: "AXHeading", labels: ["Menu Bar Controls"], titles: ["Menu Bar Controls"]))
        XCTAssertFalse(MenuBarControlsSheet.isHeading(role: "AXStaticText", labels: ["Menu Bar Controls"], titles: ["Menu Bar Controls"]))
        XCTAssertEqual(MenuBarControlsSheet.switchValue("on"), true)
        XCTAssertEqual(MenuBarControlsSheet.switchValue(NSNumber(value: 0)), false)
        XCTAssertNil(MenuBarControlsSheet.switchValue("mixed"))
    }

    func testClosingSettingsPrefersTheWindowUsedForTheSwitch() {
        XCTAssertEqual(MenuBarControlsSheet.windowToClose(used: "Menu Bar", main: "General",
                                                           windows: ["General", "Menu Bar"]), "Menu Bar")
    }

    func testClosingSettingsUsesMainOrOnlyWindowWhenTheSwitchCouldNotBeRead() {
        XCTAssertEqual(MenuBarControlsSheet.windowToClose(used: nil, main: "Menu Bar",
                                                           windows: ["General", "Menu Bar"]), "Menu Bar")
        XCTAssertEqual(MenuBarControlsSheet.windowToClose(used: nil, main: nil, windows: ["Menu Bar"]), "Menu Bar")
        XCTAssertNil(MenuBarControlsSheet.windowToClose(used: nil, main: nil, windows: ["General", "Other"]))
    }

    func testEmbeddedHelperDoesNotInvalidateWeChatSwitchName() {
        let app = URL(fileURLWithPath: "/Applications/WeChat.app")
        let helper = app.appendingPathComponent("Contents/MacOS/WeChatAppEx.app")
        XCTAssertEqual(MenuBarControlsSheet.unambiguousNames(["WeChat"], appURL: app,
                                                              otherApps: [("WeChat", helper)]), ["wechat"])
    }

    func testAnotherApplicationWithTheSameNameMakesTheSwitchAmbiguous() {
        let app = URL(fileURLWithPath: "/Applications/OneDrive.app")
        let other = URL(fileURLWithPath: "/Applications/OneDrive.app.backup/OneDrive.app")
        XCTAssertTrue(MenuBarControlsSheet.unambiguousNames(["OneDrive"], appURL: app,
                                                           otherApps: [(" ONEDRIVE ", other)]).isEmpty)
    }

    func testEmbeddedLoginItemCanUseItsContainingAppsSettingsSwitch() {
        let appURL = URL(fileURLWithPath: "/Applications/Example Sync.app")
        let helperURL = appURL.appendingPathComponent("Contents/Library/LoginItems/Sync Agent.app")
        XCTAssertEqual(MenuBarSwitchTarget.containingApplicationURLs(for: helperURL).map(\.path), [appURL.path])
        let helper = MenuBarSwitchTarget(bundleIdentifier: "example.agent", name: "Sync Agent")
        let app = MenuBarSwitchTarget(bundleIdentifier: "example.sync", name: "Example Sync")
        let match = MenuBarControlsSheet.matchSwitch(identifiers: [nil], owners: [(helper, ["sync agent"]), (app, ["example sync"])]) {
            [["Example Sync"]]
        }
        XCTAssertEqual(match?.target, app)
        XCTAssertEqual(match?.index, 0)
    }

    func testEmbeddedAppKeepsItsOwnExplicitSwitchAndRejectsDuplicateRows() {
        let helper = MenuBarSwitchTarget(bundleIdentifier: "example.widget", name: "Example")
        let app = MenuBarSwitchTarget(bundleIdentifier: "example.host", name: "Example")
        let owners: [(MenuBarSwitchTarget, Set<String>)] = [(helper, ["example"]), (app, ["example"])]
        let match = MenuBarControlsSheet.matchSwitch(identifiers: [app.bundleIdentifier, helper.bundleIdentifier], owners: owners) {
            XCTFail("Distinct bundle identifiers already resolved the control")
            return []
        }
        XCTAssertEqual(match?.target, helper)
        XCTAssertEqual(match?.index, 1)
        XCTAssertNil(MenuBarControlsSheet.matchSwitch(identifiers: [nil, nil], owners: owners) {
            [["Example"], ["Example"]]
        })
    }

    func testHelpersSharingTheHostNameResolveToOneSwitchWithoutBundleIdentifiers() {
        let host = MenuBarSwitchTarget(bundleIdentifier: "example.host", name: "Example")
        let helpers = [
            MenuBarSwitchTarget(bundleIdentifier: "example.notifications", name: "Example"),
            MenuBarSwitchTarget(bundleIdentifier: "example.tray", name: "Example")
        ]
        let targets = helpers.compactMap { helper in
            MenuBarControlsSheet.matchSwitch(identifiers: [nil], owners: [(helper, ["example"]), (host, ["example"])]) {
                [["Example"]]
            }?.target
        }
        XCTAssertEqual(targets, [host, host])
        XCTAssertEqual(Set(targets), [host])
    }

    func testAnAppInAnOrdinaryFolderHasNoContainingApp() {
        let standalone = URL(fileURLWithPath: "/Applications/Example.app/Exports/Example Helper.app")
        XCTAssertTrue(MenuBarSwitchTarget.containingApplicationURLs(for: standalone).isEmpty)
    }

    func testAnUnlabelledAppIconCanBeSelectedForHidingWithoutAXPress() {
        let record = item()
        let identities = Mac27ItemIdentity.assign(to: [record])
        XCTAssertNotNil(identities[0].persistentID)
        XCTAssertEqual(MenuBarSwitchTarget(item: record, appName: "Example")?.bundleIdentifier, "com.example.bar")
    }

    func testAmbiguousIconsKeepDistinctSessionIDsWithoutClaimingPersistentIdentity() {
        let record = item()
        let identities = Mac27ItemIdentity.assign(to: [record, record])
        XCTAssertTrue(identities.allSatisfy { $0.persistentID == nil })
        XCTAssertEqual(Set(identities.map(\.id)).count, 2)
    }

    func testActivationFindsSessionIconByUniqueAccessibilityIdentifierAfterItMoves() {
        var saved = item()
        saved.accessibilityIdentifier = "Item-13"
        saved.sessionItemID = "mac27-session|1|0"
        var other = item()
        other.accessibilityIdentifier = "Item-9"
        other.sessionItemID = saved.sessionItemID
        var updated = saved
        updated.frame = CGRect(x: 640, y: 0, width: 24, height: 24)
        updated.sessionItemID = "mac27-session|1|1"
        XCTAssertEqual(Mac27ItemIdentity.activationIndex(for: saved, among: [other, updated]), 1)
    }

    func testActivationRejectsReusedSessionOrdinalAndAmbiguousIdentifiers() {
        var saved = item()
        saved.sessionItemID = "mac27-session|1|0"
        var other = saved
        other.frame = CGRect(x: 640, y: 0, width: 24, height: 24)
        XCTAssertNil(Mac27ItemIdentity.activationIndex(for: saved, among: [other]))

        saved.accessibilityIdentifier = "Item-13"
        other.accessibilityIdentifier = saved.accessibilityIdentifier
        XCTAssertNil(Mac27ItemIdentity.activationIndex(for: saved, among: [other, other]))
    }

    func testSwitchSectionCrossesNestedHeadingButStopsAtNextSection() {
        var section = MenuBarSwitchSection()
        XCTAssertFalse(section.visit(role: "AXCheckBox", labels: ["Outside"], headings: ["Allow in the Menu Bar"]))
        XCTAssertFalse(section.visit(role: "AXStaticText", labels: ["Allow in the Menu Bar"], headings: ["Allow in the Menu Bar"]))
        XCTAssertTrue(section.visit(role: "AXSwitch", labels: ["Example"], headings: ["Allow in the Menu Bar"]))
        XCTAssertFalse(section.visit(role: "AXHeading", labels: ["Reset Option"], headings: ["Allow in the Menu Bar"]))
        XCTAssertFalse(section.visit(role: "AXCheckBox", labels: ["Unrelated"], headings: ["Allow in the Menu Bar"]))
    }

    @MainActor
    func testMac27SelectionIsSavedOnlyWhenApplied() async throws {
        let suite = "OverflowBarTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = PreferencesStore(defaults: defaults)
        let record = item()
        let engine = AppHidingTestEngine(items: [record])
        let store = MenuBarItemStore(preferences: preferences, engine: engine)
        let icon = MenuBarItem(id: record.id, title: record.title, ownerName: "Example",
                               bundleIdentifier: record.bundleIdentifier, frame: .zero, axElement: nil,
                               supportsPressAction: false)
        icon.nativeRecord = record

        store.setSelected(icon, selected: true)
        XCTAssertEqual(store.pendingSelectionIDs, ["com.example.bar"])
        XCTAssertTrue(store.hiddenApplications.isEmpty)
        XCTAssertTrue(preferences.mac27HiddenApplications.isEmpty)

        store.applyMenuBarChanges()
        for _ in 0..<100 where store.nativeOperationInProgress { await Task.yield() }
        XCTAssertEqual(engine.appliedSelections, [["com.example.bar"]])
        XCTAssertEqual(store.hiddenApplications, ["com.example.bar"])
        XCTAssertEqual(preferences.mac27HiddenApplications, ["com.example.bar"])

        store.setSelected(icon, selected: false)
        XCTAssertTrue(store.pendingSelectionIDs.isEmpty)
        XCTAssertEqual(store.hiddenApplications, ["com.example.bar"])

        store.applyMenuBarChanges()
        for _ in 0..<100 where store.nativeOperationInProgress { await Task.yield() }
        XCTAssertEqual(engine.appliedSelections, [["com.example.bar"], []])
        XCTAssertTrue(store.hiddenApplications.isEmpty)
    }

    private func item() -> EngineItemRecord {
        EngineItemRecord(persistentID: nil, title: "Example", bundleIdentifier: "com.example.bar",
                         sourcePID: 1, ownerPID: 2, windowID: 0, frame: .zero, displayID: nil,
                         accessibilityIdentifier: nil, supportsPress: false, isElectron: false, isOwnControl: false)
    }
}
