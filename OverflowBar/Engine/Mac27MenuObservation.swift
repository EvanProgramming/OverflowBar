import AppKit
import ApplicationServices

struct Mac27MenuDismissal {
    private var sawInterface = false
    private var emptySamples = 0

    mutating func shouldRehide(interfaceVisible: Bool, menuClosed: Bool, dismissalInput: Bool) -> Bool {
        if interfaceVisible {
            sawInterface = true
            emptySamples = 0
            return false
        }
        if menuClosed { return true }
        if sawInterface {
            emptySamples += 1
            return emptySamples >= 2
        }
        return dismissalInput
    }
}

/// Observes only the apps involved in the current activation. The callbacks
/// are delivered on the main run loop and removed when the activation ends.
final class Mac27MenuObservation {
    private var observers: [AXObserver] = []
    private var rootMenus: [pid_t: AXUIElement] = [:]
    private var monitors: [Any] = []
    private var startedAt: ContinuousClock.Instant?
    private(set) var menuClosed = false
    private var dismissalAt: ContinuousClock.Instant?

    var menuIsOpen: Bool { !rootMenus.isEmpty }
    var dismissalInput: Bool {
        dismissalAt.map { $0.advanced(by: .milliseconds(220)) <= .now } ?? false
    }

    init(item: EngineItemRecord) {
        let context = Unmanaged.passUnretained(self).toOpaque()
        for pid in Set([item.sourcePID, item.ownerPID].compactMap { $0 }) where pid > 0 {
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.055)
            var value: AXObserver?
            guard AXObserverCreate(pid, { _, element, notification, context in
                guard let context else { return }
                Unmanaged<Mac27MenuObservation>.fromOpaque(context).takeUnretainedValue()
                    .receivedMenuEvent(element, notification: notification as String)
            }, &value) == .success, let observer = value else { continue }
            guard AXObserverAddNotification(observer, app, kAXMenuOpenedNotification as CFString, context) == .success,
                  AXObserverAddNotification(observer, app, kAXMenuClosedNotification as CFString, context) == .success
                  else { continue }
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
            observers.append(observer)
        }
    }

    func beginObservingDismissal() {
        startedAt = .now
        let mask: NSEvent.EventTypeMask = [.leftMouseUp, .rightMouseUp, .otherMouseUp, .keyDown]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.receivedInput(event)
        }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.receivedInput(event)
            return event
        }) {
            monitors.append(local)
        }
    }

    deinit {
        for observer in observers {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        for monitor in monitors { NSEvent.removeMonitor(monitor) }
    }

    private func receivedMenuEvent(_ element: AXUIElement, notification: String) {
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success else { return }
        switch notification {
        case kAXMenuOpenedNotification:
            if rootMenus[pid] == nil { rootMenus[pid] = element }
            menuClosed = false
        case kAXMenuClosedNotification:
            guard let menu = rootMenus[pid], CFEqual(menu, element) else { return }
            rootMenus.removeValue(forKey: pid)
            menuClosed = rootMenus.isEmpty
        default:
            break
        }
    }

    private func receivedInput(_ event: NSEvent) {
        if event.type == .keyDown, event.keyCode != 53 { return }
        let now = ContinuousClock.now
        guard let startedAt, now > startedAt.advanced(by: .milliseconds(120)) else { return }
        dismissalAt = now
    }
}
