import Foundation

/// Calendar calculations share one ordered set of active days. A date with
/// both an income and an explicit no-spend confirmation counts exactly once.
struct GrowthTimeline {
    let days: Set<Date>
    let first: Date?
    let current: Int
    let longest: Int
    var week = 0
    var dates: [GrowthBadge.Metric: [Date]]
    var monthCounts: [Int: Int] = [:]
    var yearCounts: [Int: Int] = [:]

    init(facts: GrowthFacts, journal: GrowthJournal) {
        let calendar = facts.calendar, today = facts.today
        let quiet = journal.quietDays.compactMap { GrowthDay.date($0, calendar: calendar) }.filter { $0 <= today }.sorted()
        days = facts.entries.union(quiet)
        let sorted = days.sorted()
        first = sorted.first
        dates = facts.dates
        dates[.days] = sorted
        dates[.quiet] = quiet
        for (key, date) in journal.events {
            if key.hasPrefix("theme.") { dates[.theme, default: []].append(date) }
            else if let metric = GrowthBadge.Metric(rawValue: key) { dates[metric] = [date] }
        }
        dates[.theme]?.sort()
        var previous: Date?, run = 0
        var weeks = Set<Date>()
        var lunar = Calendar(identifier: .chinese)
        lunar.timeZone = calendar.timeZone
        let anniversary = first.map { GrowthDay.key($0, calendar: calendar) % 10000 }
        for date in sorted {
            let gap = previous.flatMap { calendar.dateComponents([.day], from: $0, to: date).day } ?? 0
            run = gap == 1 ? run + 1 : 1
            if run > dates[.streak, default: []].count { dates[.streak, default: []].append(date) }
            if gap >= 8 { dates[.comeback, default: []].append(date) }
            if gap >= 31 { dates[.return30, default: []].append(date) }
            let key = GrowthDay.key(date, calendar: calendar)
            if monthCounts[key / 100] == nil { dates[.months, default: []].append(date) }
            monthCounts[key / 100, default: 0] += 1
            yearCounts[key / 10000, default: 0] += 1
            if let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start, weeks.insert(start).inserted {
                dates[.weeks, default: []].append(date)
            }
            if dates[.festival] == nil, lunar.component(.month, from: date) == 1,
               lunar.component(.day, from: date) <= 7 { dates[.festival] = [date] }
            if let first, first != date, key % 10000 == anniversary {
                dates[.anniversary, default: []].append(date)
            }
            previous = date
        }
        longest = dates[.streak]?.count ?? 0
        current = (previous.flatMap { calendar.dateComponents([.day], from: $0, to: today).day } ?? 2) <= 1 ? run : 0
        if let start = calendar.dateInterval(of: .weekOfYear, for: today)?.start {
            week = sorted.suffix(7).filter { $0 >= start }.count
        }
    }
}
