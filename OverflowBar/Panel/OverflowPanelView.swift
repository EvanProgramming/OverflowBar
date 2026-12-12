import SwiftUI

@MainActor
final class OverflowPanelPresentationState: ObservableObject {
    @Published var isPresented = false
}

struct OverflowPanelView: View {
    @ObservedObject var store: MenuBarItemStore
    @ObservedObject var presentation: OverflowPanelPresentationState
    let showSettings: () -> Void
    let onClose: () -> Void
    let onActivate: (MenuBarItem) -> Void
    let onRightActivate: (MenuBarItem) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let preferredHeight: CGFloat = 46

    static let itemSlotWidth: CGFloat = 40

    var body: some View {
        ZStack(alignment: .top) {
            if presentation.isPresented {
                adaptiveSurface
                    .transition(panelTransition)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(panelAnimation, value: presentation.isPresented)
    }

    @ViewBuilder
    private var adaptiveSurface: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: 10) {
                panelContent
                    .glassEffect(.regular, in: Capsule())
                    .glassEffectTransition(.materialize)
            }
            .padding(3)
        } else {
            legacySurface
        }
    }

    private var legacySurface: some View {
        panelContent
            .background(.ultraThinMaterial, in: Capsule())
            .overlay {
                Capsule()
                    .stroke(.white.opacity(0.16), lineWidth: 0.5)
            }
            .padding(3)
    }

    private var panelContent: some View {
        HStack(spacing: 4) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    if store.overflowItems.isEmpty {
                        Text("Choose icons in Menu Bar Settings to see them here.")
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 12)
                    }
                    ForEach(store.overflowItems) { item in
                        OverflowItemView(item: item, touchSized: store.usesAppHiding, action: { onActivate(item) }, rightAction: { onRightActivate(item) })
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
            }
            .scrollBounceBehavior(.basedOnSize)
            if store.usesAppHiding {
                panelButton("Settings", symbol: "gearshape", action: showSettings)
                panelButton("Close", symbol: "xmark", action: onClose)
                    .padding(.trailing, 6)
            }
        }
        .frame(height: store.usesAppHiding ? 56 : Self.preferredHeight - 6)
        .help(store.lastActivationError ?? store.layoutOperationMessage ?? "Select an icon to open its menu")
    }

    private func panelButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .help(title)
    }

    private var panelTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .opacity
                .combined(with: .scale(scale: 0.88, anchor: .top))
                .combined(with: .offset(y: -7)),
            removal: .opacity
                .combined(with: .scale(scale: 0.96, anchor: .top))
                .combined(with: .offset(y: -3))
        )
    }

    private var panelAnimation: Animation {
        reduceMotion
            ? .easeOut(duration: 0.12)
            : .spring(response: 0.3, dampingFraction: 0.82, blendDuration: 0.08)
    }
}
