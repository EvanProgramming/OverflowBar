import SwiftUI

struct OverflowItemView: View {
    @ObservedObject var item: MenuBarItem
    var touchSized = false
    let action: () -> Void
    let rightAction: () -> Void

    static func artworkSize(imageSize: CGSize?, captured: Bool) -> CGSize {
        guard let size = imageSize, size.width.isFinite, size.height.isFinite,
              size.width > 0, size.height > 0 else { return CGSize(width: 17, height: 17) }
        let height: CGFloat = captured ? 26 : 18
        let width: CGFloat = captured ? 84 : 18
        let scale = min(height / size.height, width / size.width, captured ? 1 : .greatestFiniteMagnitude)
        return CGSize(width: size.width * scale, height: size.height * scale)
    }

    static func artworkSize(for item: MenuBarItem) -> CGSize {
        artworkSize(imageSize: item.displayImage?.size, captured: item.iconImage != nil)
    }

    static func cellWidth(for item: MenuBarItem, slot: CGFloat) -> CGFloat {
        max(slot, ceil(artworkSize(for: item).width) + 8)
    }

    var body: some View {
        touchInteraction(itemButton)
    }

    private var itemButton: some View {
        let artwork = Self.artworkSize(for: item)
        let slot = OverflowPanelLayout.slot(touchSized: touchSized)
        return Button(action: action) {
            Group {
                if let image = item.displayImage {
                    Image(nsImage: image)
                        .renderingMode(item.usesTemplateIcon ? .template : .original)
                        .resizable().interpolation(.high).scaledToFit()
                } else {
                    Image(systemName: item.fallbackSymbolName)
                        .resizable().scaledToFit()
                }
            }
            .foregroundStyle(.primary)
            .frame(width: artwork.width, height: artwork.height)
            .accessibilityHidden(true)
            .frame(width: Self.cellWidth(for: item, slot: slot), height: slot)
            .contentShape(Rectangle())
        }
        .buttonStyle(SecondRowButtonStyle())
        .overlay { RightClickCaptureView(action: rightAction).accessibilityHidden(true) }
        .help(item.tooltip)
        .accessibilityLabel(item.tooltip)
        .accessibilityAction(named: "Open Secondary Action") { rightAction() }
        .accessibilityHint("Press Shift-Return for the secondary action")
    }

    @ViewBuilder private func touchInteraction<Content: View>(_ content: Content) -> some View {
        #if compiler(>=6.4)
        if #available(macOS 27.0, *), touchSized {
            content.highPriorityGesture(
                LongPressGesture(inputKinds: .directTouch)
                    .exclusively(before: TapGesture(inputKinds: .directTouch))
                    .onEnded { gesture in
                        switch gesture {
                        case .first(true): rightAction()
                        case .second: action()
                        default: break
                        }
                    }
            )
        } else {
            content
        }
        #else
        content
        #endif
    }
}

private struct RightClickCaptureView: NSViewRepresentable {
    let action: () -> Void

    func makeNSView(context: Context) -> RightClickView {
        let view = RightClickView()
        view.action = action
        return view
    }

    func updateNSView(_ nsView: RightClickView, context: Context) {
        nsView.action = action
    }
}

private final class RightClickView: NSView {
    var action: (() -> Void)?

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let event = NSApp.currentEvent else { return nil }
        let controlClick = (event.type == .leftMouseDown || event.type == .leftMouseUp) && event.modifierFlags.contains(.control)
        guard controlClick || event.type == .rightMouseDown || event.type == .rightMouseUp else { return nil }
        return super.hitTest(point)
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { action?() } else { super.mouseDown(with: event) }
    }

    override func rightMouseDown(with event: NSEvent) { action?() }
}
