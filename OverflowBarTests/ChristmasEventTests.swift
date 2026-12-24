import AppKit
import SwiftUI
import XCTest
@testable import OverflowBar

final class ChristmasEventTests: XCTestCase {
    private func event(_ date: String, offset: Int = 0) throws -> ChristmasEvent? {
        let instant = try XCTUnwrap(ISO8601DateFormatter().date(from: date))
        return ChristmasEvent(on: instant, timeZone: try XCTUnwrap(TimeZone(secondsFromGMT: offset * 3600)))
    }

    func testOnlyChristmasEveAndChristmasDayInLocalTime() throws {
        XCTAssertNil(try event("2026-12-23T23:59:59Z"))
        XCTAssertEqual(try event("2026-12-24T00:00:00Z")?.year, 2026)
        XCTAssertEqual(try event("2026-12-25T23:59:59Z")?.year, 2026)
        XCTAssertNil(try event("2026-12-26T00:00:00Z"))
        XCTAssertNil(try event("2026-11-25T12:00:00Z"))
        XCTAssertEqual(try event("2026-12-23T15:00:00Z", offset: 9)?.year, 2026)
        XCTAssertNil(try event("2026-12-25T15:00:00Z", offset: 9))
        XCTAssertEqual(try event("2026-12-26T07:59:59Z", offset: -8)?.year, 2026)
    }

    func testHoverAndAutomaticOpensNeverConsumeTheCardAndReplayStillWorks() throws {
        let suite = UUID().uuidString
        let prefs = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        let eve = try XCTUnwrap(event("2026-12-24T10:00:00Z"))
        let day = try XCTUnwrap(event("2026-12-25T10:00:00Z"))
        let next = try XCTUnwrap(event("2027-12-24T10:00:00Z"))
        XCTAssertFalse(eve.shouldDeliver(userInitiated: true, takesFocus: false, replay: false, defaults: prefs))
        XCTAssertFalse(eve.shouldDeliver(userInitiated: false, takesFocus: true, replay: false, defaults: prefs))
        XCTAssertTrue(eve.shouldDeliver(userInitiated: true, takesFocus: true, replay: false, defaults: prefs))
        // Merely starting a flight must not mark the card as delivered.
        XCTAssertTrue(day.shouldDeliver(userInitiated: true, takesFocus: true, replay: false, defaults: prefs))
        eve.completeDelivery(isCurrent: true, isVisible: true, in: prefs)
        XCTAssertFalse(day.shouldDeliver(userInitiated: true, takesFocus: true, replay: false, defaults: prefs))
        XCTAssertTrue(day.shouldDeliver(userInitiated: true, takesFocus: true, replay: true, defaults: prefs))
        XCTAssertTrue(next.shouldDeliver(userInitiated: true, takesFocus: true, replay: false, defaults: prefs))
    }

    func testInterruptedAndReplacedCardsRetryUntilCompletionAndReplayDoesNotResetIt() throws {
        let suite = UUID().uuidString
        let prefs = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        let holiday = try XCTUnwrap(event("2026-12-24T12:00:00Z"))
        func allowed(replay: Bool = false) throws -> Bool {
            let relaunch = try XCTUnwrap(UserDefaults(suiteName: suite))
            return holiday.shouldDeliver(userInitiated: true, takesFocus: true, replay: replay, defaults: relaunch)
        }
        holiday.completeDelivery(isCurrent: false, isVisible: true, in: prefs)
        XCTAssertTrue(try allowed())
        holiday.completeDelivery(isCurrent: true, isVisible: false, in: prefs)
        XCTAssertTrue(try allowed())
        holiday.completeDelivery(isCurrent: true, isVisible: true, in: prefs)
        XCTAssertFalse(try allowed())
        XCTAssertTrue(try allowed(replay: true))
        holiday.completeDelivery(isCurrent: false, isVisible: false, in: prefs)
        XCTAssertFalse(try allowed())
    }

    func testPreviousReleaseCompletionSurvivesTheUpdate() throws {
        let suite = UUID().uuidString
        let prefs = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        prefs.set(2026, forKey: "christmasCardYear")
        let day = try XCTUnwrap(event("2026-12-25T12:00:00Z"))
        XCTAssertFalse(day.shouldDeliver(userInitiated: true, takesFocus: true, replay: false, defaults: prefs))
        XCTAssertTrue(day.shouldDeliver(userInitiated: true, takesFocus: true, replay: true, defaults: prefs))
    }

    @MainActor
    func testCardIsCenteredAndFitsTheRowsDisplay() {
        for screen in [CGRect(x: -1920, y: -110, width: 1920, height: 1050),
                       CGRect(x: 600, y: 339, width: 490, height: 380),
                       CGRect(x: -200, y: -900, width: 320, height: 740)] {
            let frame = ChristmasDelivery.cardFrame(in: screen)
            XCTAssertEqual(frame.midX, screen.midX, accuracy: 0.01)
            XCTAssertEqual(frame.midY, screen.midY, accuracy: 0.01)
            XCTAssertTrue(screen.insetBy(dx: 11, dy: 11).contains(frame))
            XCTAssertEqual(frame.width / frame.height, ChristmasCard.size.width / ChristmasCard.size.height, accuracy: 0.01)
        }
    }

    @MainActor
    func testPostcardIsBundledAtItsExpectedAspectRatio() throws {
        let image = try XCTUnwrap(NSImage(named: "ChristmasNight"))
        XCTAssertEqual(image.size.width / image.size.height, 2, accuracy: 0.01)

        // Check a patch of night sky, not just the presence of the JPEG in the bundle.
        let render = ImageRenderer(content: ChristmasPostcard(dismiss: {}, replay: {}))
        render.scale = 1
        let card = NSBitmapImageRep(cgImage: try XCTUnwrap(render.cgImage))
        var skyPixels = 0
        for x in stride(from: 185, through: 250, by: 5) {
            for y in stride(from: 25, through: 65, by: 5) {
                let color = try XCTUnwrap(card.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                if color.blueComponent > color.redComponent && color.redComponent < 0.3 {
                    skyPixels += 1
                }
            }
        }
        XCTAssertGreaterThan(skyPixels, 80)
    }
}
