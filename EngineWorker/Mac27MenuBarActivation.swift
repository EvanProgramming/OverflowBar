import AppKit
import ApplicationServices
import OSLog

// The worker calls this only on its serial activation queue.
final class Mac27MenuBarActivation {
    private let discovery = Mac27Extras()
    private let log = Logger(subsystem: "com.overflowbar.native", category: "mac27-activation")

    func activate(_ record: EngineItemRecord, contextMenu: Bool) -> Bool {
        guard AXIsProcessTrusted(), let pid = record.sourcePID,
              let app = NSRunningApplication(processIdentifier: pid),
              app.bundleIdentifier == record.bundleIdentifier else { return false }

        var candidate: Mac27Extras.Item?
        for attempt in 0..<2 {
            let live = discovery.items(onlyPID: pid, budget: .milliseconds(650))
            if let index = Mac27ItemIdentity.activationIndex(for: record, among: live.map(\.record)) {
                let item = live[index]
                if postClick(on: item, contextMenu: contextMenu) {
                    log.info("Dispatched click to a verified menu bar icon")
                    return true
                }
                candidate = item
                if item.projection != nil { break }
            } else {
                candidate = nil
            }
            if attempt == 0 { Thread.sleep(forTimeInterval: 0.07) }
        }
        guard let candidate else {
            log.info("Could not identify the selected menu bar icon for activation")
            return false
        }
        let action = contextMenu || !candidate.actions.contains(kAXPressAction) ? kAXShowMenuAction : kAXPressAction
        guard candidate.actions.contains(action) else { return false }
        AXUIElementSetMessagingTimeout(candidate.element, 0.24)
        let result = AXUIElementPerformAction(candidate.element, action as CFString)
        log.info("Menu bar Accessibility action returned \(result.rawValue, privacy: .public)")
        // A native menu may be tracking even when the call times out.
        return result == .success || result == .cannotComplete
    }

    private func postClick(on item: Mac27Extras.Item, contextMenu: Bool) -> Bool {
        guard let projection = item.projection, CGPreflightPostEventAccess(),
              let frame = ExtrasDiscovery.frame(projection), !frame.isEmpty else { return false }
        let point = CGPoint(x: frame.midX, y: frame.midY)
        guard point.x.isFinite, point.y.isFinite else { return false }
        let desktop = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(desktop, 0.1)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(desktop, Float(point.x), Float(point.y), &hit) == .success,
              let hit, hitBelongsToItem(hit, projection: projection, source: item.sourceElement) else { return false }

        guard !CGEventSource.buttonState(.combinedSessionState, button: .left),
              !CGEventSource.buttonState(.combinedSessionState, button: .right),
              let source = CGEventSource(stateID: .privateState) else { return false }
        let button: CGMouseButton = contextMenu ? .right : .left
        guard let down = CGEvent(mouseEventSource: source, mouseType: contextMenu ? .rightMouseDown : .leftMouseDown,
                                 mouseCursorPosition: point, mouseButton: button),
              let up = CGEvent(mouseEventSource: source, mouseType: contextMenu ? .rightMouseUp : .leftMouseUp,
                               mouseCursorPosition: point, mouseButton: button) else { return false }
        for event in [down, up] {
            event.flags = []
            event.setIntegerValueField(.mouseEventClickState, value: 1)
            event.post(tap: .cgSessionEventTap)
        }
        return true
    }

    private func hitBelongsToItem(_ hit: AXUIElement, projection: AXUIElement, source: AXUIElement) -> Bool {
        var element = hit
        for _ in 0..<6 {
            if CFEqual(element, projection) || CFEqual(element, source) { return true }
            guard let parent = ExtrasDiscovery.value(element, kAXParentAttribute),
                  CFGetTypeID(parent) == AXUIElementGetTypeID() else { return false }
            element = unsafeBitCast(parent, to: AXUIElement.self)
        }
        return false
    }
}
