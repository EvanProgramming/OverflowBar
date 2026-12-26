import AppKit
import SwiftUI

/// The illustration never moves the system pointer or changes a permission.
/// Its drop point and switch match the two rows in the miniature list.
struct PermissionDragFrame {
    static let duration = 4.2
    static let source = CGPoint(x: 30, y: 45)
    static let listLeading: CGFloat = 104
    static let drop = CGPoint(x: listLeading + 19, y: 60)

    let icon: CGPoint
    let cursor: CGPoint
    let cursorOpacity: Double
    let press: CGFloat
    let pickup: CGFloat
    let travel: CGFloat
    let highlight: CGFloat
    let added: CGFloat
    let enabled: CGFloat

    init(elapsed: TimeInterval, width: CGFloat) {
        func ease(_ start: Double, _ end: Double) -> CGFloat {
            let t = min(1, max(0, (elapsed - start) / (end - start)))
            return t * t * (3 - 2 * t)
        }

        let approach = 1 - ease(0.08, 0.67)
        pickup = ease(0.74, 0.95)
        travel = ease(0.94, 2.02)
        highlight = ease(1.45, 1.77) - ease(2.10, 2.46)
        added = ease(2.02, 2.20)
        let reach = ease(2.33, 3.03)
        enabled = ease(3.16, 3.38)
        let leave = ease(3.57, Self.duration)

        let from = Self.source, to = Self.drop
        icon = CGPoint(x: from.x + (to.x - from.x) * travel,
                       y: from.y + (to.y - from.y) * travel - 23 * 4 * travel * (1 - travel))
        cursor = CGPoint(x: icon.x + 42 * approach + (width - 25 - to.x) * reach + 8 * leave,
                         y: icon.y + 25 * approach - 10 * 4 * reach * (1 - reach) + 16 * leave)
        cursorOpacity = ease(0, 0.24) * (1 - leave)
        press = ease(0.66, 0.77) - ease(0.84, 1.02) + ease(3.02, 3.16) - ease(3.16, 3.32)
    }
}

struct PermissionDragExample: View {
    let replay: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction
    @State private var start: Date?

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                AppBundleIcon { start = nil }
                    .frame(width: 54, height: 54)
                    .position(PermissionDragFrame.source)
                    .help("Drag OverflowBar to the list or use the Add button in System Settings.")
                TimelineView(.animation(minimumInterval: 1 / 60, paused: start == nil || reduceMotion)) { context in
                    let elapsed = reduceMotion ? nil : start.map { context.date.timeIntervalSince($0) }
                    illustration(PermissionDragFrame(elapsed: elapsed ?? PermissionDragFrame.duration,
                                                     width: proxy.size.width))
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .frame(height: 78)
        .task(id: replay) {
            guard !reduceMotion else { return }
            start = Date()
            do { try await Task.sleep(for: .seconds(PermissionDragFrame.duration)) }
            catch { return }
            start = nil
        }
        .onChange(of: reduceMotion) { if reduceMotion { start = nil } }
    }

    private func illustration(_ frame: PermissionDragFrame) -> some View {
        ZStack(alignment: .topLeading) {
            Image(systemName: "arrow.forward")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.secondary)
                .position(x: 79, y: 44)
                .opacity(1 - frame.pickup + frame.added)
            exampleList(frame)
                .padding(.leading, PermissionDragFrame.listLeading)

            if frame.pickup > 0 && frame.added < 1 {
                let size = 48 - 26 * frame.travel
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: size, height: size)
                    .shadow(color: .black.opacity(0.35), radius: 5, y: 4)
                    .opacity(0.90 * frame.pickup * (1 - frame.added))
                    .position(frame.icon)
            }
            if frame.cursorOpacity > 0 {
                let pointer = NSCursor.arrow
                let size = pointer.image.size
                let scale = 1.15 - 0.19 * frame.press
                // The gesture mirrors with the list, but the tip of a Mac
                // pointer is always in the upper left of its image.
                let dx = (size.width / 2 - pointer.hotSpot.x) * scale
                let dy = (size.height / 2 - pointer.hotSpot.y) * scale
                Image(nsImage: pointer.image)
                    .scaleEffect(scale)
                    .shadow(color: .black.opacity(0.32), radius: 1.5, y: 1)
                    .opacity(frame.cursorOpacity)
                    .position(x: frame.cursor.x + (direction == .rightToLeft ? -dx : dx), y: frame.cursor.y + dy)
            }
        }
    }

    private func exampleList(_ frame: PermissionDragFrame) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Example")
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary.opacity(0.8))
                .frame(height: 16)
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 4).frame(width: 16, height: 16)
                    Capsule().frame(width: 53, height: 5)
                    Spacer()
                    exampleSwitch(0)
                }
                .foregroundStyle(.quaternary)
                .frame(height: 28)
                Divider()
                HStack(spacing: 6) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable().frame(width: 22, height: 22)
                    Text("OverflowBar").font(.callout.weight(.medium))
                    Spacer(minLength: 0)
                    exampleSwitch(frame.enabled)
                }
                .opacity(frame.added)
                .frame(height: 31)
            }
            .padding(.horizontal, 8)
            .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 9))
            .overlay {
                RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(.primary.opacity(0.14), lineWidth: 1)
                RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(Color.accentColor, lineWidth: 2)
                    .opacity(frame.highlight)
            }
        }
    }

    private func exampleSwitch(_ progress: CGFloat) -> some View {
        Capsule()
            .fill(Color.primary.opacity(0.19))
            .overlay { Capsule().fill(Color.accentColor).opacity(progress) }
            .frame(width: 30, height: 18)
            .overlay(alignment: .leading) {
                Circle().fill(.white)
                    .frame(width: 14, height: 14)
                    .shadow(color: .black.opacity(0.13), radius: 1, y: 0.5)
                    .offset(x: 2 + 12 * progress)
            }
    }
}

private struct AppBundleIcon: NSViewRepresentable {
    let onDrag: () -> Void

    func makeNSView(context: Context) -> AppBundleDragSource {
        let icon = AppBundleDragSource()
        icon.setAccessibilityElement(true)
        icon.setAccessibilityRole(.image)
        icon.setAccessibilityLabel("OverflowBar application")
        return icon
    }

    func updateNSView(_ view: AppBundleDragSource, context: Context) {
        view.onDrag = onDrag
    }
}

final class AppBundleDragSource: NSView, NSDraggingSource {
    var onDrag: (() -> Void)?
    private var mouseDownEvent: NSEvent?

    override func draw(_ dirtyRect: NSRect) {
        NSApp.applicationIconImage.draw(in: bounds)
    }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { mouseDownEvent = event }
    override func mouseUp(with event: NSEvent) { mouseDownEvent = nil }

    override func mouseDragged(with event: NSEvent) {
        guard let mouseDownEvent else { return }
        let start = mouseDownEvent.locationInWindow
        let point = event.locationInWindow
        guard hypot(point.x - start.x, point.y - start.y) >= 3 else { return }
        self.mouseDownEvent = nil
        onDrag?()
        // The original press keeps the file under the pointer, even on a quick drag.
        beginDraggingSession(with: [draggingItem()], event: mouseDownEvent, source: self)
    }

    func draggingItem() -> NSDraggingItem {
        let item = NSDraggingItem(pasteboardWriter: Bundle.main.bundleURL as NSURL)
        item.setDraggingFrame(bounds, contents: NSApp.applicationIconImage)
        return item
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }
}
