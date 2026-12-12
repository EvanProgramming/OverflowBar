import AppKit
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
