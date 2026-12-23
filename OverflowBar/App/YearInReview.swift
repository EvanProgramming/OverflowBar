import SwiftUI

struct ReviewStory {
    enum Page { case highlights, favorites, thanks }

    struct FavoriteApp: Identifiable {
        let id: String
        let url: URL
        let opens: Int
    }

    let activity: YearActivity
    let endDate: Date
    let apps: [FavoriteApp]
    var pages: [Page] { apps.isEmpty ? [.highlights, .thanks] : [.highlights, .favorites, .thanks] }

    init(activity: YearActivity, asOf date: Date, resolveApp: (String) -> URL?) {
        self.activity = activity
        let calendar = Calendar(identifier: .gregorian)
        let december = DateComponents(year: activity.year, month: 12, day: 31)
        endDate = min(calendar.startOfDay(for: date), calendar.date(from: december)!)
        var favorites: [FavoriteApp] = []
        for favorite in activity.rankedApps {
            guard let url = resolveApp(favorite.id) else { continue }
            favorites.append(FavoriteApp(id: favorite.id, url: url, opens: favorite.opens))
            if favorites.count == 3 { break }
        }
        apps = favorites
    }

    var dateRange: String {
        let formatter = DateIntervalFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: activity.firstDate, to: endDate)
    }

    func busiestMonthName(locale: Locale = .current) -> String? {
        guard let month = activity.busiestMonth else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        return calendar.standaloneMonthSymbols[month - 1]
    }
}

@MainActor
final class YearReviewWindow: NSWindowController {
    init(usage: UsageStore, activity: YearActivity, date: Date) {
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 480, height: 406),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init(window: window)
        window.title = "Year in Review"
        window.isReleasedWhenClosed = false
        let story = ReviewStory(activity: activity, asOf: date) {
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)
        }
        let view = ReviewView(story: story, usage: usage) { [weak window] in window?.close() }
        window.contentView = NSHostingView(rootView: view)
        window.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
}

struct ReviewView: View {
    let story: ReviewStory
    @ObservedObject var usage: UsageStore
    let close: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0
    @State private var linkFailed = false

    private var activity: YearActivity { story.activity }
    private var last: Bool { index == story.pages.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                switch story.pages[index] {
                case .highlights: highlights
                case .favorites: favorites
                case .thanks: thanks
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .id(index)
            .transition(.opacity)
            Divider()
            HStack {
                Button("Back") { move(-1) }
                    .disabled(index == 0).opacity(index == 0 ? 0 : 1)
                    .accessibilityHidden(index == 0)
                Spacer()
                VStack(spacing: 3) {
                    Text(story.dateRange).font(.callout)
                    Text("\(index + 1) of \(story.pages.count)").font(.caption).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                Spacer()
                Button(last ? "Done" : "Next") {
                    if last { close() } else { move(1) }
                }
                .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
            .padding(.horizontal, 18)
            .frame(height: 62)
        }
        .frame(width: 480, height: 406)
        .background(Color(nsColor: .windowBackgroundColor))
        .onExitCommand(perform: close)
        .onMoveCommand { direction in
            if direction == .left { move(-1) }
            if direction == .right { move(1) }
        }
        .onChange(of: usage.countFavorites) { _, enabled in if !enabled { close() } }
        .onChange(of: usage.years[activity.year] == nil) { _, missing in if missing { close() } }
    }

    private func move(_ step: Int) {
        guard story.pages.indices.contains(index + step) else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { index += step }
    }

    private var highlights: some View {
        VStack(spacing: 0) {
            VStack(spacing: 4) {
                Text("Your \(String(activity.year)) with OverflowBar").font(.headline)
                Text(activity.activeDays == 1 ? "1 day" : "\(activity.activeDays) days")
                    .font(.system(size: 62, weight: .bold, design: .rounded))
                Text("with your second row").font(.body)
            }
            .foregroundStyle(.white)
            .padding(.bottom, 42)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { ReviewLandscape() }
            .accessibilityElement(children: .combine)
            HStack(spacing: 0) {
                metric(activity.opens.formatted(), activity.opens == 1 ? "Icon open" : "Icon opens")
                if activity.activeDays > 1 {
                    Divider().frame(height: 38)
                    metric(activity.longestStreak == 1 ? "1 day" : "\(activity.longestStreak) days", "Longest streak")
                }
                if let month = activity.busiestMonth, let name = story.busiestMonthName() {
                    Divider().frame(height: 38)
                    let count = activity.monthlyOpens[month - 1]
                    metric(name, count == 1 ? "Busiest month · 1 open" : "Busiest month · \(count.formatted()) opens")
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 92)
        }
    }

    private func metric(_ value: String, _ caption: String) -> some View {
        VStack(spacing: 5) {
            Text(value).font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.75)
            Text(caption).font(.callout).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(caption), \(value)")
    }

    private var favorites: some View {
        VStack(spacing: 20) {
            Text("Your favorite apps").font(.title.bold()).accessibilityAddTraits(.isHeader)
            ForEach(story.apps) { app in
                let name = FileManager.default.displayName(atPath: app.url.path)
                HStack(spacing: 12) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path))
                        .resizable().frame(width: 44, height: 44).accessibilityHidden(true)
                    Text(name).font(.title3.weight(.medium)).lineLimit(1)
                    Spacer()
                    Text(app.opens == 1 ? "1 open" : "\(app.opens.formatted()) opens")
                        .monospacedDigit().foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 48)
    }

    private var thanks: some View {
        VStack(spacing: 14) {
            Image(systemName: "star.fill").font(.system(size: 72)).foregroundStyle(.yellow.gradient)
                .accessibilityHidden(true)
            Text("Thanks for using OverflowBar.").font(.title.bold()).accessibilityAddTraits(.isHeader)
            Text("If it made your menu bar easier to use, a star on GitHub helps others find it.")
                .foregroundStyle(.secondary).frame(width: 310).multilineTextAlignment(.center)
            Button {
                linkFailed = !usage.openGitHub { NSWorkspace.shared.open($0) }
            } label: {
                Label("Star on GitHub", systemImage: "star")
            }
            .buttonStyle(InvitationButtonStyle())
            if linkFailed { Text("Couldn’t open GitHub. Please try again.").font(.callout) }
        }
    }
}

struct InvitationButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color(red: 0.03, green: 0.36, blue: 0.79), in: Capsule())
            .brightness(configuration.isPressed ? -0.1 : 0)
            .contentShape(Capsule())
    }
}

private struct ReviewLandscape: View {
    var body: some View {
        LinearGradient(colors: [Color(red: 0.07, green: 0.12, blue: 0.37),
                                Color(red: 0.2, green: 0.30, blue: 0.68),
                                Color(red: 0.64, green: 0.61, blue: 0.88)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                RadialGradient(colors: [.orange.opacity(0.95), .pink.opacity(0.32), .clear],
                               center: .init(x: 0.84, y: 0.77), startRadius: 15, endRadius: 125)
            }
            .overlay {
                Canvas { context, size in
                    let w = size.width, h = size.height
                    context.fill(Path(ellipseIn: CGRect(x: 0.84*w-20, y: 0.77*h-20, width: 40, height: 40)),
                                 with: .color(Color(red: 1, green: 0.93, blue: 0.7)))
                    for layer in 0..<3 {
                        let level = CGFloat(layer)
                        var hill = Path()
                        hill.move(to: CGPoint(x: 0, y: h))
                        for x in stride(from: 0.0, through: w, by: 1.0) {
                            let y = h * (0.78 + level * 0.07 + 0.06 * sin(x / w * 6 - 1.9 + level))
                            hill.addLine(to: CGPoint(x: x, y: y))
                        }
                        hill.addLine(to: CGPoint(x: w, y: h))
                        hill.closeSubpath()
                        context.fill(hill, with: .color(Color(hue: 0.63, saturation: 0.57 + level * 0.12,
                                                              brightness: 0.84 - level * 0.16)))
                    }
                }
                .accessibilityHidden(true)
            }
            .overlay(alignment: .topLeading) {
                Image(systemName: "sparkles").font(.title2).foregroundStyle(.white)
                    .padding(36).accessibilityHidden(true)
            }
    }
}
