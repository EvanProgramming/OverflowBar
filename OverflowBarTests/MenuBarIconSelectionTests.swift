import XCTest
@testable import OverflowBar

final class MenuBarIconSelectionTests: XCTestCase {
    func testFastDropsUseTheReleasePositionAndIgnoreDropsOutsideThePreview() {
        let preview = CGRect(x: 20, y: 44, width: 640, height: 114)
        XCTAssertEqual(LayoutDestination(at: CGPoint(x: 125, y: 60), in: preview), .menuBar)
        XCTAssertEqual(LayoutDestination(at: CGPoint(x: 422, y: 82), in: preview), .secondRow)
        XCTAssertEqual(LayoutDestination(at: CGPoint(x: 463, y: 134), in: preview), .secondRow)
        XCTAssertNil(LayoutDestination(at: CGPoint(x: 463, y: 162), in: preview))
        XCTAssertNil(LayoutDestination(at: CGPoint(x: 12, y: 60), in: preview))
        XCTAssertNil(LayoutDestination(at: .zero, in: .zero))
    }

    func testLayoutSearchKeepsWholeAppsAndFindsIndividualStatusNames() {
        let input = [
            item(id: "one", title: "Mail", protected: false),
            item(id: "two", title: "Café Sync", protected: false),
            item(id: "clock", title: "Clock", protected: true)
        ]
        let matches = LayoutChoice.choices(from: input, usesAppHiding: false, search: "  cafe  ")
        XCTAssertEqual(matches.map(\.id), ["two"])
        let apps = LayoutChoice.choices(from: input, usesAppHiding: true, search: "sync")
        XCTAssertEqual(apps.map(\.iconCount), [2])
        XCTAssertEqual(apps.first?.item.id, "one")
        XCTAssertTrue(LayoutChoice.choices(from: input, usesAppHiding: false, search: "clock").isEmpty)
        XCTAssertEqual(LayoutChoice.choices(from: input, usesAppHiding: false, search: "example").count, 2)
    }

    func testTooltipOnlyAddsDistinctStatusText() {
        let storage = item(id: "app", title: "Example App — Personal", protected: false)
        XCTAssertEqual(storage.detailTitle, "Personal")
        XCTAssertEqual(storage.tooltip, "Example App — Personal")
        XCTAssertEqual(item(id: "app", title: "Example Applet", protected: false).detailTitle, "Example Applet")
        XCTAssertEqual(item(id: "app", title: "example app - Status", protected: false).detailTitle, "Status")
        XCTAssertEqual(item(id: "app", title: "\u{200e} 1", protected: false).detailTitle, "1")
        XCTAssertEqual(item(id: "app", title: "Example App", protected: false).tooltip, "Example App")
        XCTAssertEqual(item(id: "sync", title: "Sync", protected: false).tooltip, "Example App — Sync")
        XCTAssertEqual(item(id: "app", title: "example app ", protected: false).tooltip, "Example App")
        XCTAssertEqual(item(id: "app", title: "Unknown Status Item", protected: false).tooltip, "Example App")
        XCTAssertEqual(item(id: "app", title: "Item-11", protected: true).tooltip, "Control Center")
        XCTAssertEqual(item(id: "wifi", title: "WiFi-Internal", protected: true).tooltip, "Control Center — WiFi")
    }

    func testSystemProcessNamesAreNotExposedAsMenuItems() {
        let input = MenuBarItem(id: "input", title: "TextInputMenuAgent", ownerName: "TextInputMenuAgent",
            bundleIdentifier: "com.apple.TextInputMenuAgent", frame: .zero, axElement: nil, supportsPressAction: true)
        XCTAssertEqual(input.tooltip, "Input Menu")
        XCTAssertEqual(input.fallbackSymbolName, "keyboard")
        let siri = MenuBarItem(id: "siri", title: "Siri", ownerName: "SystemUIServer",
            bundleIdentifier: "com.apple.systemuiserver", frame: .zero, axElement: nil,
            supportsPressAction: false, isProtectedSystemItem: true)
        XCTAssertEqual(siri.tooltip, "Siri")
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
