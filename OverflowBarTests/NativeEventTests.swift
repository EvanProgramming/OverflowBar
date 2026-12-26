import AppKit
import XCTest
@testable import OverflowBar

final class NativeEventTests: XCTestCase {
    @MainActor
    func testOnlyAnInterruptedClickNeedsAnEmergencyRelease() async throws {
        var posted: [CGEventType] = []
        var resets = 0
        try await NativeEventRelay.deliverClick(button: .left, send: { posted.append($0) },
                                                emergencyRelease: { resets += 1 })
        XCTAssertEqual(posted, [.leftMouseDown, .leftMouseUp])
        XCTAssertEqual(resets, 0)
        posted.removeAll()
        do {
            try await NativeEventRelay.deliverClick(button: .right, send: {
                posted.append($0)
                if $0 == .rightMouseUp { throw CancellationError() }
            }, emergencyRelease: { resets += 1 })
            XCTFail("The cancellation should propagate")
        } catch is CancellationError {}
        XCTAssertEqual(posted, [.rightMouseDown, .rightMouseUp])
        XCTAssertEqual(resets, 1)
    }

    @MainActor
    func testOutsideClickMonitorCanRecognizeItsOwnRelayedClick() throws {
        let click = try NativeEventRelay.event(type: .leftMouseDown, point: .zero, window: 42, pid: 100, command: false)
        XCTAssertTrue(NativeEventRelay.isRelayedClick(click))
        XCTAssertTrue(NativeEventRelay.isRelayedClick(NSEvent(cgEvent: click)?.cgEvent))
        let ordinary = try XCTUnwrap(CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown,
                                             mouseCursorPosition: .zero, mouseButton: .left))
        XCTAssertFalse(NativeEventRelay.isRelayedClick(ordinary))
        XCTAssertFalse(NativeEventRelay.isRelayedClick(nil))
    }

    @MainActor
    func testNativeDragRetainsMoveOnlyWindowFieldAndCommand() throws {
        let event = try NativeEventRelay.event(type: .leftMouseDown, point: .zero, window: 42, pid: 100, command: true, moving: true)
        XCTAssertEqual(event.getIntegerValueField(CGEventField(rawValue: 0x33)!), 42)
        XCTAssertEqual(event.getIntegerValueField(.mouseEventClickState), 0)
        XCTAssertTrue(event.flags.contains(.maskCommand))
    }
    @MainActor
    func testNativeClickUsesWindowUnderPointerWithoutMoveOnlyField() throws {
        let down = try NativeEventRelay.event(type: .leftMouseDown, point: CGPoint(x: 10, y: 12), window: 42, pid: 100, command: false)
        let up = try NativeEventRelay.event(type: .leftMouseUp, point: CGPoint(x: 10, y: 12), window: 42, pid: 100, command: false)
        XCTAssertEqual(down.getIntegerValueField(.mouseEventWindowUnderMousePointer), 42)
        XCTAssertEqual(down.getIntegerValueField(CGEventField(rawValue: 0x33)!), 0)
        XCTAssertEqual(down.getIntegerValueField(.mouseEventClickState), 1)
        XCTAssertEqual(up.getIntegerValueField(.mouseEventClickState), 0)
    }
}
