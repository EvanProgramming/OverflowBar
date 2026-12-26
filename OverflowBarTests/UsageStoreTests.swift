import XCTest
@testable import OverflowBar

final class UsageStoreTests: XCTestCase {
    private let suite = "OverflowBar.UsageTests.\(UUID())"
    private var defaults: UserDefaults { UserDefaults(suiteName: suite)! }
    private var calendar: Calendar { Calendar(identifier: .gregorian) }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func date(_ month: Int, _ day: Int, year: Int = 2026) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    func testSevenDaysThenExactlyOneReminderAcrossRestartsAndNewYear() {
        let usage = UsageStore(defaults: defaults)
        for day in [1, 1, 3, 4, 6, 9, 12] { usage.recordOpen(on: date(12, day)) }
        XCTAssertNil(usage.invitation(on: date(12, 12)))
        usage.recordOpen(on: date(12, 13))
        XCTAssertEqual(usage.invitation(on: date(12, 13)), .star)
        usage.didShow(.star, on: date(12, 13))
        usage.recordOpen(on: date(12, 13))
        for day in 20...31 { usage.recordOpen(on: date(12, day)) }
        let relaunched = UsageStore(defaults: defaults)
        let jan1 = date(1, 1, year: 2027)
        relaunched.recordOpen(on: jan1)
        XCTAssertEqual(relaunched.invitation(on: jan1), .recap(2026))
        relaunched.didShow(.recap(2026), on: jan1)
        let jan2 = date(1, 2, year: 2027)
        XCTAssertNil(relaunched.invitation(on: jan2))
        relaunched.recordOpen(on: jan2)
        XCTAssertEqual(relaunched.invitation(on: jan2), .reminder)
        relaunched.didShow(.reminder, on: jan2)
        for day in 3...27 { relaunched.recordOpen(on: date(1, day, year: 2027)) }
        XCTAssertNil(UsageStore(defaults: defaults).invitation(on: date(2, 1, year: 2027)))
    }

    func testRecapWinsAndGitHubCancelsPendingStar() {
        let usage = UsageStore(defaults: defaults)
        for day in 1...7 { usage.recordOpen(on: date(12, day)) }
        let start = date(12, 20)
        XCTAssertEqual(usage.invitation(on: start), .recap(2026))
        usage.didShow(.recap(2026), on: start)
        XCTAssertNil(usage.invitation(on: start))
        XCTAssertEqual(usage.invitation(on: date(12, 21)), .star)
        XCTAssertFalse(usage.openGitHub { _ in false })
        XCTAssertEqual(usage.invitation(on: date(12, 21)), .star)
        XCTAssertTrue(usage.openGitHub { url in
            XCTAssertEqual(url.absoluteString, "https://github.com/EvanProgramming/OverflowBar")
            return true
        })
        XCTAssertNil(UsageStore(defaults: defaults).invitation(on: date(12, 22)))
        XCTAssertNotNil(usage.recap(on: start))
    }

    func testLegacyInvitationDoesNotReturnAndOldCountsAreNotHistory() {
        defaults.set(true, forKey: "didOfferGitHubStar")
        defaults.set(10, forKey: "successfulSecondRowOpens")
        let usage = UsageStore(defaults: defaults)
        XCTAssertNil(usage.recap(on: date(12, 20)))
        for day in 1...25 { usage.recordOpen(on: date(8, day)) }
        XCTAssertNil(usage.invitation(on: date(9, 1)))
        XCTAssertEqual(usage.recap(on: date(12, 20))?.opens, 25)
    }

    func testGitHubButtonCancelsReminderButPreservesAnnualInvitations() {
        let usage = UsageStore(defaults: defaults)
        for day in 1...7 { usage.recordOpen(on: date(8, day)) }
        usage.didShow(.star, on: date(8, 7))
        XCTAssertTrue(usage.openGitHub { _ in true })
        let relaunched = UsageStore(defaults: defaults)
        for day in 8...24 { relaunched.recordOpen(on: date(8, day)) }
        XCTAssertNil(relaunched.invitation(on: date(8, 25)))
        XCTAssertEqual(relaunched.invitation(on: date(12, 20)), .recap(2026))
        relaunched.didShow(.recap(2026), on: date(12, 20))
        XCTAssertNil(relaunched.invitation(on: date(1, 5, year: 2027)))
        relaunched.recordOpen(on: date(1, 5, year: 2027))
        XCTAssertEqual(relaunched.invitation(on: date(12, 20, year: 2027)), .recap(2027))
    }

    func testCheckingAvailabilityForSettingsPreservesActivityAndInvitations() {
        let usage = UsageStore(defaults: defaults)
        let endOfYear = date(12, 20)
        XCTAssertNil(usage.availableRecapYear(on: endOfYear))
        usage.recordOpen(on: endOfYear)
        XCTAssertEqual(usage.availableRecapYear(on: endOfYear), 2026)
        XCTAssertEqual(usage.availableRecapYear(on: date(1, 31, year: 2027)), 2026)
        XCTAssertNil(usage.availableRecapYear(on: date(2, 1, year: 2027)))
        XCTAssertEqual(usage.invitation(on: endOfYear), .recap(2026))
        usage.clearStatistics()
        XCTAssertNil(usage.availableRecapYear(on: endOfYear))
    }

    func testRecapWindowAndYearIsolation() throws {
        let usage = UsageStore(defaults: defaults)
        let dec20 = date(12, 20)
        XCTAssertNil(usage.recap(on: dec20))
        usage.recordOpen(on: date(12, 18))
        XCTAssertNil(usage.recap(on: date(12, 19)))
        XCTAssertEqual(usage.recap(on: dec20)?.opens, 1)
        XCTAssertNil(usage.recap(on: dec20)?.busiestMonth)
        usage.recordOpen(on: date(12, 31))
        let jan1 = date(1, 1, year: 2027)
        usage.recordOpen(on: jan1)
        XCTAssertEqual(usage.recap(on: jan1)?.opens, 2)
        XCTAssertEqual(usage.recap(on: date(1, 31, year: 2027))?.year, 2026)
        XCTAssertNil(usage.recap(on: date(2, 1, year: 2027)))
        XCTAssertNil(UsageStore(defaults: defaults).recap(on: jan1))
        let newYear = try XCTUnwrap(usage.recap(on: date(12, 20, year: 2027)))
        XCTAssertEqual(newYear.opens, 1)
        XCTAssertEqual(newYear.longestStreak, 1)
    }

    func testStoryStopsAtDecemberAndSkipsUnavailableFavorites() throws {
        let usage = UsageStore(defaults: defaults)
        usage.recordOpen(bundleID: "com.example.app", on: date(12, 31))
        let january = date(1, 2, year: 2027)
        let year = try XCTUnwrap(usage.recap(on: january))
        let short = ReviewStory(activity: year, asOf: january) { _ in nil }
        XCTAssertEqual(short.pages, [.highlights, .thanks])
        XCTAssertEqual(short.endDate, calendar.startOfDay(for: date(12, 31)))
        let full = ReviewStory(activity: year, asOf: january) { _ in URL(fileURLWithPath: "/Applications/Sample.app") }
        XCTAssertEqual(full.pages, [.highlights, .favorites, .thanks])
        XCTAssertEqual(full.apps.count, 1)
        XCTAssertEqual(full.apps.first?.opens, 1)
    }

    func testTotalsStreakRankingPrivacyAndReset() throws {
        let usage = UsageStore(defaults: defaults)
        let today = date(12, 24)
        usage.recordOpen(bundleID: "a", on: date(11, 29))
        usage.recordOpen(bundleID: "b", on: date(11, 30))
        usage.recordOpen(bundleID: "a", on: date(12, 1))
        for id in ["c", "d", "d", "d", "b", "d", "b"] { usage.recordOpen(bundleID: id, on: today) }
        usage.recordOpen(on: today)
        let year = try XCTUnwrap(usage.recap(on: today))
        XCTAssertEqual(year.opens, 11)
        XCTAssertEqual(year.activeDays, 4)
        XCTAssertEqual(year.longestStreak, 3)
        XCTAssertEqual(year.busiestMonth, 12)
        XCTAssertEqual(ReviewStory(activity: year, asOf: today) { _ in nil }.busiestMonthName(locale: Locale(identifier: "en_US")), "December")
        XCTAssertEqual(year.monthlyOpens[11], 9)
        let story = ReviewStory(activity: year, asOf: today) { URL(fileURLWithPath: "/Applications/\($0).app") }
        XCTAssertEqual(story.apps.map(\.id), ["d", "b", "a"])
        XCTAssertEqual(story.apps.map(\.opens), [4, 3, 2])
        usage.didShow(.recap(2026), on: today)
        usage.countFavorites = false
        usage.recordOpen(bundleID: "private", on: today)
        let relaunched = UsageStore(defaults: defaults)
        XCTAssertFalse(relaunched.countFavorites)
        XCTAssertEqual(relaunched.recap(on: today)?.opens, 12)
        XCTAssertEqual(relaunched.recap(on: today)?.rankedApps.count, 0)
        relaunched.clearStatistics()
        XCTAssertNil(UsageStore(defaults: defaults).recap(on: today))
        relaunched.countFavorites = true
        relaunched.recordOpen(bundleID: "new", on: today)
        XCTAssertEqual(relaunched.recap(on: today)?.rankedApps.map(\.id), ["new"])
        XCTAssertNil(relaunched.invitation(on: today))
    }

    func testMissingAppLeavesRoomForAnotherFavorite() throws {
        let usage = UsageStore(defaults: defaults)
        let day = date(12, 21)
        for id in ["gone", "gone", "a", "b", "c"] {
            usage.recordOpen(bundleID: id, on: day)
        }
        let story = ReviewStory(activity: try XCTUnwrap(usage.recap(on: day)), asOf: day) {
            $0 == "gone" ? nil : URL(fileURLWithPath: "/Applications/\($0).app")
        }
        XCTAssertEqual(story.apps.map(\.id), ["a", "b", "c"])
    }
}
