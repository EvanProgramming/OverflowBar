import XCTest
@testable import OverflowBar

final class Mac27MenuDismissalTests: XCTestCase {
    func testMenuCloseRehidesAfterTheLastSubmenuCloses() {
        var dismissal = Mac27MenuDismissal()
        XCTAssertFalse(dismissal.shouldRehide(interfaceVisible: true, menuClosed: false, dismissalInput: false))
        XCTAssertFalse(dismissal.shouldRehide(interfaceVisible: true, menuClosed: true, dismissalInput: true))
        XCTAssertTrue(dismissal.shouldRehide(interfaceVisible: false, menuClosed: true, dismissalInput: false))
    }

    func testAWindowThatMomentarilyDisappearsDoesNotRehide() {
        var dismissal = Mac27MenuDismissal()
        XCTAssertFalse(dismissal.shouldRehide(interfaceVisible: true, menuClosed: false, dismissalInput: false))
        XCTAssertFalse(dismissal.shouldRehide(interfaceVisible: false, menuClosed: false, dismissalInput: false))
        XCTAssertFalse(dismissal.shouldRehide(interfaceVisible: true, menuClosed: false, dismissalInput: false))
        XCTAssertFalse(dismissal.shouldRehide(interfaceVisible: false, menuClosed: false, dismissalInput: false))
        XCTAssertTrue(dismissal.shouldRehide(interfaceVisible: false, menuClosed: false, dismissalInput: false))
    }

    func testDismissalInputCanRehideAnUnobservableMenu() {
        var dismissal = Mac27MenuDismissal()
        XCTAssertFalse(dismissal.shouldRehide(interfaceVisible: false, menuClosed: false, dismissalInput: false))
        XCTAssertTrue(dismissal.shouldRehide(interfaceVisible: false, menuClosed: false, dismissalInput: true))
    }
}
