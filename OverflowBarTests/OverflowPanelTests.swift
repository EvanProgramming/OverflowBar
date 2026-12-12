import AppKit
import Carbon
import XCTest
@testable import OverflowBar

final class OverflowPanelTests: XCTestCase {
    func testEmptyPanelHasRoomForChoosingIconsAndSettings() {
        let empty = OverflowPanelLayout(itemCount: 0, touchSized: false, hasFeedback: false)
        XCTAssertGreaterThanOrEqual(empty.width(available: 1280), 240)
        XCTAssertGreaterThanOrEqual(empty.rowHeight, 44)
    }

    func testCrowdedPanelStaysWithinItsDisplayAndKeyboardActionsHaveSpace() {
        let crowded = OverflowPanelLayout(itemCount: 60, touchSized: true, hasFeedback: false)
        XCTAssertEqual(crowded.slot, 44)
        XCTAssertEqual(crowded.width(available: 320), 304)
        XCTAssertEqual(crowded.width(available: 1920), 720)
    }

    func testFailureExpandsSingleIconPanelForReadableFeedback() {
        let normal = OverflowPanelLayout(itemCount: 1, touchSized: false, hasFeedback: false)
        let warning = OverflowPanelLayout(itemCount: 1, touchSized: false, hasFeedback: true)
        XCTAssertGreaterThan(warning.width(available: 1280), normal.width(available: 1280))
    }

    @MainActor
    func testFiveIconShelfNavigatesAndOpensSettingsWithoutAFocusedButton() {
        let panel = OverflowPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let state = OverflowPanelPresentationState()
        let controls = OverflowPanelControl.ordered(itemIDs: ["a", "b", "c", "d", "e"], includesClose: false)
        state.keyboardSelection = controls.first
        var activated: OverflowPanelControl?
        panel.onShelfKey = { event in
            state.handleKey(event, controls: controls, rightToLeft: false) { choice, _ in activated = choice }
        }
        for _ in 0..<6 {
            panel.sendEvent(key(kVK_RightArrow, modifiers: [.function, .numericPad]))
        }
        XCTAssertEqual(state.keyboardSelection, .settings)
        panel.sendEvent(key(kVK_Return))
        XCTAssertEqual(activated, .settings)
    }

    @MainActor
    func testShelfKeyboardSecondaryActionAndModifierRouting() {
        let controls = OverflowPanelControl.ordered(itemIDs: ["a", "b"], includesClose: true)
        let state = OverflowPanelPresentationState()
        var activated: OverflowPanelControl?
        var button: CGMouseButton?
        func handle(_ event: NSEvent) -> Bool {
            state.handleKey(event, controls: controls, rightToLeft: true) { activated = $0; button = $1 }
        }
        // Hover presentation has no keyboard selection; shortcuts remain with the active app.
        XCTAssertFalse(handle(key(kVK_Return)))
        state.keyboardSelection = .item("a")
        XCTAssertTrue(handle(key(kVK_LeftArrow)))
        XCTAssertEqual(state.keyboardSelection, .item("b"))
        XCTAssertTrue(handle(key(kVK_ANSI_KeypadEnter, modifiers: .shift)))
        XCTAssertEqual(activated, .item("b"))
        XCTAssertEqual(button, .right)
        XCTAssertTrue(handle(key(kVK_Return)))
        XCTAssertEqual(button, .left)
        XCTAssertFalse(handle(key(kVK_RightArrow, modifiers: [.control, .option])))
        XCTAssertFalse(handle(key(kVK_Return, modifiers: .command)))
        XCTAssertFalse(handle(key(kVK_Escape)))
        XCTAssertTrue(handle(key(kVK_Tab, modifiers: .shift)))
        XCTAssertEqual(state.keyboardSelection, .item("a"))
        XCTAssertTrue(handle(key(kVK_Tab, modifiers: .shift)))
        XCTAssertEqual(state.keyboardSelection, .close)
    }

    @MainActor
    private func key(_ code: Int, modifiers: NSEvent.ModifierFlags = []) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
                         windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "",
                         isARepeat: false, keyCode: UInt16(code))!
    }

    @MainActor
    func testExplicitPanelSupportsKeyboardAndEscape() {
        let panel = OverflowPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        XCTAssertTrue(panel.canBecomeKey)
        XCTAssertFalse(panel.canBecomeMain)
        var cancelled = false
        panel.onCancel = { cancelled = true }
        panel.cancelOperation(nil)
        XCTAssertTrue(cancelled)
    }
}

final class MenuBarHoverRevealStateTests: XCTestCase {
    func testFirstMenuBarEntryRevealsOnlyOnceDuringRepeatedMovement() {
        var state = MenuBarHoverRevealState()

        XCTAssertTrue(state.shouldReveal(enabled: true, pointerInMenuBar: true, operationInProgress: false))
        XCTAssertFalse(state.shouldReveal(enabled: true, pointerInMenuBar: true, operationInProgress: false))
        XCTAssertFalse(state.shouldReveal(enabled: true, pointerInMenuBar: true, operationInProgress: false))
    }

    func testLeavingAndReenteringAllowsAnotherReveal() {
        var state = MenuBarHoverRevealState()

        XCTAssertTrue(state.shouldReveal(enabled: true, pointerInMenuBar: true, operationInProgress: false))
        XCTAssertFalse(state.shouldReveal(enabled: true, pointerInMenuBar: false, operationInProgress: false))
        XCTAssertTrue(state.shouldReveal(enabled: true, pointerInMenuBar: true, operationInProgress: false))
    }

    func testDisabledHoverResetsEntryState() {
        var state = MenuBarHoverRevealState()

        XCTAssertTrue(state.shouldReveal(enabled: true, pointerInMenuBar: true, operationInProgress: false))
        XCTAssertFalse(state.shouldReveal(enabled: false, pointerInMenuBar: true, operationInProgress: false))
        XCTAssertTrue(state.shouldReveal(enabled: true, pointerInMenuBar: true, operationInProgress: false))
    }

    func testNativeOperationSuppressesRevealUntilPointerLeaves() {
        var state = MenuBarHoverRevealState()

        XCTAssertFalse(state.shouldReveal(enabled: true, pointerInMenuBar: true, operationInProgress: true))
        XCTAssertFalse(state.shouldReveal(enabled: true, pointerInMenuBar: true, operationInProgress: false))
        XCTAssertFalse(state.shouldReveal(enabled: true, pointerInMenuBar: false, operationInProgress: false))
        XCTAssertTrue(state.shouldReveal(enabled: true, pointerInMenuBar: true, operationInProgress: false))
    }
}
