// MenuBarAgent window ownership follows MenuBarAgentWindow.swift in Thaw
// (Toni Förster, GPL-3.0). See THIRD_PARTY_NOTICES.md.
import AppKit
import ApplicationServices
import OSLog

final class Mac27Extras {
    struct Item {
        var record: EngineItemRecord
        let element: AXUIElement
        let actions: [String]
        let sourceElement: AXUIElement
        var projection: AXUIElement?
    }

    private var directCache: [pid_t: [Item]] = [:]
    private var nextApp = 0
    private let log = Logger(subsystem: "com.overflowbar.native", category: "mac27-discovery")

    func items(onlyPID: pid_t? = nil, budget: Duration = .milliseconds(1_600)) -> [Item] {
        guard AXIsProcessTrusted() else {
            directCache.removeAll()
            return []
        }

        let startTime = ContinuousClock.now
        let deadline = startTime.advanced(by: budget)
        let displays = NativeWindowBridge.displays()
        let agent = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.MenuBarAgent").first
        let bars = agent.map {
            drawnItems(agent: $0, onlyPID: onlyPID, displays: displays,
                       deadline: min(deadline, startTime.advanced(by: .milliseconds(550))))
        } ?? []
        let barsByPID = bars.map { Dictionary(grouping: $0, by: { $0.record.sourcePID ?? $0.record.ownerPID }) }
        let drawnPIDs = Set(barsByPID.flatMap(\.keys))

        let running = runningApplications(onlyPID: onlyPID)
        if onlyPID == nil {
            let runningPIDs = Set(running.map(\.processIdentifier))
            directCache = directCache.filter { runningPIDs.contains($0.key) }
        }
        let prioritized = running.filter { drawnPIDs.contains($0.processIdentifier) }
        let remaining = running.filter { !drawnPIDs.contains($0.processIdentifier) }
        let start = remaining.isEmpty ? 0 : nextApp % remaining.count
        let scanOrder = prioritized + Array(remaining.dropFirst(start)) + Array(remaining.prefix(start))
        var direct: [pid_t: [Item]] = onlyPID == nil ? directCache : [:]
        var visited = 0
        for app in scanOrder {
            guard ContinuousClock.now < deadline else { break }
            if let items = appItems(app, displays: displays, deadline: deadline) {
                direct[app.processIdentifier] = items.isEmpty ? nil : items
            }
            visited += 1
        }
        if onlyPID == nil {
            nextApp = start + max(1, visited - prioritized.count)
            directCache = direct
        }

        var items = Set(direct.keys).union(drawnPIDs).sorted().flatMap { pid in
            let drawn = barsByPID.compactMap { $0[pid] }.reduce(into: [Item]()) { result, bar in
                result = merge(result, with: bar, useIncomingFrame: false)
            }
            return merge(direct[pid] ?? [], with: drawn, useIncomingFrame: true)
        }
        let records = Mac27ItemIdentity.assign(to: items.map(\.record))
        for index in items.indices { items[index].record = records[index] }
        let drawnCount = bars.reduce(0) { $0 + $1.count }
        log.debug("Inventory: \(items.count, privacy: .public) icons, \(drawnCount, privacy: .public) drawn entries, \(visited, privacy: .public) apps checked")
        return items.sorted { $0.record.frame.minX < $1.record.frame.minX }
    }

    private func runningApplications(onlyPID: pid_t?) -> [NSRunningApplication] {
        let apps = onlyPID.flatMap(NSRunningApplication.init(processIdentifier:)).map { [$0] } ??
            (onlyPID == nil ? NSWorkspace.shared.runningApplications : [])
        return apps.filter { !$0.isTerminated && $0.bundleIdentifier != nil }
            .sorted { $0.processIdentifier < $1.processIdentifier }
    }

    private func appItems(_ app: NSRunningApplication, displays: [(UInt32, CGRect)],
                          deadline: ContinuousClock.Instant) -> [Item]? {
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.055)
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(root, "AXExtrasMenuBar" as CFString, &value)
        if result == .noValue || result == .attributeUnsupported { return [] }
        guard result == .success, let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let bar = unsafeBitCast(value, to: AXUIElement.self)
        var children: CFTypeRef?
        guard AXUIElementCopyAttributeValue(bar, kAXChildrenAttribute as CFString, &children) == .success,
              let children = children as? [AXUIElement] else { return nil }

        var items: [Item] = []
        for child in children.prefix(160) {
            guard ContinuousClock.now < deadline else { return nil }
            if let item = describe(child, wrapper: nil, app: app, ownerPID: app.processIdentifier,
                                   display: nil, displays: displays) {
                appendDistinct(item, to: &items)
            }
        }
        return items
    }

    private func drawnItems(agent: NSRunningApplication, onlyPID: pid_t?, displays: [(UInt32, CGRect)],
                            deadline: ContinuousClock.Instant) -> [[Item]] {
        let pid = agent.processIdentifier
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root, 0.055)
        var results: [[Item]] = []
        let main = CGMainDisplayID()
        let windows = elements(root, kAXWindowsAttribute).prefix(12).map { window in
            (window, displayID(for: ExtrasDiscovery.frame(window) ?? .zero, displays: displays))
        }.sorted { ($0.1 == main ? 0 : 1) < ($1.1 == main ? 0 : 1) }
        for (window, display) in windows {
            var bar: [Item] = []
            for wrapper in elements(window, kAXChildrenAttribute).prefix(200) {
                if ContinuousClock.now >= deadline { break }
                guard let (element, owner) = original(in: wrapper, agentPID: pid),
                      onlyPID == nil || owner == onlyPID,
                      let app = NSRunningApplication(processIdentifier: owner),
                      let item = describe(element, wrapper: wrapper, app: app, ownerPID: pid,
                                          display: display, displays: displays) else { continue }
                appendDistinct(item, to: &bar)
            }
            if !bar.isEmpty { results.append(bar) }
            if ContinuousClock.now >= deadline { break }
        }
        return results
    }

    private func describe(_ element: AXUIElement, wrapper: AXUIElement?, app: NSRunningApplication,
                          ownerPID: pid_t, display: UInt32?, displays: [(UInt32, CGRect)]) -> Item? {
        guard let bundle = app.bundleIdentifier else { return nil }
        AXUIElementSetMessagingTimeout(element, 0.055)
        let children = elements(element, kAXChildrenAttribute)
        let identifier = label(element, kAXIdentifierAttribute, allowGeneric: true)
            ?? children.lazy.compactMap { self.label($0, kAXIdentifierAttribute, allowGeneric: true) }.first
        let title = label(element, kAXTitleAttribute) ?? label(element, kAXDescriptionAttribute)
        let rawFrame = wrapper.flatMap(ExtrasDiscovery.frame) ?? ExtrasDiscovery.frame(element) ?? .zero
        if app.processIdentifier == ownerPID, wrapper != nil, identifier == nil, title == nil { return nil }
        let preferred = ([element] + Array(children.prefix(3)) + [wrapper].compactMap { $0 })
            .lazy.compactMap { candidate -> (AXUIElement, [String])? in
                var actions: CFArray?
                guard AXUIElementCopyActionNames(candidate, &actions) == .success,
                      let names = actions as? [String], !names.isEmpty else { return nil }
                return (candidate, names)
            }
        let target = preferred.first { $0.1.contains(kAXPressAction) || $0.1.contains(kAXShowMenuAction) }
        let key = identifier.flatMap { $0.hasPrefix("Item-") ? nil : $0 } ?? title
        let persistentID = key.map { "\(bundle)|\($0)" }
        let record = EngineItemRecord(
            persistentID: persistentID, title: title ?? identifier ?? app.localizedName ?? "Menu Bar Item",
            bundleIdentifier: bundle, sourcePID: app.processIdentifier, ownerPID: ownerPID, windowID: 0,
            frame: rawFrame, displayID: display ?? displayID(for: rawFrame, displays: displays),
            accessibilityIdentifier: identifier, supportsPress: target != nil, isElectron: false,
            isOwnControl: bundle == "com.overflowbar.mac26.v6", accessibilityFrame: rawFrame
        )
        return Item(record: record, element: target?.0 ?? element, actions: target?.1 ?? [],
                    sourceElement: element, projection: wrapper)
    }

    private func merge(_ primary: [Item], with incoming: [Item], useIncomingFrame: Bool) -> [Item] {
        var unmatched = incoming
        let allowUnlabelledMatch = primary.count == 1 && incoming.count == 1
        let combined = primary.map { item in
            let sameElement = unmatched.firstIndex { CFEqual(item.element, $0.element) }
            let match = sameElement ?? Mac27ItemIdentity.match(item.record, among: unmatched.map(\.record),
                                                              allowUnlabelledMatch: allowUnlabelledMatch)
            guard let match else {
                return item
            }
            let projected = unmatched.remove(at: match)
            var merged = item.actions.isEmpty && !projected.actions.isEmpty ? projected : item
            let position = (useIncomingFrame && !projected.record.frame.isEmpty) || item.record.frame.isEmpty
                ? projected.record : item.record
            merged.record.frame = position.frame
            merged.record.displayID = position.displayID
            merged.record.ownerPID = position.ownerPID
            merged.record.persistentID = item.record.persistentID ?? projected.record.persistentID
            merged.projection = useIncomingFrame ? projected.projection ?? item.projection : item.projection ?? projected.projection
            return merged
        }
        return combined + unmatched
    }

    private func appendDistinct(_ item: Item, to items: inout [Item]) {
        guard !items.contains(where: { CFEqual(item.element, $0.element) || sameVisibleItem(item.record, $0.record) }) else { return }
        items.append(item)
    }

    private func sameVisibleItem(_ first: EngineItemRecord, _ second: EngineItemRecord) -> Bool {
        guard first.sourcePID == second.sourcePID,
              first.accessibilityIdentifier == second.accessibilityIdentifier else { return false }
        if !first.frame.isEmpty, first.frame == second.frame { return first.title == second.title || first.accessibilityIdentifier != nil }
        guard first.accessibilityIdentifier != nil else { return false }
        if let firstDisplay = first.displayID, let secondDisplay = second.displayID {
            return firstDisplay != secondDisplay
        }
        return first.frame.isEmpty && second.frame.isEmpty && first.title == second.title
    }

    private func original(in wrapper: AXUIElement, agentPID: pid_t) -> (AXUIElement, pid_t)? {
        var candidate = wrapper
        for _ in 0..<8 {
            var pid: pid_t = 0
            guard AXUIElementGetPid(candidate, &pid) == .success, pid > 0 else { return nil }
            if pid != agentPID { return (candidate, pid) }
            guard let child = elements(candidate, kAXChildrenAttribute).first else { return (candidate, agentPID) }
            candidate = child
        }
        return nil
    }

    private func displayID(for rect: CGRect, displays: [(UInt32, CGRect)]) -> UInt32? {
        guard !rect.isEmpty else { return nil }
        return displays.first { $0.1.contains(CGPoint(x: rect.midX, y: rect.midY)) }?.0
    }

    private func elements(_ parent: AXUIElement, _ name: String) -> [AXUIElement] {
        ExtrasDiscovery.value(parent, name) as? [AXUIElement] ?? []
    }

    private func label(_ element: AXUIElement, _ name: String, allowGeneric: Bool = false) -> String? {
        guard let value = ExtrasDiscovery.value(element, name) as? String,
              !value.isEmpty, allowGeneric || !value.hasPrefix("Item-") else { return nil }
        return value
    }
}
