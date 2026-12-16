import Foundation

extension GrowthJournal {
    /// Once delivered, a letter keeps its original facts and read state.
    /// Rendering its localized template belongs to the mailbox.
    mutating func deliver(for timeline: GrowthTimeline, todayKey: Int, calendar: Calendar) {
        var mail = letters
        var ids = Set(mail.map(\.id))
        func send(_ kind: String, _ date: Date?, count: Int, period: Int = 0) {
            guard let date, ids.insert(kind + String(period)).inserted else { return }
            mail.append(GrowthLetter(id: kind + String(period), kind: kind, date: date, days: count))
        }
        send("welcome", timeline.first, count: 1)
        send("week", awards["seven"], count: 7)
        send("hundred", awards["hundred"], count: 100)
        send("dream", awards["dream"], count: 1)
        send("return", awards["return"], count: 7)
        for date in timeline.dates[.anniversary] ?? [] {
            let year = calendar.component(.year, from: date)
            send("anniversary", date, count: year - calendar.component(.year, from: timeline.first ?? date), period: year)
        }
        for (month, count) in timeline.monthCounts where month < todayKey / 100 {
            if let start = GrowthDay.date(month * 100 + 1, calendar: calendar) {
                send("monthly", calendar.date(byAdding: .month, value: 1, to: start), count: count, period: month)
            }
        }
        for (year, count) in timeline.yearCounts where year < todayKey / 10000 {
            send("annual", GrowthDay.date((year + 1) * 10000 + 101, calendar: calendar), count: count, period: year)
        }
        letters = mail.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date > $1.date }
    }
}
