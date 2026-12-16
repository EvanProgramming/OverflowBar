import XCTest
@testable import OverflowBar

final class MenuBarIconSelectionTests: XCTestCase {
    func testTooltipOnlyAddsDistinctStatusText() {
        XCTAssertEqual(item(id: "app", title: "Example App", protected: false).tooltip, "Example App")
        XCTAssertEqual(item(id: "sync", title: "Sync", protected: false).tooltip, "Example App — Sync")
    }

    func testSelectionInventoryExcludesProtectedItemsAndPreservesMenuBarOrder() {
        let input = [
            item(id: "clock", title: "Clock", protected: true),
            item(id: "sync", title: "Sync", protected: false),
            item(id: "activity", title: "Activity", protected: false)
        ]
        let choices = LayoutChoice.choices(from: input, usesAppHiding: false)

        XCTAssertEqual(choices.map(\.id), ["sync", "activity"])
        XCTAssertEqual(choices.map(\.iconCount), [1, 1])
    }

    func testApplicationHasOneDestinationWhenItProvidesMultipleIcons() {
        let input = [
            item(id: "sync", title: "Sync", protected: false),
            item(id: "clock", title: "Clock", protected: true),
            item(id: "activity", title: "Activity", protected: false)
        ]
        let choices = LayoutChoice.choices(from: input, usesAppHiding: true)

        XCTAssertEqual(choices.map(\.id), ["com.example.app"])
        XCTAssertEqual(choices.first?.iconCount, 2)
        XCTAssertEqual(choices.first?.item.id, "sync")
    }

    private func item(id: String, title: String, protected: Bool) -> MenuBarItem {
        let result = MenuBarItem(
            id: id,
            title: title,
            ownerName: protected ? "Control Center" : "Example App",
            bundleIdentifier: protected ? "com.apple.controlcenter" : "com.example.app",
            frame: .zero,
            axElement: nil,
            supportsPressAction: false,
            isProtectedSystemItem: protected
        )
        result.nativeRecord = EngineItemRecord(
            persistentID: id, title: title, bundleIdentifier: result.bundleIdentifier,
            sourcePID: nil, ownerPID: 1, windowID: 1, frame: .zero, displayID: nil,
            accessibilityIdentifier: nil, supportsPress: false, isElectron: false, isOwnControl: false
        )
        return result
    }
}
