import Combine
import Foundation

enum UsageInvitation: Equatable {
    case star, reminder, recap(Int)
}

struct YearActivity: Codable {
    struct Favorite: Identifiable {
        let id: String
        let opens: Int
    }

    let year: Int
    let firstDate: Date
    private(set) var monthlyOpens = Array(repeating: 0, count: 12)
    private(set) var activeDays = 0
    private(set) var longestStreak = 0
    private var lastDay = 0
    private var streak = 0
    fileprivate var appOpens: [String: Int] = [:]

    init(year: Int, firstDate: Date) {
        self.year = year
        self.firstDate = firstDate
    }

    var opens: Int { monthlyOpens.reduce(0, +) }

    var busiestMonth: Int? {
        guard monthlyOpens.filter({ $0 > 0 }).count > 1,
              let peak = monthlyOpens.max(), let index = monthlyOpens.firstIndex(of: peak) else { return nil }
        return index + 1
    }

    var rankedApps: [Favorite] {
        let ranked = appOpens.sorted { lhs, rhs in
            if lhs.value == rhs.value { return lhs.key < rhs.key }
            return lhs.value > rhs.value
        }
        return ranked.map { Favorite(id: $0.key, opens: $0.value) }
    }

    fileprivate mutating func record(month: Int, day: Int, bundleID: String?) {
        monthlyOpens[month - 1] += 1
        if let bundleID, !bundleID.isEmpty { appOpens[bundleID, default: 0] += 1 }
        guard day > lastDay else { return }
        activeDays += 1
        streak = day == lastDay + 1 ? streak + 1 : 1
        longestStreak = max(streak, longestStreak)
        lastDay = day
    }
}

/// Aggregate only successful actions. The invitation cycle outlives each recap year.
final class UsageStore: ObservableObject {
    static let repository = URL(string: "https://github.com/EvanProgramming/OverflowBar")!

    private struct Invitations: Codable {
        enum Stage: String, Codable { case initial, reminder, finished }
        var stage: Stage = .initial
        var days = 0
        var lastDay = 0
        var recapYear: Int?
        var recapDay: Int?
        var threshold: Int { stage == .initial ? 7 : 14 }
    }

    private let defaults: UserDefaults
    private let yearsKey = "yearInReview.totals"
    private let invitationsKey = "yearInReview.invitations"
    private let disableKey = "yearInReview.disableFavorites"
    private var invitations: Invitations
    @Published private(set) var years: [Int: YearActivity]
    @Published var countFavorites: Bool {
        didSet {
            defaults.set(!countFavorites, forKey: disableKey)
            if !countFavorites {
                years = years.mapValues { year in
                    var copy = year
                    copy.appOpens.removeAll()
                    return copy
                }
                saveYears()
            }
        }
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        let decoder = PropertyListDecoder()
        years = defaults.data(forKey: yearsKey).flatMap { try? decoder.decode([Int: YearActivity].self, from: $0) } ?? [:]
        countFavorites = !defaults.bool(forKey: disableKey)
        if let data = defaults.data(forKey: invitationsKey),
           let saved = try? decoder.decode(Invitations.self, from: data) {
            invitations = saved
        } else {
            invitations = Invitations(stage: defaults.bool(forKey: "didOfferGitHubStar") ? .finished : .initial)
            for key in ["successfulSecondRowOpens", "secondRowActiveDays", "lastSecondRowDay"] {
                defaults.removeObject(forKey: key)
            }
        }
    }

    private func saveYears() {
        defaults.set(try? PropertyListEncoder().encode(years), forKey: yearsKey)
    }

    private func saveInvitations() {
        defaults.set(try? PropertyListEncoder().encode(invitations), forKey: invitationsKey)
    }

    func clearStatistics() {
        years = [:]
        defaults.removeObject(forKey: yearsKey)
    }

    // Gregorian civil days keep the reporting window fixed across locales and DST.
    private struct Day {
        let year: Int
        let month: Int
        let number: Int
        let start: Date
        let recapYear: Int?

        init(_ date: Date) {
            let calendar = Calendar(identifier: .gregorian)
            year = calendar.component(.year, from: date)
            month = calendar.component(.month, from: date)
            number = calendar.ordinality(of: .day, in: .era, for: date)!
            start = calendar.startOfDay(for: date)
            if month == 1 { recapYear = year - 1 }
            else if month == 12 && calendar.component(.day, from: date) >= 20 { recapYear = year }
            else { recapYear = nil }
        }
    }

    private func expire(before day: Day) {
        let earliest = day.month == 1 ? day.year - 1 : day.year
        if years.keys.contains(where: { $0 < earliest }) {
            years = years.filter { $0.key >= earliest }
            saveYears()
        }
    }

    func recordOpen(bundleID: String? = nil, on date: Date = .now) {
        let day = Day(date)
        expire(before: day)
        var year = years[day.year] ?? YearActivity(year: day.year, firstDate: day.start)
        year.record(month: day.month, day: day.number, bundleID: countFavorites ? bundleID : nil)
        years[day.year] = year
        saveYears()

        guard invitations.stage != .finished, invitations.days < invitations.threshold,
              day.number > invitations.lastDay else { return }
        invitations.days += 1
        invitations.lastDay = day.number
        saveInvitations()
    }

    // Rendering Settings should neither expire totals nor mark an invitation as seen.
    func availableRecapYear(on date: Date) -> Int? {
        Day(date).recapYear.flatMap { years[$0]?.year }
    }

    func recap(on date: Date = .now) -> YearActivity? {
        let day = Day(date)
        expire(before: day)
        return day.recapYear.flatMap { years[$0] }
    }

    func invitation(on date: Date = .now) -> UsageInvitation? {
        if let year = recap(on: date)?.year, invitations.recapYear != year { return .recap(year) }
        guard invitations.stage != .finished, invitations.days >= invitations.threshold,
              invitations.recapDay != Day(date).number else { return nil }
        return invitations.stage == .initial ? .star : .reminder
    }

    // Once displayed, closing the first invitation has the same effect as Maybe Later.
    func didShow(_ invitation: UsageInvitation, on date: Date = .now) {
        switch invitation {
        case .recap(let year):
            invitations.recapYear = year
            invitations.recapDay = Day(date).number
        case .star:
            guard invitations.stage == .initial else { return }
            invitations.stage = .reminder
            invitations.days = 0
            invitations.lastDay = Day(date).number
        case .reminder:
            finishStarRequests()
            return
        }
        saveInvitations()
    }

    func openGitHub(using open: (URL) -> Bool) -> Bool {
        guard open(Self.repository) else { return false }
        finishStarRequests()
        return true
    }

    private func finishStarRequests() {
        invitations.stage = .finished
        invitations.days = 0
        invitations.lastDay = 0
        saveInvitations()
    }
}
