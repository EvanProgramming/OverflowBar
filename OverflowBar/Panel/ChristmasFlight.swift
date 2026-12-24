import SwiftUI

/// The row is the launch point, even when it sits at the edge of a secondary display.
struct ChristmasFlight: View {
    let row: CGRect
    let destination: CGPoint
    @State private var start = Date.now

    var body: some View {
        TimelineView(.animation) { clock in
            ChristmasFlightFrame(row: row, destination: destination, elapsed: clock.date.timeIntervalSince(start))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct ChristmasFlightFrame: View {
    let row: CGRect
    let destination: CGPoint
    let elapsed: Double

    private let gold = Color(red: 1, green: 0.78, blue: 0.25)
    private let red = Color(red: 0.88, green: 0.11, blue: 0.12)
    private let teal = Color(red: 0, green: 0.57, blue: 0.46)

    var body: some View {
        Canvas { context, size in
            for i in 0...18 {
                let hero = i == 18
                let seed = Double(i)
                let delay = hero ? 0.42 : 0.13 + Double(i % 5) * 0.05
                let duration = hero ? 0.99 : 1.22
                let t = min(1, (elapsed - delay) / duration)
                guard t > 0 else { continue }
                let angle = seed * 2.4
                let origin = CGPoint(x: row.midX + (hero ? 0 : sin(angle) * row.width * 0.41),
                                     y: row.maxY - 8)
                // Cross the screen in an arc, with each ornament spiralling into the parcel.
                func position(_ p: Double) -> CGPoint {
                    let ease = p * p * (3 - 2 * p)
                    let fan = sin(p * .pi) * (hero ? 0 : 104 + 23 * Double(i % 4))
                    let x = origin.x + (destination.x - origin.x) * ease + fan * cos(angle + p * 2.6)
                    let y = origin.y + (destination.y - origin.y) * p
                        + sin(.pi * p) * 28 + fan * 0.53 * sin(angle + p * 2.6)
                    return CGPoint(x: min(size.width - 12, max(12, x)), y: y)
                }

                for j in 1...8 {
                    let progress = t - Double(j) * 0.013
                    guard progress > 0 else { continue }
                    let p = position(progress)
                    let r = (1 - Double(j) / 9) * (hero ? 4 : 2)
                    context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)),
                                 with: .color((j.isMultiple(of: 2) ? gold : .white).opacity(0.82 * (1 - pow(t, 12)))))
                }
                let p = position(t)
                var sprite = context
                sprite.translateBy(x: p.x, y: p.y)
                let grow = min(t * 6, 1)
                let scale = hero ? grow * (1.05 + 1.85 * t) : grow * (0.68 + 0.17 * Double(i % 4))
                sprite.scaleBy(x: scale, y: scale)
                sprite.opacity = hero ? 1 : min(1, (1 - t) * 5)
                sprite.rotate(by: .radians(hero ? 0.42 * sin(t * .pi * 3) : angle + t * 5))
                drawDecoration(hero ? 0 : i % 6, in: sprite)
            }
        }
    }

    private func drawDecoration(_ kind: Int, in context: GraphicsContext) {
        var c = context
        c.addFilter(.shadow(color: .black.opacity(0.22), radius: 1.6, y: 2))
        switch kind {
        case 0, 5:
            let wrapping = kind == 0 ? red : teal
            let ribbon = kind == 0 ? gold : .white
            let box = Path(roundedRect: CGRect(x: -11, y: -6, width: 22, height: 17), cornerRadius: 2)
            c.fill(box, with: .color(wrapping))
            c.fill(Path(CGRect(x: 1, y: -6, width: 9, height: 17)), with: .color(.black.opacity(0.12)))
            let lid = Path(roundedRect: CGRect(x: -12, y: -8, width: 24, height: 5), cornerRadius: 1)
            c.fill(lid, with: .color(wrapping))
            c.fill(Path(CGRect(x: -2, y: -8, width: 4, height: 19)), with: .color(ribbon))
            for side: CGFloat in [-1, 1] {
                var bow = Path()
                bow.move(to: CGPoint(x: 0, y: -8))
                bow.addCurve(to: CGPoint(x: 0, y: -8), control1: CGPoint(x: 13 * side, y: -8),
                             control2: CGPoint(x: 5 * side, y: -20))
                c.stroke(bow, with: .color(ribbon), lineWidth: 2)
            }
        case 1, 4:
            let ball = Path(ellipseIn: CGRect(x: -10, y: -9, width: 20, height: 20))
            c.fill(Path(CGRect(x: -3, y: -12, width: 6, height: 4)), with: .color(gold))
            c.fill(ball, with: .radialGradient(Gradient(colors: [.white, kind == 1 ? red : teal, .black]),
                                             center: CGPoint(x: -4, y: -4), startRadius: 0, endRadius: 20))
            var stripe = Path()
            stripe.move(to: CGPoint(x: -9, y: 1))
            stripe.addQuadCurve(to: CGPoint(x: 9, y: 1), control: CGPoint(x: 0, y: 7))
            c.stroke(stripe, with: .color(gold), lineWidth: 2)
        case 2:
            var star = Path()
            for i in 0..<10 {
                let angle = Double(i) * .pi / 5
                let radius = i.isMultiple(of: 2) ? 12.0 : 6.0
                let point = CGPoint(x: sin(angle) * radius, y: -cos(angle) * radius)
                if i == 0 { star.move(to: point) } else { star.addLine(to: point) }
            }
            star.closeSubpath()
            c.fill(star, with: .linearGradient(Gradient(colors: [.white, gold, .orange]),
                                               startPoint: CGPoint(x: -5, y: -10), endPoint: CGPoint(x: 3, y: 10)))
        default:
            var spoke = Path()
            spoke.move(to: .zero)
            spoke.addLine(to: CGPoint(x: 0, y: -11))
            spoke.move(to: CGPoint(x: -4, y: -9))
            spoke.addLine(to: CGPoint(x: 0, y: -6))
            spoke.addLine(to: CGPoint(x: 4, y: -9))
            for _ in 0..<6 {
                c.stroke(spoke, with: .color(.white), style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
                c.rotate(by: .degrees(60))
            }
        }
    }
}
