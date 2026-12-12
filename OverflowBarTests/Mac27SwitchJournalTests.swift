import XCTest
@testable import OverflowBar

@MainActor final class Mac27SwitchJournalTests: XCTestCase {
    func testRecoveryRestoresOnlyTogglesOwnedByOverflowBar() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("recovery.json")
        let app = MenuBarSwitchTarget(bundleIdentifier: "example.changed", name: "Changed")
        let alreadyHidden = MenuBarSwitchTarget(bundleIdentifier: "example.hidden", name: "Hidden")
        var values = [app: true, alreadyHidden: false]
        let access: Mac27SwitchJournal.Access = { app, expected, desired in
            guard let value = values[app] else { throw EngineError.unresolved }
            if value == expected, let desired { values[app] = desired }
            return MenuBarSwitchState(wasEnabled: value, isEnabled: values[app]!)
        }
        let session = Mac27SwitchJournal(url: url, access: access)
        let didHide = try await session.hide(app)
        let adoptedExistingSwitch = try await session.hide(alreadyHidden)
        XCTAssertTrue(didHide)
        XCTAssertFalse(adoptedExistingSwitch)
        XCTAssertEqual(values[app], false)

        let recovered = Mac27SwitchJournal(url: url, access: access)
        try await recovered.restore(app)
        XCTAssertEqual(values[app], true)
        XCTAssertEqual(values[alreadyHidden], false)
        XCTAssertTrue(recovered.pending.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testFailedWriteRemainsRecoverableAfterRestart() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("recovery.json")
        let app = MenuBarSwitchTarget(bundleIdentifier: "example.interrupted", name: "Interrupted")
        var enabled = true
        let session = Mac27SwitchJournal(url: url) { _, expected, desired in
            if expected == enabled, let desired {
                enabled = desired
                throw EngineError.settingsSwitchUnavailable
            }
            return MenuBarSwitchState(wasEnabled: enabled, isEnabled: enabled)
        }

        do {
            _ = try await session.hide(app)
            XCTFail("The missing acknowledgement must be surfaced")
        } catch EngineError.settingsSwitchUnavailable {}
        XCTAssertFalse(enabled)

        let recovered = Mac27SwitchJournal(url: url) { _, expected, desired in
            let before = enabled
            if expected == enabled, let desired { enabled = desired }
            return MenuBarSwitchState(wasEnabled: before, isEnabled: enabled)
        }
        XCTAssertEqual(recovered.pending, [app])
        try await recovered.restore(app)
        XCTAssertTrue(enabled)
        XCTAssertFalse(recovered.needsRecovery)
    }

    func testAChangeBeforeTheWriteIsNotClaimedByOverflowBar() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let app = MenuBarSwitchTarget(bundleIdentifier: "example.sync", name: "Example Sync")
        let session = Mac27SwitchJournal(url: directory.appendingPathComponent("recovery.json")) { _, expected, _ in
            let enabled = expected == nil
            return MenuBarSwitchState(wasEnabled: enabled, isEnabled: enabled)
        }
        let changed = try await session.hide(app)
        XCTAssertFalse(changed)
        XCTAssertTrue(session.pending.isEmpty)
    }

    func testRecoveryKeepsEntryWhenSwitchCannotBeRead() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("recovery.json")
        let app = MenuBarSwitchTarget(bundleIdentifier: "example.missing", name: "Missing")
        let session = Mac27SwitchJournal(url: url) { _, _, desired in
            MenuBarSwitchState(wasEnabled: true, isEnabled: desired ?? true)
        }
        _ = try await session.hide(app)

        let recovered = Mac27SwitchJournal(url: url) { _, _, _ in throw EngineError.settingsSwitchUnavailable }
        do {
            try await recovered.restore(app)
            XCTFail("The absent switch must be surfaced")
        } catch EngineError.settingsSwitchUnavailable {}
        XCTAssertEqual(recovered.pending, [app])
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }

    func testTemporaryRevealDetectsAnIconTheUserAlreadyEnabledInOneRequest() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let app = MenuBarSwitchTarget(bundleIdentifier: "example.revealed", name: "Revealed")
        var enabled = true
        var requests = 0
        let session = Mac27SwitchJournal(url: directory.appendingPathComponent("recovery.json")) { _, expected, desired in
            requests += 1
            let before = enabled
            if expected == enabled, let desired { enabled = desired }
            return MenuBarSwitchState(wasEnabled: before, isEnabled: enabled)
        }
        _ = try await session.hide(app)
        XCTAssertFalse(enabled)
        requests = 0
        let revealed = try await session.revealTemporarily(app)
        XCTAssertTrue(revealed)
        XCTAssertTrue(enabled)
        XCTAssertEqual(requests, 1)

        requests = 0
        let alreadyEnabled = try await session.revealTemporarily(app)
        XCTAssertFalse(alreadyEnabled)
        XCTAssertTrue(enabled)
        XCTAssertEqual(requests, 1)
    }
}
