import SwiftUI
import Carbon

enum OverflowPanelControl: Hashable {
    case item(String), layout, settings, close

    static func ordered(itemIDs: [String], includesClose: Bool) -> [Self] {
        itemIDs.map(Self.item) + [.layout, .settings] + (includesClose ? [.close] : [])
    }
}

@MainActor
final class OverflowPanelPresentationState: ObservableObject {
    @Published var isPresented = false
    @Published var keyboardSelection: OverflowPanelControl?
    @Published var feedback: String?

    // A plain SwiftUI button need not become first responder on macOS. Keep the
    // shelf's own choice so arrow navigation also works with Keyboard Navigation off.
    func handleKey(_ event: NSEvent, controls: [OverflowPanelControl], rightToLeft: Bool,
                   activate: (OverflowPanelControl, CGMouseButton) -> Void) -> Bool {
        guard event.type == .keyDown, let keyboardSelection, !controls.isEmpty,
              event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return false }
        let shifted = event.modifierFlags.contains(.shift)
        let current = controls.firstIndex(of: keyboardSelection) ?? 0
        switch Int(event.keyCode) {
        case kVK_LeftArrow, kVK_RightArrow:
            guard !shifted else { return false }
            let forwards = (Int(event.keyCode) == kVK_RightArrow) != rightToLeft
            self.keyboardSelection = controls[min(max(current + (forwards ? 1 : -1), 0), controls.count - 1)]
        case kVK_Tab:
            let next = current + (shifted ? -1 : 1)
            self.keyboardSelection = controls[(next + controls.count) % controls.count]
        case kVK_Return, kVK_ANSI_KeypadEnter, kVK_Space:
            guard !shifted || Int(event.keyCode) != kVK_Space else { return false }
            if shifted {
                guard case .item = controls[current] else { return false }
            }
            if !event.isARepeat { activate(controls[current], shifted ? .right : .left) }
        default:
            return false
        }
        return true
    }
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
    @FocusState private var nativeFocus: OverflowPanelControl?

    private var items: [MenuBarItem] { store.overflowItems }
    private var layout: OverflowPanelLayout {
        .init(itemCount: items.count, touchSized: store.usesAppHiding, hasFeedback: presentation.feedback != nil)
    }
    private var controls: [OverflowPanelControl] {
        OverflowPanelControl.ordered(itemIDs: items.map(\.id), includesClose: store.usesAppHiding)
    }

    var body: some View {
        ZStack(alignment: .top) {
            if presentation.isPresented {
                surface
                    .padding(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { onResize($0) }
                    .transition(reduceMotion ? .identity : .opacity)
                    .onAppear { nativeFocus = presentation.keyboardSelection }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: presentation.keyboardSelection) { _, selected in nativeFocus = selected }
        .onChange(of: controls) { _, controls in
            if let selection = presentation.keyboardSelection, !controls.contains(selection) {
                presentation.keyboardSelection = controls.first
            }
        }
        .onChange(of: layout) { _, _ in onResize(nil) }
    }

    @ViewBuilder private func focusRing(_ control: OverflowPanelControl) -> some View {
        if presentation.keyboardSelection == control {
            RoundedRectangle(cornerRadius: 7)
                .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2)
                .padding(1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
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
                    .focused($nativeFocus, equals: .layout)
                    .focusEffectDisabled()
                    .overlay { focusRing(.layout) }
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
    }

    private var iconRail: some View {
        ScrollViewReader { scroller in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(items) { item in
                        OverflowItemView(item: item, touchSized: store.usesAppHiding,
                                         action: { onActivate(item, .left) },
                                         rightAction: { onActivate(item, .right) })
                            .focused($nativeFocus, equals: .item(item.id))
                            .focusEffectDisabled()
                            .overlay { focusRing(.item(item.id)) }
                            .id(item.id)
                    }
                }
                .padding(.vertical, 3)
            }
            .scrollBounceBehavior(.basedOnSize)
            .onChange(of: presentation.keyboardSelection) { _, control in
                if case let .item(id) = control { scroller.scrollTo(id) }
            }
        }
    }

    private func accessory(_ title: String, symbol: String, control: OverflowPanelControl, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .frame(width: layout.slot, height: layout.slot)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .focused($nativeFocus, equals: control)
        .focusEffectDisabled()
        .overlay { focusRing(control) }
        .accessibilityLabel(title)
        .help(title)
    }
}
