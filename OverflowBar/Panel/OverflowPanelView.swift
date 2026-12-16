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
    @Published var showsKeyboardFocus = false
    @Published var feedback: String?
    var rightToLeft = false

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
            showsKeyboardFocus = true
            let forwards = (Int(event.keyCode) == kVK_RightArrow) != rightToLeft
            self.keyboardSelection = controls[min(max(current + (forwards ? 1 : -1), 0), controls.count - 1)]
        case kVK_Tab:
            showsKeyboardFocus = true
            let next = current + (shifted ? -1 : 1)
            self.keyboardSelection = controls[(next + controls.count) % controls.count]
        case kVK_Return, kVK_ANSI_KeypadEnter, kVK_Space:
            guard !shifted || Int(event.keyCode) != kVK_Space else { return false }
            if shifted {
                guard case .item = controls[current] else { return false }
            }
            showsKeyboardFocus = true
            guard controls.contains(keyboardSelection) else {
                self.keyboardSelection = .layout
                return true
            }
            if !event.isARepeat { activate(keyboardSelection, shifted ? .right : .left) }
        default:
            return false
        }
        return true
    }
}

struct OverflowPanelLayout: Equatable {
    let itemWidths: [CGFloat]
    let touchSized: Bool
    let hasFeedback: Bool

    static func slot(touchSized: Bool) -> CGFloat { touchSized ? 44 : 36 }
    var slot: CGFloat { Self.slot(touchSized: touchSized) }
    static let glassInset: CGFloat = 2
    static let endPadding: CGFloat = 7
    static let dividerWidth: CGFloat = 13
    var rowHeight: CGFloat { slot + 8 + Self.glassInset * 2 }
    var emptyActionTitle: String { touchSized ? String(localized: "Choose Apps…") : String(localized: "Choose Icons…") }

    private var naturalWidth: CGFloat {
        let accessories = (touchSized ? 2 : 1) + (itemWidths.isEmpty ? 0 : 1)
        let content: CGFloat
        if itemWidths.isEmpty {
            let font = NSFont.preferredFont(forTextStyle: .body)
            let textWidth = (emptyActionTitle as NSString).size(withAttributes: [.font: font]).width
            content = ceil(textWidth) + 14 + 6 + 12
        } else {
            content = itemWidths.reduce(0, +)
        }
        return content + CGFloat(accessories) * slot + 2 * (Self.glassInset + Self.endPadding) + Self.dividerWidth
    }

    func width(available: CGFloat) -> CGFloat {
        min(max(1, available - 16), 720, max(naturalWidth, hasFeedback ? 340 : 0))
    }

    func scrolls(at width: CGFloat) -> Bool {
        !itemWidths.isEmpty && naturalWidth > width + 0.5
    }

    func scrollbarHeight(at width: CGFloat) -> CGFloat {
        guard scrolls(at: width), NSScroller.preferredScrollerStyle == .legacy else { return 0 }
        return NSScroller.scrollerWidth(for: .small, scrollerStyle: .legacy)
    }
}

extension OverflowPanelLayout {
    @MainActor init(items: [MenuBarItem], touchSized: Bool, hasFeedback: Bool) {
        self.init(itemWidths: items.map { OverflowItemView.cellWidth(for: $0, slot: Self.slot(touchSized: touchSized)) },
                  touchSized: touchSized, hasFeedback: hasFeedback)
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

    @Environment(\.layoutDirection) private var layoutDirection
    @FocusState private var nativeFocus: OverflowPanelControl?

    private var items: [MenuBarItem] { store.overflowItems }
    private var layout: OverflowPanelLayout {
        .init(items: items, touchSized: store.usesAppHiding, hasFeedback: presentation.feedback != nil)
    }
    private var controls: [OverflowPanelControl] {
        OverflowPanelControl.ordered(itemIDs: items.map(\.id), includesClose: store.usesAppHiding)
    }

    var body: some View {
        GeometryReader { geometry in
            SecondRowGlass(isPresented: presentation.isPresented,
                           expanded: layout.hasFeedback || layout.scrollbarHeight(at: geometry.size.width) > 0,
                           inFloatingPanel: true) {
                content(width: geometry.size.width)
                    .onAppear { updateFocus() }
            }
            .padding(OverflowPanelLayout.glassInset)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { onResize($0) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: layoutDirection, initial: true) { _, direction in
            presentation.rightToLeft = direction == .rightToLeft
        }
        .onChange(of: presentation.keyboardSelection) { updateFocus() }
        .onChange(of: presentation.showsKeyboardFocus) { updateFocus() }
        .onChange(of: controls) { _, controls in
            if let selection = presentation.keyboardSelection, !controls.contains(selection) {
                presentation.keyboardSelection = .layout
            }
        }
        .onChange(of: layout) { _, _ in onResize(nil) }
    }

    private func updateFocus() {
        nativeFocus = presentation.showsKeyboardFocus ? presentation.keyboardSelection : nil
    }

    @ViewBuilder private func focusRing(_ control: OverflowPanelControl) -> some View {
        if presentation.showsKeyboardFocus && presentation.keyboardSelection == control {
            Capsule()
                .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2)
                .padding(1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func content(width: CGFloat) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                if items.isEmpty {
                    Button(action: showLayout) {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 6) {
                                Image(systemName: "plus").frame(width: 14)
                                Text(layout.emptyActionTitle).lineLimit(1)
                            }
                            .fixedSize()
                            Image(systemName: "plus")
                        }
                        .font(.body)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: layout.slot)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SecondRowButtonStyle())
                    .focused($nativeFocus, equals: .layout)
                    .focusEffectDisabled()
                    .overlay { focusRing(.layout) }
                    .accessibilityLabel(layout.emptyActionTitle)
                    .help(layout.emptyActionTitle)
                } else if layout.scrolls(at: width) {
                    scrollingIcons
                } else {
                    iconButtons.frame(maxWidth: .infinity, alignment: .leading)
                }
                Divider().frame(width: OverflowPanelLayout.dividerWidth, height: 18)
                if !items.isEmpty {
                    accessory("Edit Layout…", symbol: "slider.horizontal.3", control: .layout, action: showLayout)
                }
                accessory("Settings…", symbol: "gearshape", control: .settings, action: showSettings)
                    .keyboardShortcut(",", modifiers: .command)
                if store.usesAppHiding {
                    accessory("Close", symbol: "xmark", control: .close, action: onClose)
                }
            }
            .padding(.horizontal, OverflowPanelLayout.endPadding)
            .frame(height: layout.rowHeight - 2 * OverflowPanelLayout.glassInset + layout.scrollbarHeight(at: width))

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

    private var iconButtons: some View {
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
    }

    private var scrollingIcons: some View {
        ScrollViewReader { scroller in
            ScrollView(.horizontal) { iconButtons }
                .controlSize(.small)
                .scrollBounceBehavior(.basedOnSize)
                .onChange(of: presentation.keyboardSelection, initial: true) { _, control in
                    if case let .item(id) = control { scroller.scrollTo(id) }
                }
        }
    }

    private func accessory(_ title: String, symbol: String, control: OverflowPanelControl, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.primary.opacity(0.8))
                .frame(width: layout.slot, height: layout.slot)
                .contentShape(Rectangle())
        }
        .buttonStyle(SecondRowButtonStyle())
        .focused($nativeFocus, equals: control)
        .focusEffectDisabled()
        .overlay { focusRing(control) }
        .accessibilityLabel(title)
        .help(title)
    }
}
