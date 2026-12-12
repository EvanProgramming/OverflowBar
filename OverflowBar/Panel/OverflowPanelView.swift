import SwiftUI

@MainActor
final class OverflowPanelPresentationState: ObservableObject {
    @Published var isPresented = false
    @Published var wantsKeyboardFocus = false
    @Published var feedback: String?
}

struct OverflowPanelLayout: Equatable {
    let itemCount: Int
    let touchSized: Bool
    let hasFeedback: Bool

    var slot: CGFloat { touchSized ? 44 : 36 }
    var rowHeight: CGFloat { slot + 12 }

    func width(available: CGFloat) -> CGFloat {
        let accessories = touchSized ? 3 : 2
        let rail = itemCount == 0 ? (touchSized ? 322.0 : 262.0)
            : CGFloat(itemCount + accessories) * slot + 27
        return min(max(1, available - 16), 720, max(rail, hasFeedback ? 340 : 0))
    }
}

struct OverflowPanelView: View {
    @ObservedObject var store: MenuBarItemStore
    @ObservedObject var presentation: OverflowPanelPresentationState
    let showLayout: () -> Void
    let showSettings: () -> Void
    let onClose: () -> Void
    let onActivate: (MenuBarItem, CGMouseButton) -> Void
    let onResize: (CGFloat?) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.layoutDirection) private var direction
    @FocusState private var focus: Control?

    private enum Control: Hashable {
        case item(String), layout, settings, close
    }

    private var items: [MenuBarItem] { store.overflowItems }
    private var layout: OverflowPanelLayout {
        .init(itemCount: items.count, touchSized: store.usesAppHiding, hasFeedback: presentation.feedback != nil)
    }
    private var controls: [Control] {
        items.map { .item($0.id) } + [.layout, .settings] + (store.usesAppHiding ? [.close] : [])
    }

    var body: some View {
        ZStack(alignment: .top) {
            if presentation.isPresented {
                surface
                    .padding(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { onResize($0) }
                    .transition(reduceMotion ? .identity : .opacity)
                    .onAppear { focusFirstIfNeeded() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: presentation.wantsKeyboardFocus) { _, _ in focusFirstIfNeeded() }
        .onChange(of: layout) { _, _ in
            onResize(nil)
            if let focus, !controls.contains(focus) { focusFirstIfNeeded() }
        }
    }

    private func focusFirstIfNeeded() {
        guard presentation.isPresented, presentation.wantsKeyboardFocus else { return }
        focus = controls.first
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 15, style: .continuous) }

    @ViewBuilder private var surface: some View {
        if reduceTransparency || contrast == .increased {
            content.background(Color(nsColor: .windowBackgroundColor), in: shape)
                .overlay { shape.strokeBorder(Color(nsColor: .labelColor).opacity(contrast == .increased ? 0.7 : 0.25)) }
        } else if #available(macOS 26, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content.background(.regularMaterial, in: shape)
                .overlay { shape.strokeBorder(Color(nsColor: .separatorColor)) }
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                if items.isEmpty {
                    Text("Second row")
                        .font(.headline)
                        .padding(.trailing, 10)
                    Button(action: showLayout) {
                        Label(store.usesAppHiding ? "Choose Apps…" : "Choose Icons…", systemImage: "plus")
                            .font(.body.weight(.medium))
                            .frame(minHeight: layout.slot)
                    }
                    .buttonStyle(.borderless)
                    .focused($focus, equals: .layout)
                    .accessibilityHint(store.usesAppHiding ? "Choose apps for your second row" : "Choose menu bar icons for your second row")
                    Spacer(minLength: 2)
                } else {
                    iconRail
                }
                Divider().frame(height: 17).padding(.horizontal, 4)
                if !items.isEmpty {
                    accessory("Edit Layout…", symbol: "slider.horizontal.3", control: .layout, action: showLayout)
                }
                accessory("Settings…", symbol: "gearshape", control: .settings, action: showSettings)
                    .keyboardShortcut(",", modifiers: .command)
                if store.usesAppHiding {
                    accessory("Close", symbol: "xmark", control: .close, action: onClose)
                }
            }
            .padding(.leading, items.isEmpty ? 13 : 5)
            .padding(.trailing, 5)
            .frame(height: layout.rowHeight - 4)

            if let feedback = presentation.feedback {
                Divider()
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "exclamationmark.circle").accessibilityHidden(true)
                    Text(feedback).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .font(.callout)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .accessibilityElement(children: .combine)
            }
        }
        .onMoveCommand { moveFocus($0) }
        .onKeyPress(keys: [.return], phases: .down) { press in
            guard let focus, press.modifiers.subtracting(.shift).isEmpty else { return .ignored }
            switch focus {
            case .item(let id):
                guard let item = items.first(where: { $0.id == id }) else { return .ignored }
                onActivate(item, press.modifiers.contains(.shift) ? .right : .left)
            case .layout: showLayout()
            case .settings: showSettings()
            case .close: onClose()
            }
            return .handled
        }
    }

    private var iconRail: some View {
        ScrollViewReader { scroller in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(items) { item in
                        OverflowItemView(item: item, touchSized: store.usesAppHiding,
                                         action: { onActivate(item, .left) },
                                         rightAction: { onActivate(item, .right) })
                            .focused($focus, equals: .item(item.id))
                            .id(item.id)
                    }
                }
                .padding(.vertical, 3)
            }
            .scrollBounceBehavior(.basedOnSize)
            .onChange(of: focus) { _, control in
                if case let .item(id) = control { scroller.scrollTo(id) }
            }
        }
    }

    private func moveFocus(_ movement: MoveCommandDirection) {
        guard movement == .left || movement == .right else { return }
        let advances = (movement == .right) == (direction == .leftToRight)
        let next = (focus.flatMap { controls.firstIndex(of: $0) } ?? (advances ? -1 : controls.count)) + (advances ? 1 : -1)
        if controls.indices.contains(next) { focus = controls[next] }
    }

    private func accessory(_ title: String, symbol: String, control: Control, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .frame(width: layout.slot, height: layout.slot)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .focused($focus, equals: control)
        .accessibilityLabel(title)
        .help(title)
    }
}
