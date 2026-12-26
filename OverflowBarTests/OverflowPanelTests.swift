import AppKit
import Carbon
import SwiftUI
import XCTest
@testable import OverflowBar

final class OverflowPanelTests: XCTestCase {
    func testOnlyTheWallpaperPreviewUsesClearGlass() {
        guard #available(macOS 26, *) else { return }
        let standard = MenuBarMaterial(reduceTransparency: false, contrast: .standard)
        XCTAssertEqual(standard.rowGlass(inFloatingPanel: false, reduceMotion: false), .clear.interactive())
        XCTAssertEqual(standard.rowGlass(inFloatingPanel: false, reduceMotion: true), .clear)
        XCTAssertEqual(standard.rowGlass(inFloatingPanel: true, reduceMotion: false), .regular)
    }

    @MainActor
    func testInvitationCanBeTabbedToWithoutChangingArrowNavigation() {
        let state = OverflowPanelPresentationState()
        state.invitation = .star
        state.keyboardSelection = .item("icon")
        var activated: OverflowPanelControl?
        func press(_ code: Int) {
            let controls = OverflowPanelControl.ordered(itemIDs: ["icon"], showTools: false, includesClose: false,
                                                        hasInvitation: state.invitation != nil)
            _ = state.handleKey(key(code), controls: controls, rightToLeft: false) { control, _ in activated = control }
        }
        press(kVK_RightArrow)
        XCTAssertEqual(state.keyboardSelection, .item("icon"))
        press(kVK_Tab)
        press(kVK_Return)
        XCTAssertEqual(activated, .invitationPrimary)
        press(kVK_Tab)
        press(kVK_Space)
        XCTAssertEqual(activated, .invitationDismiss)
    }

    @MainActor
    func testEitherAccessibilityPreferenceReplacesGlassAndTranslucentMaterials() throws {
        XCTAssertFalse(MenuBarMaterial(reduceTransparency: false, contrast: .standard).isOpaque)
        for (reduce, contrast) in [(true, ColorSchemeContrast.standard), (false, .increased), (true, .increased)] {
            let material = MenuBarMaterial(reduceTransparency: reduce, contrast: contrast)
            XCTAssertTrue(material.isOpaque)
            if #available(macOS 26, *) {
                for floating in [true, false] {
                    XCTAssertNil(material.rowGlass(inFloatingPanel: floating, reduceMotion: false))
                }
            }
            for scheme in [ColorScheme.light, .dark] {
                let sample = VStack(spacing: 0) {
                    Rectangle().fill(material.menuBarFill).frame(width: 144, height: 34)
                    Capsule().fill(material.fallbackRowFill).frame(width: 144, height: 44)
                }.environment(\.colorScheme, scheme)
                let image = try XCTUnwrap(ImageRenderer(content: sample).cgImage)
                let rep = NSBitmapImageRep(cgImage: image)
                for y in [17, 56] {
                    XCTAssertEqual(try XCTUnwrap(rep.colorAt(x: 72, y: y)).alphaComponent, 1)
                }
            }
        }
    }

    func testDefaultPanelLeavesNoSpaceOrKeyboardStopsForHiddenTools() {
        let row = OverflowPanelLayout(itemWidths: [40], touchSized: false, hasFeedback: false)
        XCTAssertEqual(row.width(available: 1280), 40 + 2 * (OverflowPanelLayout.endPadding + OverflowPanelLayout.glassInset))
        XCTAssertEqual(OverflowPanelControl.ordered(itemIDs: ["a"], showTools: false, includesClose: false), [.item("a")])
        XCTAssertEqual(OverflowPanelControl.ordered(itemIDs: [], showTools: false, includesClose: false), [.layout])
        XCTAssertEqual(OverflowPanelControl.ordered(itemIDs: [], showTools: true, includesClose: false), [.layout, .settings])
        let touch = OverflowPanelLayout(itemWidths: [40], touchSized: true, hasFeedback: false)
        XCTAssertEqual(touch.width(available: 1280), row.width(available: 1280) + touch.slot + OverflowPanelLayout.dividerWidth)
        XCTAssertEqual(OverflowPanelControl.ordered(itemIDs: ["a"], showTools: false, includesClose: true), [.item("a"), .close])
    }

    @MainActor
    func testSettingsShortcutWorksWithHiddenToolsButDoesNotStealKeysOnHover() throws {
        let state = OverflowPanelPresentationState()
        let shortcut = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
            timestamp: 0, windowNumber: 0, context: nil, characters: ",", charactersIgnoringModifiers: ",",
            isARepeat: false, keyCode: UInt16(kVK_ANSI_Comma)))
        let controls = OverflowPanelControl.ordered(itemIDs: ["icon"], showTools: false, includesClose: false)
        XCTAssertFalse(state.handleKey(shortcut, controls: controls, rightToLeft: false) { _, _ in XCTFail() })
        state.keyboardSelection = .item("icon")
        var activated: OverflowPanelControl?
        XCTAssertTrue(state.handleKey(shortcut, controls: controls, rightToLeft: false) { control, _ in activated = control })
        XCTAssertEqual(activated, .settings)
    }

    @MainActor
    func testHidingToolsWhileFocusedDoesNotOpenTheFirstIcon() {
        let state = OverflowPanelPresentationState()
        state.keyboardSelection = .settings
        XCTAssertTrue(state.handleKey(key(kVK_Return), controls: [.item("other")], rightToLeft: false) { _, _ in
            XCTFail("A hidden button must not trigger another action")
        })
        XCTAssertEqual(state.keyboardSelection, .item("other"))
    }

    func testEmptyPanelFitsOneLabeledActionAndItsSettingsButton() {
        let empty = OverflowPanelLayout(itemWidths: [], touchSized: false, hasFeedback: false, showTools: true)
        let width = empty.width(available: 1280)
        let titleWidth = (empty.emptyActionTitle as NSString).size(withAttributes: [.font: NSFont.preferredFont(forTextStyle: .body)]).width
        XCTAssertGreaterThan(width, titleWidth + empty.slot + 32)
        XCTAssertLessThan(width, 200)
        XCTAssertFalse(empty.scrolls(at: width))
        XCTAssertEqual(empty.rowHeight, 48)
    }

    func testCrowdedPanelStaysWithinItsDisplayAndKeyboardActionsHaveSpace() {
        let crowded = OverflowPanelLayout(itemWidths: Array(repeating: 44, count: 60), touchSized: true, hasFeedback: false)
        XCTAssertEqual(crowded.slot, 44)
        XCTAssertEqual(crowded.width(available: 320), 304)
        XCTAssertEqual(crowded.width(available: 1920), 720)
    }

    func testFailureExpandsSingleIconPanelForReadableFeedback() {
        let normal = OverflowPanelLayout(itemWidths: [32], touchSized: false, hasFeedback: false)
        let warning = OverflowPanelLayout(itemWidths: [32], touchSized: false, hasFeedback: true)
        XCTAssertGreaterThan(warning.width(available: 1280), normal.width(available: 1280))
    }

    @MainActor
    func testWideCapturedStatusExtraKeepsItsShapeAndControlsShelfOverflow() {
        let wide = OverflowItemView.artworkSize(imageSize: .init(width: 160, height: 32), captured: true)
        XCTAssertEqual(wide.width, 84)
        XCTAssertEqual(wide.width / wide.height, 5, accuracy: 0.0001)
        let tiny = OverflowItemView.artworkSize(imageSize: .init(width: 14, height: 12), captured: true)
        XCTAssertEqual(tiny, .init(width: 14, height: 12))
        let appIcon = OverflowItemView.artworkSize(imageSize: .init(width: 512, height: 512), captured: false)
        XCTAssertEqual(appIcon, .init(width: 18, height: 18))
        let rail = OverflowPanelLayout(itemWidths: [wide.width + 8, 32], touchSized: false, hasFeedback: false)
        XCTAssertFalse(rail.scrolls(at: rail.width(available: 1280)))
        XCTAssertFalse(rail.scrolls(at: rail.width(available: 180)))
        XCTAssertTrue(rail.scrolls(at: rail.width(available: 150)))
        var withTools = rail
        withTools.showTools = true
        XCTAssertTrue(withTools.scrolls(at: withTools.width(available: 180)))
    }

    @MainActor
    func testLiveCaptureChangesTheMeasuredLayoutForAnExistingItem() {
        let item = MenuBarItem(id: "sample", title: "Sample", ownerName: "Sample", bundleIdentifier: nil,
                               frame: .zero, axElement: nil, supportsPressAction: true)
        let before = OverflowPanelLayout(items: [item], touchSized: false, hasFeedback: false)
        item.iconImage = NSImage(size: .init(width: 100, height: 24))
        let after = OverflowPanelLayout(items: [item], touchSized: false, hasFeedback: false)
        XCTAssertNotEqual(before, after)
        XCTAssertGreaterThan(after.width(available: 1280), before.width(available: 1280))
    }

    @MainActor
    func testReturnDoesNotActivateAnotherAppIfTheFocusedExtraDisappears() {
        let state = OverflowPanelPresentationState()
        state.keyboardSelection = .item("gone")
        let controls = OverflowPanelControl.ordered(itemIDs: ["other"], showTools: true, includesClose: false)
        XCTAssertTrue(state.handleKey(key(kVK_Return), controls: controls, rightToLeft: false) { _, _ in
            XCTFail("A vanished extra must never dispatch the click to a different app")
        })
        XCTAssertEqual(state.keyboardSelection, .layout)
    }

    @MainActor
    func testFiveIconShelfNavigatesAndOpensSettingsWithoutAFocusedButton() {
        let panel = OverflowPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let state = OverflowPanelPresentationState()
        let controls = OverflowPanelControl.ordered(itemIDs: ["a", "b", "c", "d", "e"], showTools: true, includesClose: false)
        state.keyboardSelection = controls.first
        XCTAssertFalse(state.showsKeyboardFocus)
        var activated: OverflowPanelControl?
        panel.onShelfKey = { event in
            state.handleKey(event, controls: controls, rightToLeft: false) { choice, _ in activated = choice }
        }
        for _ in 0..<6 {
            panel.sendEvent(key(kVK_RightArrow, modifiers: [.function, .numericPad]))
        }
        XCTAssertEqual(state.keyboardSelection, .settings)
        XCTAssertTrue(state.showsKeyboardFocus)
        panel.sendEvent(key(kVK_Return))
        XCTAssertEqual(activated, .settings)
    }

    @MainActor
    func testShelfKeyboardSecondaryActionAndModifierRouting() {
        let controls = OverflowPanelControl.ordered(itemIDs: ["a", "b"], showTools: true, includesClose: true)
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

final class StatusItemClickTests: XCTestCase {
    func testPrimaryAndModifiedStatusItemClicks() {
        XCTAssertEqual(StatusItemClick(modifiers: []), .panel)
        XCTAssertEqual(StatusItemClick(modifiers: .control), .controlMenu)
        XCTAssertEqual(StatusItemClick(modifiers: [], secondaryButton: true), .controlMenu)
        XCTAssertEqual(StatusItemClick(modifiers: .option), .revealOriginals)
        XCTAssertEqual(StatusItemClick(modifiers: [.control, .option]), .revealOriginals)
    }
}

final class MenuBarHoverRevealStateTests: XCTestCase {
    func testHoverGivesTimeToReachTheRowAndDismissesWhenLeavingIt() {
        var state = PanelHoverState()
        state.show(takingFocus: false)
        XCTAssertTrue(state.isPreview)
        XCTAssertFalse(state.shouldDismiss(enabled: true, pointerInside: false, now: 0))
        XCTAssertFalse(state.shouldDismiss(enabled: true, pointerInside: false, now: 0.15))
        XCTAssertFalse(state.shouldDismiss(enabled: true, pointerInside: true, now: 0.18))
        XCTAssertFalse(state.shouldDismiss(enabled: true, pointerInside: false, now: 1))
        XCTAssertTrue(state.shouldDismiss(enabled: true, pointerInside: false, now: 1.4))
        XCTAssertTrue(state.shouldDismiss(enabled: false, pointerInside: true, now: 2))
    }

    func testClickPinsAHoverPreviewAndASecondClickDismissesIt() {
        var state = PanelHoverState()
        state.show(takingFocus: false)
        XCTAssertFalse(state.shouldCloseOnClick(visible: true, closing: false))
        state.show(takingFocus: true)
        XCTAssertFalse(state.shouldDismiss(enabled: true, pointerInside: false, now: 1))
        XCTAssertFalse(state.shouldDismiss(enabled: false, pointerInside: false, now: 3))
        XCTAssertTrue(state.shouldCloseOnClick(visible: true, closing: false))
        XCTAssertFalse(state.shouldCloseOnClick(visible: true, closing: true))
        XCTAssertFalse(state.shouldCloseOnClick(visible: false, closing: false))
    }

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
