import XCTest
@testable import OverflowBar

final class OnboardingFlowTests: XCTestCase {
    func testSelectingItemsOnlyShowsPermissionWhenApplying() {
        var flow = OnboardingFlowState(selectedIDs: [])
        XCTAssertEqual(flow.step, .welcome)

        flow.chooseItems()
        flow.setSelected("music", selected: true)
        XCTAssertEqual(flow.step, .chooseIcons)
        XCTAssertNil(flow.apply(accessibilityGranted: false))
        XCTAssertEqual(flow.step, .accessibility)

        flow.goBack()
        XCTAssertEqual(flow.step, .chooseIcons)
        XCTAssertEqual(flow.selectedIDs, ["music"])
        flow.goBack()
        XCTAssertEqual(flow.step, .welcome)
    }

    func testReturningFromSystemSettingsRequiresAnExplicitApply() {
        var flow = OnboardingFlowState(selectedIDs: ["music"])
        flow.chooseItems()
        XCTAssertNil(flow.apply(accessibilityGranted: false))
        XCTAssertEqual(flow.step, .accessibility)
        XCTAssertEqual(flow.apply(accessibilityGranted: true), .finish(selectedIDs: ["music"], hideSelectedIcons: true))
    }

    func testDraftRetainsExistingOrderAndAddsNewSelection() {
        var flow = OnboardingFlowState(selectedIDs: ["first", "second"])
        flow.setSelected("third", selected: true)
        flow.setSelected("second", selected: false)

        XCTAssertEqual(flow.selectedIDs, ["first", "third"])
        XCTAssertEqual(flow.apply(accessibilityGranted: true), .finish(selectedIDs: ["first", "third"], hideSelectedIcons: true))
    }

    func testExistingSelectionCannotBeFinishedWithoutAccessibility() {
        var flow = OnboardingFlowState(selectedIDs: ["previously-hidden"])

        XCTAssertNil(flow.apply(accessibilityGranted: false))
        XCTAssertEqual(flow.selectedIDs, ["previously-hidden"])
    }

    func testNoSelectionCanFinishWithoutHidingIcons() {
        var flow = OnboardingFlowState(selectedIDs: [])

        XCTAssertEqual(flow.apply(accessibilityGranted: false), .finish(selectedIDs: [], hideSelectedIcons: false))
    }

    @MainActor
    func testFinishSavesSelectionWithoutEnablingHiding() {
        let suite = "OverflowBarTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = PreferencesStore(defaults: defaults)
        let store = MenuBarItemStore(preferences: preferences, supportsHiding: true)

        OnboardingCompletion.finish(selectedIDs: ["menu-item-1", "menu-item-2"], hideSelectedIcons: false).apply(to: store)

        XCTAssertEqual(preferences.selectedNativeItems, ["menu-item-1", "menu-item-2"])
        XCTAssertFalse(preferences.layoutManagementEnabled)
        XCTAssertFalse(store.layoutManagementEnabled)
    }

    @MainActor
    func testSetUpLaterLeavesSavedSelectionAndVisibilityUnchanged() {
        let suite = "OverflowBarTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = PreferencesStore(defaults: defaults)
        preferences.selectedNativeItems = ["previously-hidden"]
        preferences.layoutManagementEnabled = true
        let store = MenuBarItemStore(preferences: preferences, supportsHiding: true)

        OnboardingCompletion.setUpLater.apply(to: store)

        XCTAssertEqual(preferences.selectedNativeItems, ["previously-hidden"])
        XCTAssertTrue(preferences.layoutManagementEnabled)
        XCTAssertTrue(store.layoutManagementEnabled)
    }
}
