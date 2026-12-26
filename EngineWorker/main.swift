import ApplicationServices
import Foundation
import OSLog

// XPC entry points use serial queues for discovery, activation, and Settings.
final class Worker: NSObject, NSXPCListenerDelegate, EngineWorkerProtocol, @unchecked Sendable {
    private let discovery = ExtrasDiscovery()
    private let mac27Discovery = Mac27Extras()
    private let mac27Activation = Mac27MenuBarActivation()
    private let menuBarSettings = MenuBarSettingsAccessibility()
    private let capturer = CaptureWorker()
    private let queue = DispatchQueue(label: "com.overflowbar.worker", qos: .userInitiated)
    private let activationQueue = DispatchQueue(label: "com.overflowbar.worker.activation", qos: .userInitiated)
    private let settingsQueue = DispatchQueue(label: "com.overflowbar.worker.settings", qos: .userInitiated)
    private let peerLock = NSLock()
    private var peers: [UUID: NSXPCConnection] = [:]
    private var idleAfterPeer: UUID?
    // launchd normally throttles respawns within ten seconds of service launch.
    private let earliestIdleExit = DispatchTime.now() + .seconds(10)
    private let discoveryReplyLock = NSLock()
    private var discoveryReplies: [(Data?, String?) -> Void] = []
    private let parentRequirement: String
    init(parentRequirement: String) { self.parentRequirement = parentRequirement }
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.setCodeSigningRequirement(parentRequirement)
        connection.exportedInterface = NSXPCInterface(with: EngineWorkerProtocol.self)
        connection.exportedObject = self
        let peer = UUID()
        peerLock.withLock {
            peers[peer] = connection
            idleAfterPeer = nil
        }
        connection.invalidationHandler = { [weak self] in self?.disconnected(peer) }
        connection.resume()
        return true
    }

    private func disconnected(_ peer: UUID) {
        let becameIdle = peerLock.withLock {
            guard peers.removeValue(forKey: peer) != nil, peers.isEmpty else { return false }
            idleAfterPeer = peer
            return true
        }
        guard becameIdle else { return }

        settingsQueue.asyncAfter(deadline: .now() + .seconds(1)) {
            guard self.peerLock.withLock({ self.idleAfterPeer == peer }) else { return }
            // Settings operations use this queue, so cleanup can't race a new switch.
            self.menuBarSettings.close()
            self.settingsQueue.asyncAfter(deadline: self.earliestIdleExit) {
                self.peerLock.withLock {
                    if self.idleAfterPeer == peer { exit(0) }
                }
            }
        }
    }

    func resolve(_ request: Data, reply: @escaping (Data?, String?) -> Void) {
        queue.async {
            guard let target = try? JSONDecoder().decode(EngineItemRecord.self, from: request), let pid = target.sourcePID else { reply(nil, "Unresolved source"); return }
            let snapshot = self.inventory(onlyPID: pid)
            let matches = snapshot.filter { $0.windowID == target.windowID && $0.persistentID == target.persistentID && $0.sourcePID == pid }
            do { reply(try JSONEncoder().encode(matches), nil) }
            catch { reply(nil, error.localizedDescription) }
        }
    }
    func discover(_ reply: @escaping (Data?, String?) -> Void) {
        Logger(subsystem: "com.overflowbar.native", category: "worker").info("Discovery request received")
        discoveryReplyLock.lock()
        discoveryReplies.append(reply)
        let startScan = discoveryReplies.count == 1
        discoveryReplyLock.unlock()
        guard startScan else { return }
        queue.async { autoreleasepool {
            let data: Data?; let error: String?
            do { data = try JSONEncoder().encode(self.inventory()); error = nil }
            catch let failure { data = nil; error = failure.localizedDescription }
            self.discoveryReplyLock.lock()
            let replies = self.discoveryReplies; self.discoveryReplies.removeAll()
            self.discoveryReplyLock.unlock()
            Logger(subsystem: "com.overflowbar.native", category: "worker").info("Discovery replies completed: \(replies.count)")
            replies.forEach { $0(data, error) }
        } }
    }
    func preflightCapture(_ reply: @escaping (Bool) -> Void) {
        reply(CaptureWorker.hasAccess)
    }
    // Only the signed parent can ask. Acknowledge dispatch before entering
    // the system prompt, which can outlast the XPC timeout. Use the same queue
    // as idle shutdown to keep this service alive until the prompt returns.
    func requestCapturePermission(_ reply: @escaping (Bool) -> Void) {
        guard #unavailable(macOS 27),
              Bundle.main.bundleIdentifier == "com.overflowbar.mac26.v6.CaptureWorker" else {
            reply(false)
            return
        }
        settingsQueue.async {
            reply(true)
            _ = CGRequestScreenCaptureAccess()
        }
    }
    func capture(_ windowIDs: [NSNumber], reply: @escaping (Data?, String?) -> Void) {
        guard !windowIDs.isEmpty, CaptureWorker.hasAccess else {
            reply(try? JSONEncoder().encode([EngineCaptureFrame]()), nil)
            return
        }
        let requested = windowIDs.prefix(64).map(\.uint32Value)
        Task {
            let onscreen = await capturer.captureOnscreen(requested)
            let captured = Set(onscreen.map(\.windowID))
            queue.async { autoreleasepool {
                let offscreen = self.capturer.capture(requested.filter { !captured.contains($0) }, budget: max(0, 16 * 1024 * 1024 - onscreen.reduce(0, { $0 + $1.pixels.count })))
                do { reply(try JSONEncoder().encode(onscreen + offscreen), nil) }
                catch { reply(nil, error.localizedDescription) }
                if self.capturer.shouldRecycle { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { exit(0) } }
            } }
        }
    }

    func press(_ request: Data, reply: @escaping (Bool, String?) -> Void) {
        queue.async {
            guard let item = try? JSONDecoder().decode(EngineItemRecord.self, from: request) else { reply(false, "Invalid target"); return }
            switch self.discovery.press(item) {
            case .sent: reply(true, nil)
            case .unsupported: reply(false, nil)
            case .unavailable: reply(false, "Status item unavailable")
            }
        }
    }
    private func inventory(onlyPID: pid_t? = nil) -> [EngineItemRecord] {
        if #available(macOS 27.0, *) { return mac27Discovery.items(onlyPID: onlyPID).map(\.record) }
        return discovery.discover(onlyPID: onlyPID)
    }

    func activateMac27Item(_ request: Data, contextMenu: Bool, reply: @escaping (Bool, String?) -> Void) {
        activationQueue.async {
            guard #available(macOS 27.0, *),
                  let item = try? JSONDecoder().decode(EngineItemRecord.self, from: request) else {
                reply(false, "Unsupported status item action")
                return
            }
            reply(self.mac27Activation.activate(item, contextMenu: contextMenu), nil)
        }
    }

    func menuBarSwitch(_ request: Data, reply: @escaping (Data?, String?) -> Void) {
        settingsQueue.async {
            guard #available(macOS 27.0, *),
                  let request = try? JSONDecoder().decode(MenuBarSwitchRequest.self, from: request),
                  let state = self.menuBarSettings.perform(request),
                  let data = try? JSONEncoder().encode(state) else {
                reply(nil, "Switch unavailable")
                return
            }
            reply(data, nil)
        }
    }

    func closeMenuBarControls(windowOwner: Int32, reply: @escaping () -> Void) {
        settingsQueue.async {
            self.menuBarSettings.close(windowOwner: windowOwner)
            reply()
        }
    }

    func shutdown(_ reply: @escaping () -> Void) { reply(); DispatchQueue.main.async { exit(0) } }
}

do {
    let parent = try PeerSigning.containingApplication(of: Bundle.main.bundleURL)
    let worker = Worker(parentRequirement: try PeerSigning.requirement(for: parent))
    let listener = NSXPCListener.service()
    listener.delegate = worker
    listener.resume()
} catch {
    fputs("OverflowBar worker rejected an invalid enclosing app signature\n", stderr)
    exit(1)
}
