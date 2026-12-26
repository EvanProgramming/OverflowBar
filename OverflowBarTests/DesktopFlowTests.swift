import AppKit
import SwiftUI
import XCTest
@testable import OverflowBar

@MainActor
final class DesktopFlowTests: XCTestCase {
    func testWallpaperSkipsUnavailableFilesAndBoundsDecodedSize() throws {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let photo = try XCTUnwrap(Bundle.main.url(forResource: "ChristmasNight", withExtension: "jpg"))
        XCTAssertNil(DesktopWallpaper.load(from: [missing]))
        let image = try XCTUnwrap(DesktopWallpaper.load(from: [missing, photo]))
        XCTAssertGreaterThan(image.width, image.height)
        XCTAssertLessThanOrEqual(image.width, 1600)
    }

    func testSetupCannotBeResizedSoSmallThatItsActionsDisappear() async throws {
        let suite = "OverflowBarTests.\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let prefs = PreferencesStore(defaults: UserDefaults(suiteName: suite)!)
        let permissions = PermissionManager(checkAccessibility: { false }, checkScreenRecording: { false })
        let gate = OnboardingGate(preferences: prefs, permissions: permissions)
        XCTAssertFalse(gate.canUseMenuBar())
        let controller = OnboardingWindowController(setup: gate, usesAppHiding: false, onContinue: {}, onClose: {})
        let window = try XCTUnwrap(controller.window)
        window.orderBack(nil)
        defer { controller.close() }
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertGreaterThanOrEqual(window.contentMinSize.width, 400)
        XCTAssertGreaterThanOrEqual(window.contentMinSize.height, 320)
    }

    func testEditorSearchCanBeReachedFromToolbarAndKeyboardAndDoesNotChangeSelection() async throws {
        let suite = "OverflowBarTests.\(UUID().uuidString)"
        defer {
            UserDefaults.standard.removePersistentDomain(forName: suite)
            NSWindow.removeFrame(usingName: suite)
        }
        let prefs = PreferencesStore(defaults: UserDefaults(suiteName: suite)!)
        prefs.selectedNativeItems = ["one"]
        let store = MenuBarItemStore(preferences: prefs, engine: StoreTestEngine(items: []), supportsHiding: true)
        let permissions = PermissionManager(checkAccessibility: { true }, checkScreenRecording: { false })
        let controller = LayoutWindowController(store: store, permissions: permissions, frameAutosaveName: suite) {}
        let window = try XCTUnwrap(controller.window)
        window.orderBack(nil)
        defer { controller.close() }
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertGreaterThanOrEqual(window.contentMinSize.width, 500)
        XCTAssertGreaterThanOrEqual(window.contentMinSize.height, 370)
        let menu = LayoutWindowController.menuBarCommands(usesAppHiding: false)
        let shortcut = menu.items.first { $0.keyEquivalent == "f" && $0.keyEquivalentModifierMask == [.command] }
        XCTAssertNotNil(shortcut)
        let search = try XCTUnwrap(window.toolbar?.items.compactMap { $0 as? NSSearchToolbarItem }.first)
        search.searchField.stringValue = "example"
        search.searchField.delegate?.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification,
                                                                        object: search.searchField))
        XCTAssertFalse(store.hasPendingMenuBarChanges)
        XCTAssertEqual(store.pendingSelectionIDs, ["one"])
        controller.close()
        XCTAssertEqual(search.searchField.stringValue, "")
        let edit = LayoutWindowController.editCommands()
        XCTAssertEqual(edit.items.compactMap { $0.keyEquivalent.isEmpty ? nil : $0.keyEquivalent },
                       ["z", "Z", "x", "c", "v", "a"])
    }
}
