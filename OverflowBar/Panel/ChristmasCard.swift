import SwiftUI

struct ChristmasCard: View {
    static let size = CGSize(width: 460, height: 462)
    let onOpened: () -> Void
    let dismiss: () -> Void
    let replay: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var opened = false

    var body: some View {
        ChristmasPostcard(dismiss: dismiss, replay: replay)
            .scaleEffect(opened || reduceMotion ? 1 : 0.24)
            .opacity(opened || reduceMotion ? 1 : 0)
            .onAppear {
                guard !opened else { return }
                withAnimation(reduceMotion ? nil : .spring(duration: 0.46, bounce: 0),
                              completionCriteria: .logicallyComplete) {
                    opened = true
                } completion: {
                    onOpened()
                }
            }
    }
}

struct ChristmasPostcard: View {
    let dismiss: () -> Void
    let replay: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flurry = Date.distantPast

    private let pine = Color(red: 0.02, green: 0.24, blue: 0.22)
    private let gilt = Color(red: 0.73, green: 0.49, blue: 0.17)

    var body: some View {
        let paper = RoundedRectangle(cornerRadius: 24, style: .continuous)
        VStack(spacing: 0) {
            Image(nsImage: NSImage(named: "ChristmasNight") ?? NSApp.applicationIconImage)
                .resizable()
                .frame(height: ChristmasCard.size.width / 2)
                .overlay {
                    if !reduceMotion {
                        TimelineView(.animation(minimumInterval: 1 / 30)) { time in
                            ChristmasSnow(time: time.date.timeIntervalSinceReferenceDate,
                                          gust: time.date.timeIntervalSince(flurry))
                        }
                        .allowsHitTesting(false)
                    }
                }
                .accessibilityLabel("A fox in a red scarf looks up at the star on a Christmas tree.")
            HStack(spacing: 10) {
                Rectangle().frame(width: 42, height: 0.8)
                Image(nsImage: StatusBarController.controlMark(open: true))
                    .renderingMode(.template)
                Rectangle().frame(width: 42, height: 0.8)
            }
            .foregroundStyle(gilt)
            .accessibilityHidden(true)
            .padding(.top, 21)
            Text("Merry Christmas!")
                .font(.system(size: 39, weight: .semibold, design: .serif).italic())
                .foregroundStyle(Color(red: 0.65, green: 0.12, blue: 0.11))
                .padding(.top, 6)
                .accessibilityAddTraits(.isHeader)
            Text("Thank you for using OverflowBar.\nIt’s a joy to have a little place on your Mac.")
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .foregroundStyle(pine)
                .padding(.top, 7)
            Spacer()
            HStack(spacing: 12) {
                Button(action: replay) {
                    Label("Replay", systemImage: "arrow.counterclockwise")
                        .foregroundStyle(pine)
                        .padding(.horizontal, 19)
                        .frame(height: 36)
                        .background(pine.opacity(0.1), in: Capsule())
                        .contentShape(Capsule())
                }
                .keyboardShortcut("r", modifiers: .command)
                .help("Replay the Christmas delivery")
                Button {
                    if reduceMotion { dismiss() } else { flurry = .now }
                } label: {
                    Label(reduceMotion ? "Close" : "Let it snow", systemImage: reduceMotion ? "checkmark" : "snowflake")
                        .foregroundStyle(.white)
                        .padding(.horizontal, 22)
                        .frame(height: 36)
                        .background(pine, in: Capsule())
                        .contentShape(Capsule())
                }
                .keyboardShortcut(.space, modifiers: [])
            }
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .buttonStyle(.plain)
            .padding(.bottom, 28)
        }
        .frame(width: ChristmasCard.size.width, height: ChristmasCard.size.height)
        .background(LinearGradient(colors: [Color.white, Color(red: 1, green: 0.96, blue: 0.85)],
                                   startPoint: .top, endPoint: .bottom))
        .clipShape(paper)
        .overlay {
            paper.inset(by: 7).strokeBorder(gilt.opacity(0.8), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .overlay(alignment: .topTrailing) {
            Button(action: dismiss) {
                Image(systemName: "xmark").font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white).frame(width: 26, height: 26)
                    .background(Color.black.opacity(0.55), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close Christmas card")
            .keyboardShortcut(.cancelAction)
            .padding(17)
        }
    }
}

/// Stable per-flake positions let a gust accelerate the snowfall without re-randomizing the scene.
private struct ChristmasSnow: View {
    var time: TimeInterval
    var gust: TimeInterval

    var body: some View {
        Canvas { context, size in
            let blowing = gust >= 0 && gust < 3
            let wind = blowing ? pow(sin(.pi * gust / 3), 2) : 0
            for i in 0..<(blowing ? 195 : 55) {
                let seed = Double(i)
                let depth = (seed * 0.618).truncatingRemainder(dividingBy: 1)
                let t = i < 55 ? time : gust
                let speed = i < 55 ? 10 + 18 * depth : 75 + 74 * depth
                let y = (seed * 107 + t * speed).truncatingRemainder(dividingBy: size.height + 6) - 3
                let x = (seed * 173).truncatingRemainder(dividingBy: size.width)
                    + (9 + 35 * wind) * sin(t * 1.5 + seed) + wind * 12
                let r = 0.6 + depth * 1.45
                let alpha = (0.42 + depth * 0.55) * (i < 55 ? 1 : wind)
                context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                             with: .color(.white.opacity(alpha)))
            }
            // The star and baubles in ChristmasNight.jpg use normalized artwork coordinates.
            for (i, point) in [(0.735, 0.165), (0.758, 0.381), (0.695, 0.462), (0.778, 0.544),
                               (0.709, 0.582), (0.683, 0.72), (0.791, 0.633)].enumerated() {
                let pulse = 0.5 + 0.5 * sin(time * 2.8 + Double(i) * 2.3)
                let center = CGPoint(x: point.0 * size.width, y: point.1 * size.height)
                let radius = (i == 0 ? 27.0 : 8.0) * (0.6 + pulse * 0.5 + wind)
                context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                                     width: 2 * radius, height: 2 * radius)),
                             with: .radialGradient(Gradient(colors: [.yellow.opacity(pulse * 0.72), .clear]),
                                                   center: center, startRadius: 0, endRadius: radius))
            }
        }
        .accessibilityHidden(true)
    }
}
