import SwiftUI

/// Keep the lights in the glass margins so even a single icon keeps its full hit area.
struct ChristmasTrim: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.menuBarMaterial) private var material
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var illuminated = false

    var body: some View {
        let evergreen = Color(red: 0.01, green: 0.25, blue: 0.21)
        let frost = Color(red: 0.83, green: 0.97, blue: 0.91)
        let gold = Color(red: 1, green: 0.8, blue: 0.34)
        let ruby = Color(red: 0.97, green: 0.15, blue: 0.19)
        let colors = scheme == .dark ? [evergreen, Color(red: 0.01, green: 0.09, blue: 0.12), evergreen]
                                    : [frost, Color(red: 1, green: 0.98, blue: 0.87), frost]
        LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
            .opacity(material.isOpaque ? 1 : 0.86)
            .overlay {
                Canvas { context, size in
                    let width = size.width
                    let wire = scheme == .dark ? gold : evergreen
                    let lights = [ruby, gold, Color.mint, gold]
                    let count = max(1, Int((width - 32) / 15))
                    var string = Path()
                    for i in 0...count {
                        let fraction = CGFloat(i) / CGFloat(count)
                        let x = 16 + fraction * (width - 32)
                        let y: CGFloat = i.isMultiple(of: 2) ? 1.5 : 3.5
                        let point = CGPoint(x: x, y: y)
                        if i == 0 { string.move(to: point) } else { string.addLine(to: point) }
                    }
                    context.stroke(string, with: .color(wire.opacity(0.8)), lineWidth: 0.8)
                    for i in 0...count {
                        let x = 16 + CGFloat(i) / CGFloat(count) * (width - 32)
                        let y: CGFloat = i.isMultiple(of: 2) ? 2.5 : 4.5
                        let bulb = lights[i % lights.count]
                        let glow = Path(ellipseIn: CGRect(x: x - 8, y: y - 8, width: 16, height: 16))
                        context.fill(glow, with: .radialGradient(Gradient(colors: [bulb.opacity(0.7), .clear]),
                                                                center: CGPoint(x: x, y: y), startRadius: 0, endRadius: 8))
                        context.fill(Path(ellipseIn: CGRect(x: x - 1.85, y: y - 2, width: 3.7, height: 4.5)),
                                     with: .color(bulb))
                    }
                    for side in [false, true] {
                        var end = context
                        if side { end.translateBy(x: width, y: 0); end.scaleBy(x: -1, y: 1) }
                        end.translateBy(x: 6, y: size.height / 2)
                        for angle in [-26.0, 26.0] {
                            var leaf = end
                            leaf.rotate(by: .degrees(angle))
                            leaf.fill(Path(ellipseIn: CGRect(x: -1, y: -12, width: 4, height: 12)),
                                      with: .color(scheme == .dark ? .mint : evergreen))
                        }
                        for p in [CGPoint(x: 0, y: 0), CGPoint(x: 4, y: 2), CGPoint(x: 1, y: 5)] {
                            end.fill(Path(ellipseIn: CGRect(x: p.x - 2.3, y: p.y - 2.3, width: 4.6, height: 4.6)),
                                     with: .color(ruby))
                        }
                    }
                }
                .opacity(illuminated || reduceMotion ? 1 : 0)
                .onAppear { withAnimation(reduceMotion ? nil : .easeIn(duration: 0.38)) { illuminated = true } }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
