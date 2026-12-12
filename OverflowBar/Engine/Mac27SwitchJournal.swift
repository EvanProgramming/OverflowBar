import Foundation

/// Write-ahead record for switches that were originally enabled. A failed or
/// interrupted write leaves enough information to restore the original value.
@MainActor final class Mac27SwitchJournal {
    typealias Access = (MenuBarSwitchTarget, Bool?, Bool?) async throws -> MenuBarSwitchState

    private let url: URL
    private let access: Access
    private let readError: Error?
    private(set) var pending: [MenuBarSwitchTarget]

    init(url: URL, access: @escaping Access) {
        self.url = url
        self.access = access
        do {
            pending = try JSONDecoder().decode([MenuBarSwitchTarget].self, from: Data(contentsOf: url))
            readError = nil
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            pending = []
            readError = nil
        } catch {
            pending = []
            readError = error
        }
    }

    var needsRecovery: Bool { readError != nil || !pending.isEmpty }

    func hide(_ target: MenuBarSwitchTarget) async throws -> Bool {
        if let readError { throw readError }
        guard !pending.contains(target) else { return true }
        guard try await access(target, nil, nil).isEnabled else { return false }
        try save(pending + [target])
        let result = try await access(target, true, false)
        guard !result.isEnabled else { throw EngineError.moveFailed }
        if !result.wasEnabled {
            try relinquish(target)
            return false
        }
        return true
    }

    /// Returns whether OverflowBar revealed the item. The value can already
    /// be enabled when a user manually re-enables an item in System Settings.
    func revealTemporarily(_ target: MenuBarSwitchTarget) async throws -> Bool {
        guard pending.contains(target) else { return false }
        let state = try await access(target, false, true)
        guard state.isEnabled else { throw EngineError.moveFailed }
        return !state.wasEnabled
    }

    func rehide(_ target: MenuBarSwitchTarget) async throws {
        guard pending.contains(target) else { return }
        guard try await !access(target, true, false).isEnabled else { throw EngineError.moveFailed }
    }

    func restore(_ target: MenuBarSwitchTarget) async throws {
        if let readError { throw readError }
        guard pending.contains(target) else { return }
        guard try await access(target, false, true).isEnabled else { throw EngineError.moveFailed }
        try relinquish(target)
    }

    func relinquish(_ target: MenuBarSwitchTarget) throws {
        try save(pending.filter { $0 != target })
    }

    private func save(_ entries: [MenuBarSwitchTarget]) throws {
        if entries.isEmpty {
            if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
        } else {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(entries).write(to: url, options: .atomic)
        }
        pending = entries
    }
}
