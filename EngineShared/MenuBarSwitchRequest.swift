import Foundation

struct MenuBarSwitchTarget: Codable, Hashable, Sendable {
    static let settingsBundle = "com.apple.systempreferences"
    static let settingsExtension = "com.apple.ControlCenter-Settings.extension"
    static let paneURL = URL(string: "x-apple.systempreferences:" + settingsExtension)!

    let bundleIdentifier: String
    let name: String

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.bundleIdentifier == rhs.bundleIdentifier }
    func hash(into hasher: inout Hasher) { hasher.combine(bundleIdentifier) }

    var isThirdParty: Bool {
        !bundleIdentifier.isEmpty && !bundleIdentifier.lowercased().hasPrefix("com.apple.") &&
            bundleIdentifier != "com.overflowbar.mac26.v6" && !name.isEmpty
    }
}

extension MenuBarSwitchTarget {
    init?(item: EngineItemRecord, appName: String) {
        guard !item.isOwnControl, let bundleIdentifier = item.bundleIdentifier else { return nil }
        self.init(bundleIdentifier: bundleIdentifier, name: appName)
        guard isThirdParty else { return nil }
    }

    static func containingApplicationURLs(for bundleURL: URL) -> [URL] {
        guard bundleURL.isFileURL else { return [] }
        var child = bundleURL.resolvingSymlinksInPath()
        var result: [URL] = []
        while child.pathComponents.count > 1 {
            let parent = child.deletingLastPathComponent()
            if child.lastPathComponent == "Contents", parent.pathExtension.lowercased() == "app" {
                result.append(parent)
            }
            child = parent
        }
        return result
    }
}

struct MenuBarSwitchSection {
    private var allowsApps = false
    private(set) var finished = false

    mutating func visit(role: String?, labels: Set<String>, headings: Set<String>) -> Bool {
        if !headings.isDisjoint(with: labels) {
            allowsApps = true
        } else if allowsApps, role == "AXHeading" {
            allowsApps = false
            finished = true
        }
        return allowsApps && (role == "AXSwitch" || role == "AXCheckBox")
    }
}

enum MenuBarControlsSheet {
    static let title = "Menu Bar Controls"

    static func windowToClose<Window>(used: Window?, main: Window?, windows: [Window]) -> Window? {
        used ?? main ?? (windows.count == 1 ? windows.first : nil)
    }

    static func normalizedName(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping.lowercased()
    }

    static func unambiguousNames(_ names: Set<String>, appURL: URL?,
                                 otherApps: [(name: String, bundleURL: URL?)]) -> Set<String> {
        let appPath = appURL?.resolvingSymlinksInPath().pathComponents
        let conflicting = otherApps.compactMap { other -> String? in
            if let appPath, let otherPath = other.bundleURL?.resolvingSymlinksInPath().pathComponents,
               otherPath.count > appPath.count, otherPath.starts(with: appPath) {
                return nil
            }
            return normalizedName(other.name)
        }
        return Set(names.map(normalizedName)).subtracting(conflicting).subtracting([""])
    }

    static func matchSwitch(identifiers: [String?], owners: [(target: MenuBarSwitchTarget, names: Set<String>)],
                            rowNames: () -> [Set<String>]) -> (target: MenuBarSwitchTarget, index: Int)? {
        for owner in owners {
            let matches = identifiers.indices.filter { identifiers[$0] == owner.target.bundleIdentifier }
            if let index = matches.first { return matches.count == 1 ? (owner.target, index) : nil }
        }
        let labels = rowNames().map { Set($0.map(normalizedName)) }
        for (position, owner) in owners.enumerated() {
            // A shared display name belongs to the containing app unless a
            // switch supplied the helper's explicit bundle identifier.
            let containingNames = owners.dropFirst(position + 1).flatMap { $0.names }
            let names = owner.names.subtracting(containingNames)
            let matches = labels.indices.filter { !names.isDisjoint(with: labels[$0]) }
            if let index = matches.first { return matches.count == 1 ? (owner.target, index) : nil }
        }
        return nil
    }

    static func isLauncher(role: String?, labels: Set<String>, titles: Set<String>) -> Bool {
        role == "AXButton" && labels.contains { label in
            let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
            return titles.contains(trimmed) || titles.contains(trimmed.trimmingCharacters(in: CharacterSet(charactersIn: ".…")))
        }
    }

    static func isHeading(role: String?, labels: Set<String>, titles: Set<String>) -> Bool {
        role == "AXHeading" && !labels.isDisjoint(with: titles)
    }

    static func switchValue(_ value: Any?) -> Bool? {
        if let number = value as? NSNumber, number == 0 || number == 1 { return number.boolValue }
        switch (value as? String)?.lowercased() {
        case "on", "1": return true
        case "off", "0": return false
        default: return nil
        }
    }
}

struct MenuBarSwitchRequest: Codable, Sendable {
    let target: MenuBarSwitchTarget
    let expected: Bool?
    let desired: Bool?
    var allowsContainingApplication = false
}

struct MenuBarSwitchState: Codable, Sendable {
    let wasEnabled: Bool
    let isEnabled: Bool
    var resolvedTarget: MenuBarSwitchTarget? = nil
}
