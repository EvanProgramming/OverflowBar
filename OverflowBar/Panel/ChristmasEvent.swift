import AppKit
import SwiftUI

/// Use the local civil dates even when the user prefers a non-Gregorian calendar.
struct ChristmasEvent {
    static let deliveredKey = "christmasCardYear"
    let year: Int

    init?(on date: Date = .now, timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard parts.month == 12, parts.day == 24 || parts.day == 25, let year = parts.year else { return nil }
        self.year = year
    }

    func shouldDeliver(userInitiated: Bool, takesFocus: Bool, replay: Bool, defaults: UserDefaults = .standard) -> Bool {
        userInitiated && takesFocus && (replay || defaults.integer(forKey: Self.deliveredKey) != year)
    }

    func completeDelivery(isCurrent: Bool, isVisible: Bool, in defaults: UserDefaults = .standard) {
        guard isCurrent, isVisible else { return }
        defaults.set(year, forKey: Self.deliveredKey)
    }
}

/// Only the card accepts input. The flight window never takes focus or intercepts a click.
@MainActor
final class ChristmasDelivery {
    private var flight: NSPanel?
    private var card: OverflowPanel?
    private var delivery: Task<Void, Never>?

    func contains(_ window: NSWindow?) -> Bool {
        card != nil && window === card
    }

    func start(_ event: ChristmasEvent, from row: NSPanel, reduceMotion: Bool) {
        stop()
        guard let screen = row.screen else { return }
        let bounds = screen.visibleFrame
        let frame = Self.cardFrame(in: bounds)
        guard !frame.isEmpty else { return }
        if !reduceMotion {
            let area = row.frame.union(frame).insetBy(dx: -200, dy: -60).intersection(bounds)
            let window = Self.window(frame: area)
            window.ignoresMouseEvents = true
            window.setAccessibilityElement(false)
            window.contentView = NSHostingView(rootView: ChristmasFlight(
                row: CGRect(x: row.frame.minX - area.minX, y: area.maxY - row.frame.maxY,
                            width: row.frame.width, height: row.frame.height),
                destination: CGPoint(x: frame.midX - area.minX, y: area.maxY - frame.midY)
            ).frame(width: area.width, height: area.height))
            flight = window
            window.orderFrontRegardless()
        }
        delivery = Task { [weak self, weak row] in
            do {
                try await Task.sleep(for: .milliseconds(reduceMotion ? 250 : 1550))
            } catch { return }
            guard let self else { return }
            self.flight?.orderOut(nil)
            self.flight = nil
            guard let row, row.isVisible, ChristmasEvent()?.year == event.year else { return }
            let card = Self.window(frame: frame)
            card.hasShadow = true
            card.title = "Merry Christmas from OverflowBar"
            let dismiss = { [weak self, weak row] in
                self?.stop()
                row?.makeKey()
            }
            let replay = { [weak self, weak row, weak card] in
                guard let self, let card, self.card === card, let row, row.isVisible,
                      ChristmasEvent()?.year == event.year else { return }
                row.makeKey()
                self.start(event, from: row, reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
            }
            let opened = { [weak self, weak row, weak card] in
                // A cancelled animation can still call its completion after a replacement is on screen.
                guard let self, let card, let row else { return }
                event.completeDelivery(isCurrent: self.card === card, isVisible: card.isVisible && row.isVisible)
            }
            card.onCancel = dismiss
            self.card = card
            card.contentView = NSHostingView(rootView: ChristmasCard(onOpened: opened, dismiss: dismiss, replay: replay)
                .frame(width: ChristmasCard.size.width, height: ChristmasCard.size.height)
                .scaleEffect(frame.width / ChristmasCard.size.width)
                .frame(width: frame.width, height: frame.height))
            card.makeKeyAndOrderFront(nil)
        }
    }

    static func cardFrame(in bounds: CGRect) -> CGRect {
        let size = ChristmasCard.size
        let scale = max(0, min(1, (bounds.width - 24) / size.width, (bounds.height - 24) / size.height))
        let w = size.width * scale, h = size.height * scale
        return CGRect(x: bounds.midX - w / 2, y: bounds.midY - h / 2, width: w, height: h)
    }

    private static func window(frame: CGRect) -> OverflowPanel {
        let panel = OverflowPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                                  backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary, .moveToActiveSpace]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.hasShadow = false
        panel.backgroundColor = .clear
        panel.animationBehavior = .none
        return panel
    }

    func stop() {
        delivery?.cancel()
        delivery = nil
        flight?.orderOut(nil)
        flight = nil
        let previousCard = card
        card = nil
        previousCard?.orderOut(nil)
    }

    deinit { delivery?.cancel() }
}
