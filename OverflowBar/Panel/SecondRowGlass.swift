import SwiftUI

/// Keep the actual row, the setup example, and both editor lanes in sync.
struct MenuBarMaterial {
    let reduceTransparency: Bool
    let contrast: ColorSchemeContrast

    var isOpaque: Bool { reduceTransparency || contrast == .increased }

    @available(macOS 26, *)
    func rowGlass(inFloatingPanel: Bool, reduceMotion: Bool) -> Glass? {
        guard !isOpaque else { return nil }
        // Real panels need adaptive contrast over arbitrary apps. The sample
        // desktop provides its own darkened backdrop for the clear variant.
        if inFloatingPanel { return .regular }
        return reduceMotion ? .clear : .clear.interactive()
    }

    var menuBarFill: AnyShapeStyle {
        isOpaque ? AnyShapeStyle(Color(nsColor: .windowBackgroundColor)) : AnyShapeStyle(.thinMaterial)
    }

    var fallbackRowFill: AnyShapeStyle {
        isOpaque ? AnyShapeStyle(Color(nsColor: .windowBackgroundColor)) : AnyShapeStyle(.ultraThinMaterial)
    }
}

extension EnvironmentValues {
    var menuBarMaterial: MenuBarMaterial {
        MenuBarMaterial(reduceTransparency: accessibilityReduceTransparency, contrast: colorSchemeContrast)
    }
}

/// The full-width menu bar in both desktop previews.
struct PreviewMenuBar: ViewModifier {
    @Environment(\.menuBarMaterial) private var material

    func body(content: Content) -> some View {
        if #available(macOS 26, *), !material.isOpaque {
            content
                .foregroundStyle(.white)
                .background {
                    // The menu bar runs off the edges of the sample desktop.
                    // Keep the raised glass rim outside the strip.
                    Color.clear
                        .glassEffect(.clear, in: Rectangle())
                        .padding(-16)
                        .clipped()
                        .allowsHitTesting(false)
                }
        } else {
            content.background(material.menuBarFill)
        }
    }
}

/// The same material and reveal are used by the status panel and the setup demonstration.
struct SecondRowGlass<Content: View>: View {
    var isPresented: Bool
    var expanded = false
    var inFloatingPanel = false
    @ViewBuilder var content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.menuBarMaterial) private var material

    var body: some View {
        if expanded {
            surface(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        } else {
            surface(in: Capsule())
        }
    }

    @ViewBuilder private func surface(in shape: some InsettableShape) -> some View {
        let row = ZStack(alignment: .top) {
            if #available(macOS 26, *),
               let glass = material.rowGlass(inFloatingPanel: inFloatingPanel, reduceMotion: reduceMotion) {
                GlassEffectContainer {
                    if isPresented {
                        renderedContent
                            .glassEffect(glass, in: shape)
                            .glassEffectTransition(.materialize)
                            .transition(transition)
                    }
                }
            } else if isPresented {
                content()
                    .background(material.fallbackRowFill, in: shape)
                    .overlay {
                        shape.strokeBorder(.primary.opacity(material.contrast == .increased ? 0.8 : 0.18))
                            .allowsHitTesting(false)
                    }
                    .transition(transition)
            }
        }
        // The NSPanel casts its own shadow beyond the window frame. Letting the
        // material draw a second one inside the frame leaves rectangular edges.
        if inFloatingPanel { row.clipShape(shape) } else { row }
    }

    @ViewBuilder private var renderedContent: some View {
        if inFloatingPanel {
            content()
        } else {
            content().foregroundStyle(.white)
        }
    }

    private var transition: AnyTransition {
        guard !reduceMotion else { return .identity }
        return .asymmetric(
            insertion: .opacity.combined(with: .scale(scale: 0.87, anchor: .top)),
            removal: .opacity.combined(with: .scale(scale: 0.96, anchor: .top))
        )
    }
}

/// A single glass surface carries the buttons. The pointer only highlights its current target.
struct SecondRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Highlight(configuration: configuration)
    }

    private struct Highlight: View {
        let configuration: ButtonStyle.Configuration
        @State private var hovering = false
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            configuration.label
                .background {
                    Capsule().fill(.primary.opacity(configuration.isPressed ? 0.20 : hovering ? 0.11 : 0))
                        .padding(1)
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: hovering)
                .onHover { hovering = $0 }
        }
    }
}
