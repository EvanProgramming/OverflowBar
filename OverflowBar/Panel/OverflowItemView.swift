import SwiftUI

struct OverflowItemView: View {
    let item: MenuBarItem
    var touchSized = false
    let action: () -> Void
    let rightAction: () -> Void

    @State private var isHovering = false

    var body: some View {
        touchInteraction(itemButton)
    }

    private var itemButton: some View {
        Button(action: action) {
            Group {
                if let image = item.displayImage {
                    Image(nsImage: image)
                        .renderingMode(item.usesTemplateIcon ? .template : .original)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(.primary)
                }
                else { Image(systemName: item.fallbackSymbolName).resizable().scaledToFit().padding(4).opacity(0.75) }
            }
            .frame(width: 26, height: 20)
            .frame(width: touchSized ? 44 : 36, height: touchSized ? 44 : 36)
            .contentShape(Rectangle())
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.primary.opacity(isHovering ? 0.085 : 0))
            }
        }
        .buttonStyle(.plain)
        .overlay { RightClickCaptureView(action: rightAction) }
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .onHover { hovering in
            isHovering = hovering
        }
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
        guard let event = NSApp.currentEvent,
              event.type == .rightMouseDown || event.type == .rightMouseUp else { return nil }
        return self
    }

    override func rightMouseDown(with event: NSEvent) { action?() }
}
