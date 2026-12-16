import SwiftUI

/// A small, self-contained desktop for trying out the menu bar. The ridges follow
/// the same skyline as the OverflowBar project artwork.
struct MenuBarLandscape: View {
    @Environment(\.colorScheme) private var appearance

    var body: some View {
        let night = appearance == .dark
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size)
            let horizon = CGPoint(x: size.width * 0.78, y: size.height * 0.81)
            let sky = night ? [Color(rgb: 0x0a1545), Color(rgb: 0x364d99)] :
                              [Color(rgb: 0x2257c1), Color(rgb: 0x89baff)]
            context.fill(Path(bounds), with: .linearGradient(Gradient(colors: sky), startPoint: .zero,
                                                             endPoint: CGPoint(x: 0, y: size.height)))
            let light = night ? [Color(rgb: 0xffaf96), Color(rgb: 0xa475d4), .clear] :
                                [Color(rgb: 0xffebc9), Color(rgb: 0xffb4af), .clear]
            context.fill(Path(bounds), with: .radialGradient(Gradient(colors: light), center: horizon,
                                                             startRadius: 0, endRadius: size.width * 0.42))
            let radius = min(size.width * 0.037, size.height * 0.13)
            let sun = CGRect(x: horizon.x - radius, y: horizon.y - radius * 1.55,
                             width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: sun), with: .color(Color(rgb: 0xfff2d4)))

            context.scaleBy(x: size.width / 540, y: size.height / 176)
            func ridge(_ start: CGFloat, _ curves: [(CGPoint, CGPoint, CGPoint)], _ shade: UInt, _ glow: UInt) {
                var path = Path()
                path.move(to: .init(x: 0, y: start))
                for (c1, c2, end) in curves { path.addCurve(to: end, control1: c1, control2: c2) }
                path.addLine(to: .init(x: 540, y: 176))
                path.addLine(to: .init(x: 0, y: 176))
                path.closeSubpath()
                context.fill(path, with: .linearGradient(Gradient(colors: [Color(rgb: shade), Color(rgb: glow)]),
                                                        startPoint: .init(x: 65, y: 160), endPoint: .init(x: 445, y: 110)))
            }
            ridge(110, [
                (.init(x: 65, y: 86), .init(x: 140, y: 143), .init(x: 216, y: 125)),
                (.init(x: 302, y: 102), .init(x: 331, y: 116), .init(x: 393, y: 135)),
                (.init(x: 449, y: 152), .init(x: 473, y: 109), .init(x: 540, y: 112))
            ], night ? 0x293475 : 0x596dda, night ? 0x8768ac : 0xdd8eba)
            ridge(122, [
                (.init(x: 112, y: 83), .init(x: 170, y: 162), .init(x: 270, y: 144)),
                (.init(x: 388, y: 119), .init(x: 372, y: 167), .init(x: 481, y: 135)),
                (.init(x: 501, y: 128), .init(x: 520, y: 123), .init(x: 540, y: 124))
            ], night ? 0x14265a : 0x265ee2, night ? 0x46478b : 0x8673d7)
            ridge(123, [
                (.init(x: 92, y: 116), .init(x: 95, y: 169), .init(x: 198, y: 151)),
                (.init(x: 294, y: 133), .init(x: 375, y: 194), .init(x: 459, y: 149)),
                (.init(x: 502, y: 126), .init(x: 513, y: 113), .init(x: 540, y: 109))
            ], night ? 0x09183f : 0x15399e, night ? 0x262d68 : 0x374abe)
            ridge(143, [
                (.init(x: 80, y: 116), .init(x: 143, y: 182), .init(x: 232, y: 164)),
                (.init(x: 353, y: 139), .init(x: 425, y: 206), .init(x: 540, y: 131))
            ], night ? 0x060f29 : 0x0b216e, night ? 0x121e50 : 0x183094)
        }
        .accessibilityHidden(true)
    }
}

private extension Color {
    init(rgb value: UInt) {
        self.init(red: Double(value >> 16) / 255, green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255)
    }
}
