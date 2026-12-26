import ServiceManagement
import XCTest
@testable import OverflowBar

@MainActor
final class LaunchAtLoginTests: XCTestCase {
    func testFailedRemovalDoesNotPretendTheLoginItemIsOff() {
        var status = SMAppService.Status.enabled
        let login = LaunchAtLoginManager(status: { status }, change: { _ in throw CocoaError(.fileNoSuchFile) })
        login.setEnabled(false)
        XCTAssertNotNil(login.errorMessage)
        XCTAssertTrue(login.isEnabled)
        status = .notRegistered
        login.refresh()
        XCTAssertNil(login.errorMessage)
        XCTAssertFalse(login.isEnabled)
    }

    func testRegistrationErrorCanBeRetriedWithoutLosingTheReason() {
        var status = SMAppService.Status.notRegistered
        var attempts = 0
        let login = LaunchAtLoginManager(status: { status }, change: { _ in
            attempts += 1
            if attempts == 1 { throw CocoaError(.fileNoSuchFile) }
            status = .enabled
        })
        login.setEnabled(true)
        XCTAssertNotNil(login.errorMessage)
        XCTAssertFalse(login.isEnabled)
        login.setEnabled(true)
        XCTAssertNil(login.errorMessage)
        XCTAssertTrue(login.isEnabled)
        XCTAssertEqual(attempts, 2)
    }

    func testPendingLoginItemShowsApprovalInsteadOfOfferingToRegisterAgain() {
        var status = SMAppService.Status.requiresApproval
        let login = LaunchAtLoginManager(status: { status })
        XCTAssertTrue(login.needsApproval)
        XCTAssertFalse(login.isEnabled)
        status = .enabled
        login.refresh()
        XCTAssertFalse(login.needsApproval)
        XCTAssertTrue(login.isEnabled)
        status = .notRegistered
        login.refresh()
        XCTAssertFalse(login.isEnabled)
        XCTAssertFalse(login.needsApproval)
    }
}
