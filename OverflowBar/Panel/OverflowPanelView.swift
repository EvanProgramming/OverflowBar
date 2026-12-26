import SwiftUI
import Carbon

enum OverflowPanelControl: Hashable {
    case item(String), layout, settings, close, invitationPrimary, invitationDismiss

    static let showToolsKey = "showSecondRowTools"

    static func ordered(itemIDs: [String], showTools: Bool, includesClose: Bool, hasInvitation: Bool = false) -> [Self] {
        var controls = itemIDs.map(Self.item)
        if itemIDs.isEmpty || showTools { controls.append(.layout) }
        if showTools { controls.append(.settings) }
        if includesClose { controls.append(.close) }
        if hasInvitation { controls += [.invitationPrimary, .invitationDismiss] }
        return controls
    }

    static func fallback(in controls: [Self]) -> Self? {
        if controls.contains(.layout) { return .layout }
        return controls.contains(.close) ? .close : controls.first
    }
}

@MainActor
final class OverflowPanelPresentationState: ObservableObject {
    @Published var isPresented = false
    @Published var christmas = false
    @Published var keyboardSelection: OverflowPanelControl?
    @Published var showsKeyboardFocus = false
    @Published var feedback: String?
    @Published var invitation: UsageInvitation?
    @Published var linkFailed = false
    var expanded: Bool { feedback != nil || invitation != nil }
    var rightToLeft = false

    // A plain SwiftUI button need not become first responder on macOS. Keep the
    // shelf's own choice so arrow navigation also works with Keyboard Navigation off.
    func handleKey(_ event: NSEvent, controls: [OverflowPanelControl], rightToLeft: Bool,
                   activate: (OverflowPanelControl, CGMouseButton) -> Void) -> Bool {
        guard event.type == .keyDown, let keyboardSelection, !controls.isEmpty else { return false }
        if event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command,
           event.charactersIgnoringModifiers == "," {
            if !event.isARepeat { activate(.settings, .left) }
            return true
        }
        guard event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return false }
        let shifted = event.modifierFlags.contains(.shift)
        let current = controls.firstIndex(of: keyboardSelection) ?? 0
        switch Int(event.keyCode) {
        case kVK_LeftArrow, kVK_RightArrow:
            guard !shifted else { return false }
            showsKeyboardFocus = true
            let forwards = (Int(event.keyCode) == kVK_RightArrow) != rightToLeft
            let split = controls.firstIndex(of: .invitationPrimary) ?? controls.count
            let row = current < split ? 0..<split : split..<controls.count
            let next = current + (forwards ? 1 : -1)
            if row.contains(next) { self.keyboardSelection = controls[next] }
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
                self.keyboardSelection = OverflowPanelControl.fallback(in: controls)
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
    var showTools = false

    static func slot(touchSized: Bool) -> CGFloat { touchSized ? 44 : 36 }
    var slot: CGFloat { Self.slot(touchSized: touchSized) }
    static let glassInset: CGFloat = 2
    static let endPadding: CGFloat = 7
    static let dividerWidth: CGFloat = 13
    var rowHeight: CGFloat { slot + 8 + Self.glassInset * 2 }
    var emptyActionTitle: String { touchSized ? String(localized: "Choose Apps…") : String(localized: "Choose Icons…") }

    private var naturalWidth: CGFloat {
        let tools = showTools ? (itemWidths.isEmpty ? 1 : 2) : 0
        let accessories = tools + (touchSized ? 1 : 0)
        let content: CGFloat
        if itemWidths.isEmpty {
            let font = NSFont.preferredFont(forTextStyle: .body)
            let textWidth = (emptyActionTitle as NSString).size(withAttributes: [.font: font]).width
            content = ceil(textWidth) + 14 + 6 + 12
        } else {
            content = itemWidths.reduce(0, +)
        }
        let divider = accessories > 0 ? Self.dividerWidth : 0
        return content + CGFloat(accessories) * slot + 2 * (Self.glassInset + Self.endPadding) + divider
    }

    func width(available: CGFloat) -> CGFloat {
        min(max(1, available - 16), 720, max(naturalWidth, hasFeedback ? 340 : 0))
    }

    func scrolls(at width: CGFloat) -> Bool {
        !itemWidths.isEmpty && naturalWidth > width + 0.5
    }

    @MainActor func scrollbarHeight(at width: CGFloat) -> CGFloat {
        guard scrolls(at: width), NSScroller.preferredScrollerStyle == .legacy else { return 0 }
        return NSScroller.scrollerWidth(for: .small, scrollerStyle: .legacy)
    }
}

extension OverflowPanelLayout {
    @MainActor init(items: [MenuBarItem], touchSized: Bool, hasFeedback: Bool, showTools: Bool = false) {
        self.init(itemWidths: items.map { OverflowItemView.cellWidth(for: $0, slot: Self.slot(touchSized: touchSized)) },
                  touchSized: touchSized, hasFeedback: hasFeedback, showTools: showTools)
    }
}

struct OverflowPanelView: View {
    @ObservedObject var store: MenuBarItemStore
    @ObservedObject var presentation: OverflowPanelPresentationState
    let showLayout: () -> Void
    let showSettings: () -> Void
    let onClose: () -> Void
    let onInvitation: (Bool) -> Void
    let onActivate: (MenuBarItem, CGMouseButton) -> Void
    let onResize: (CGFloat?) -> Void

    @Environment(\.layoutDirection) private var layoutDirection
    @AppStorage(OverflowPanelControl.showToolsKey) private var showTools = false
    @FocusState private var nativeFocus: OverflowPanelControl?

    private var items: [MenuBarItem] { store.overflowItems }
    private var layout: OverflowPanelLayout {
        .init(items: items, touchSized: store.usesAppHiding, hasFeedback: presentation.expanded, showTools: showTools)
    }
    private var controls: [OverflowPanelControl] {
        OverflowPanelControl.ordered(itemIDs: items.map(\.id), showTools: showTools, includesClose: store.usesAppHiding,
                                     hasInvitation: presentation.invitation != nil)
    }

    var body: some View {
        GeometryReader { geometry in
            SecondRowGlass(isPresented: presentation.isPresented,
                           expanded: layout.hasFeedback || layout.scrollbarHeight(at: geometry.size.width) > 0,
                           inFloatingPanel: true) {
                content(width: geometry.size.width)
                    .background {
                        if presentation.christmas { ChristmasTrim() }
                    }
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
                // When only icons remain, let the next key resolve a vanished
                // selection. Return must not open another app in its place.
                let fallback = OverflowPanelControl.fallback(in: controls)
                if case .item = fallback { presentation.showsKeyboardFocus = false }
                else { presentation.keyboardSelection = fallback }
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
                    iconButtons.frame(maxWidth: .infinity, alignment: presentation.invitation == nil ? .leading : .center)
                }
                if showTools || store.usesAppHiding {
                    Divider().frame(width: OverflowPanelLayout.dividerWidth, height: 18)
                }
                if showTools {
                    if !items.isEmpty {
                        accessory("Edit Layout…", symbol: "slider.horizontal.3", control: .layout, action: showLayout)
                    }
                    accessory("Settings…", symbol: "gearshape", control: .settings, action: showSettings)
                }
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
            } else if let invitation = presentation.invitation {
                Divider()
                invitationView(invitation)
            }
        }
    }

    private func invitationView(_ invitation: UsageInvitation) -> some View {
        let isRecap: Bool
        let title: String
        if case .recap(let year) = invitation {
            isRecap = true
            title = "Your \(year) with OverflowBar is ready"
        } else {
            isRecap = false
            title = "Enjoying OverflowBar?"
        }
        return VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().frame(width: 40, height: 40).accessibilityHidden(true)
            Text(title).font(.headline)
            if !isRecap {
                Text(presentation.linkFailed ? "Couldn’t open GitHub. Please try again." :
                     "A star on GitHub helps others find OverflowBar.")
                    .foregroundStyle(.secondary).font(.callout)
            }
            HStack(spacing: 12) {
                Button { onInvitation(true) } label: {
                    Label(isRecap ? "View Recap" : "Star on GitHub", systemImage: isRecap ? "sparkles" : "star")
                }
                .buttonStyle(InvitationButtonStyle())
                .focused($nativeFocus, equals: .invitationPrimary)
                .overlay { focusRing(.invitationPrimary) }
                Button(invitation == .star ? "Maybe Later" : "Dismiss") { onInvitation(false) }
                    .focused($nativeFocus, equals: .invitationDismiss)
                    .overlay { focusRing(.invitationDismiss) }
            }
            .controlSize(.large)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(14)
        .frame(maxWidth: .infinity)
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
