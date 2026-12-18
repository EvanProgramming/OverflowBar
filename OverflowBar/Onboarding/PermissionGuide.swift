import AppKit
import SwiftUI

enum GuidedPermission {
    case accessibility, screenRecording

    var settingsURL: URL {
        let anchor = self == .accessibility ? "Privacy_Accessibility" : "Privacy_ScreenCapture"
        return URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)")!
    }

    var paneName: String {
        if self == .screenRecording { return "Screen & System Audio Recording" }
        if #available(macOS 27.3, *) { return "System & App Protection Override" }
        if #available(macOS 27, *) { return "Device Control and Data Access" }
        return "Accessibility"
    }

    var usesPicker: Bool {
        if #available(macOS 27.3, *) { return self == .accessibility }
        return false
    }
}

@MainActor
protocol PermissionGuiding: AnyObject {
    func open(_ permission: GuidedPermission) -> Bool
    func followSettings() -> Bool
    func dismiss(returnToApp: Bool)
}

@MainActor
final class PermissionGuide: PermissionGuiding {
    private weak var source: NSWindow?
    private var panel: NSPanel?
    private var foundSettings = false

    func open(_ permission: GuidedPermission) -> Bool {
        source = NSApp.keyWindow ?? NSApp.mainWindow ?? NSApp.orderedWindows.first(where: { $0.isVisible && $0.canBecomeMain })
        guard NSWorkspace.shared.open(permission.settingsURL) else { return false }
        let content = NSHostingView(rootView: PermissionGuideView(permission: permission) { [weak self] in
            self?.dismiss(returnToApp: true)
        })
        let panel = NSPanel(contentRect: CGRect(origin: .zero, size: content.fittingSize),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "OverflowBar Permission Guide"
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.contentView = content
        self.panel = panel
        foundSettings = false
        return true
    }

    // Window metadata works before Accessibility is granted. Never read the
    // contents or title of another window, or move the user's Settings window.
    func followSettings() -> Bool {
        guard let panel, source?.isVisible == true else { return false }
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier == MenuBarSwitchTarget.settingsBundle else {
            if panel.isVisible { panel.orderOut(nil) }
            return true
        }
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        let frame = Self.settingsFrame(windows: windows, pid: app.processIdentifier,
                                       primaryHeight: NSScreen.screens.first?.frame.height ?? 0)
        if frame == nil && foundSettings { return false }
        foundSettings = frame != nil
        let screen = frame.flatMap { frame in
            NSScreen.screens.first { $0.frame.contains(NSPoint(x: frame.midX, y: frame.midY)) }
        } ?? NSScreen.main
        guard let screen else { return false }
        let origin = Self.origin(size: panel.frame.size, below: frame, visible: screen.visibleFrame)
        if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
        if !panel.isVisible {
            panel.orderFrontRegardless()
            panel.invalidateShadow()
        }
        return true
    }

    func dismiss(returnToApp: Bool) {
        guard let panel else { return }
        self.panel = nil
        panel.orderOut(nil)
        if returnToApp, let source, source.isVisible,
           NSWorkspace.shared.frontmostApplication?.bundleIdentifier == MenuBarSwitchTarget.settingsBundle {
            source.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
        source = nil
    }

    static func settingsFrame(windows: [[String: Any]], pid: pid_t, primaryHeight: CGFloat) -> CGRect? {
        let frames = windows.compactMap { row -> CGRect? in
            guard row[kCGWindowOwnerPID as String] as? pid_t == pid,
                  row[kCGWindowLayer as String] as? Int == 0,
                  let bounds = MenuBarWindowServer.bounds(in: row),
                  bounds.width > 0, bounds.height > 0 else { return nil }
            return CGRect(x: bounds.minX, y: primaryHeight - bounds.maxY, width: bounds.width, height: bounds.height)
        }
        return frames.max { $0.width * $0.height < $1.width * $1.height }
    }

    static func origin(size: CGSize, below frame: CGRect?, visible: CGRect) -> CGPoint {
        let safe = visible.insetBy(dx: 8, dy: 8)
        func clamp(_ value: CGFloat, _ minValue: CGFloat, _ maxValue: CGFloat) -> CGFloat {
            max(minValue, min(value, maxValue)).rounded()
        }
        let x = clamp((frame ?? safe).midX - size.width / 2, safe.minX, safe.maxX - size.width)
        guard let frame else { return CGPoint(x: x, y: safe.minY) }
        let below = frame.minY - size.height - 8
        if below >= safe.minY { return CGPoint(x: x, y: min(below, safe.maxY - size.height)) }
        // Keep the permission list and its Add button usable on short displays.
        let y = clamp(frame.minY, safe.minY, safe.maxY - size.height)
        if frame.maxX + 8 + size.width <= safe.maxX { return CGPoint(x: frame.maxX + 8, y: y) }
        if frame.minX - 8 - size.width >= safe.minX { return CGPoint(x: frame.minX - 8 - size.width, y: y) }
        if frame.maxY + 8 + size.height <= safe.maxY { return CGPoint(x: x, y: frame.maxY + 8) }
        return CGPoint(x: safe.minX, y: safe.minY)
    }
}

private struct PermissionGuideView: View {
    let permission: GuidedPermission
    let close: () -> Void

    private var instruction: String {
        if permission.usesPicker { return "Use + to add OverflowBar" }
        return permission == .screenRecording ? "Drag OverflowBar into the top list" : "Drag OverflowBar into the list"
    }

    var body: some View {
        SecondRowGlass(isPresented: true, inFloatingPanel: true) {
            HStack(spacing: 12) {
                if permission.usesPicker {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 52, height: 52)
                        .accessibilityHidden(true)
                } else {
                    AppBundleIcon().frame(width: 52, height: 52)
                        .help(instruction)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(instruction).font(.title3.weight(.semibold))
                    Text(permission.usesPicker ? "Select OverflowBar and follow the prompts." :
                            "Or use + to add it. If it’s listed, turn it on.")
                        .font(.callout)
                        .foregroundStyle(.primary.opacity(0.8))
                }
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 30, height: 30)
                        .background(.primary.opacity(0.08), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(SecondRowButtonStyle())
                .accessibilityLabel("Close permission guide")
                .help("Close permission guide")
            }
            .padding(.leading, 12)
            .padding(.trailing, 18)
            .padding(.vertical, 10)
        }
        .fixedSize()
        .padding(OverflowPanelLayout.glassInset)
    }
}

private struct AppBundleIcon: NSViewRepresentable {
    func makeNSView(context: Context) -> AppBundleDragSource {
        let view = AppBundleDragSource()
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.image)
        view.setAccessibilityLabel("OverflowBar application")
        view.setAccessibilityHelp("Drag into the permission list or use the Add button in System Settings.")
        return view
    }

    func updateNSView(_ nsView: AppBundleDragSource, context: Context) {}
}

private final class AppBundleDragSource: NSView, NSDraggingSource {
    private var start: CGPoint?

    override func draw(_ dirtyRect: NSRect) {
        NSApp.applicationIconImage.draw(in: bounds)
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        start = event.locationInWindow
    }

    override func mouseDragged(with event: NSEvent) {
        let point = event.locationInWindow
        guard let start, hypot(point.x - start.x, point.y - start.y) >= 3 else { return }
        self.start = nil
        let item = NSDraggingItem(pasteboardWriter: Bundle.main.bundleURL as NSURL)
        item.setDraggingFrame(bounds, contents: NSApp.applicationIconImage)
        beginDraggingSession(with: [item], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }
}
