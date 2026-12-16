import XCTest
@testable import NumiCore

final class GrowthDiaryTests: XCTestCase {
    private let ledger = Ledger(name: "Home", currencyCode: "CNY")
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        c.firstWeekday = 2
        return c
    }
    private func day(_ month: Int, _ day: Int, year: Int = 2026) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }
    private func amount(_ units: Int64) -> Money { Money(minorUnits: units, currencyCode: "CNY") }
    private func row(_ date: Date, income: Bool = false, ledgerID: UUID? = nil) -> Transaction {
        Transaction(type: income ? .income : .expense, amount: amount(10), occurredAt: date, ledgerID: ledgerID ?? ledger.id)
    }
    private func diary(_ rows: [Transaction], date: Date, previous: GrowthJournal? = nil) -> GrowthDiary {
        let facts = GrowthFacts(ledger: ledger, transactions: rows, now: date, calendar: calendar)
        return GrowthDiary(facts: facts, journal: previous ?? GrowthJournal(ledgerID: ledger.id))
    }

    func testQuietDaysNeverCreateRowsAndActualExpensesReplaceThem() {
        let today = day(3, 9)
        var value = diary([row(day(3, 10)), row(today, ledgerID: UUID())], date: today)
        value.apply(.quiet(true))
        value.apply(.quiet(true))
        XCTAssertTrue(value.facts.entries.isEmpty)
        XCTAssertEqual(value.days.count, 1)
        XCTAssertTrue(value.quiet)
        value.apply(.quiet(false))
        XCTAssertTrue(value.days.isEmpty)
        value.apply(.quiet(true))
        let credited = diary([row(today, income: true)], date: today, previous: value.journal)
        XCTAssertTrue(credited.quiet)
        var spent = diary([row(today)], date: today, previous: credited.journal)
        spent.apply(.quiet(true))
        XCTAssertFalse(spent.quiet)
        XCTAssertEqual(spent.days.count, 1)
        XCTAssertTrue(spent.spent)
        let undo = diary([], date: today, previous: spent.journal)
        XCTAssertTrue(undo.days.isEmpty)
        XCTAssertFalse(undo.quiet)
    }

    func testMidnightDSTWeekGoalsAndLeapYear() {
        let rows = (3...9).map { row(day(3, $0)) }
        var value = diary(rows + rows, date: day(3, 9))
        XCTAssertEqual(value.current, 7)
        XCTAssertEqual(value.week, 1)
        XCTAssertEqual(value.journal.awards["seven"], calendar.startOfDay(for: day(3, 9)))
        XCTAssertEqual(value.stage, 1)
        value.apply(.goal(5))
        value.apply(.goal(4))
        XCTAssertEqual(value.journal.weeklyGoal, 5)
        XCTAssertEqual(diary(rows, date: day(3, 10)).current, 7)
        let later = diary(rows, date: day(3, 11), previous: value.journal)
        XCTAssertEqual(later.current, 0)
        XCTAssertEqual(later.longest, 7)
        XCTAssertEqual(later.stage, 1)
        XCTAssertNil(GrowthDay.date(20260229, calendar: calendar))
        XCTAssertNotNil(GrowthDay.date(20240229, calendar: calendar))
    }

    func testFirstThresholdDatesAndAllEightLetterTypesSurviveReevaluation() throws {
        let start = day(1, 1, year: 2025)
        let records = (0..<100).map { row(calendar.date(byAdding: .day, value: $0, to: start)!) } + [row(day(1, 1))]
        let wish = Wish(ledgerID: ledger.id, name: "Book", logo: nil, amount: amount(100), deadline: day(2, 1))
        let full = try XCTUnwrap(wish.applying(amount(100), at: day(1, 1)))
        let facts = GrowthFacts(ledger: ledger, transactions: records.reversed(), wishes: [full], now: day(1, 1), calendar: calendar)
        var first = GrowthDiary(facts: facts, journal: GrowthJournal(ledgerID: ledger.id))
        XCTAssertEqual(first.longest, 100)
        XCTAssertEqual(first.current, 1)
        XCTAssertEqual(Set(first.journal.letters.map(\.kind)),
                       ["welcome","week","monthly","dream","hundred","anniversary","return","annual"])
        let unread = first.unread
        first.apply(.read("welcome0"))
        let replay = GrowthDiary(facts: facts, journal: first.journal)
        XCTAssertEqual(replay.unread, unread - 1)
        XCTAssertEqual(replay.journal, first.journal)
        XCTAssertEqual(replay.journal.awards["hundred"], calendar.startOfDay(for: records[99].occurredAt))
        XCTAssertEqual(replay.journal.letters.first { $0.kind == "annual" }?.days, 100)
    }

    func testCollectiblesRemainAndPinsAreLimitedToEarnedBadges() {
        let rows = (1...16).map { row(day(2, $0)) }
        var value = diary(rows, date: day(2, 17))
        for id in ["dream", "hello", "three", "seven", "pages"] { value.apply(.pin(id)) }
        XCTAssertEqual(value.journal.pins, ["hello", "three", "seven"])
        value.apply(.pin("three"))
        value.apply(.outfit(1))
        value.apply(.outfit(5))
        value.apply(.stamp(1))
        value.apply(.stamp(-1))
        let restored = diary([], date: day(2, 18), previous: value.journal)
        XCTAssertEqual(restored.journal.pins, ["hello", "seven"])
        XCTAssertEqual(restored.journal.outfit, 1)
        XCTAssertEqual(restored.journal.stamp, 1)
        XCTAssertEqual(restored.stage, 1)
        let foreign = GrowthJournal(ledgerID: UUID())
        XCTAssertEqual(diary([], date: day(2, 18), previous: foreign).journal.id, ledger.id)
    }

    func testReplacePinPreservesOrderAndRejectsStaleOrUnearnedSelections() throws {
        var value = diary((1...12).map { row(day(2, $0)) }, date: day(2, 13))
        for id in ["hello", "three", "seven"] { value.apply(.pin(id)) }
        let before = value.journal
        value.apply(.replacePin(old: "three", new: "seven"))
        value.apply(.replacePin(old: "three", new: "dream"))
        value.apply(.replacePin(old: "missing", new: "pages"))
        XCTAssertEqual(value.journal, before)
        value.apply(.replacePin(old: "three", new: "pages"))
        XCTAssertEqual(value.journal.pins, ["hello", "pages", "seven"])
        XCTAssertEqual(value.journal.awards, before.awards)
        XCTAssertTrue(value.journal.valid)
        let data = try JSONEncoder().encode(value.journal)
        let saved = try JSONDecoder().decode(GrowthJournal.self, from: data)
        XCTAssertEqual(diary([], date: day(2, 14), previous: saved).journal.pins, value.journal.pins)
    }

    func testNextUnreadWrapsAndDoesNotReadUntilOpened() throws {
        var value = diary((1...9).map { row(day(2, $0)) }, date: day(3, 1))
        let letters = value.journal.letters
        XCTAssertEqual(letters.count, 3)
        XCTAssertNil(value.nextUnread(after: "foreign"))
        value.apply(.read(letters[1].id))
        XCTAssertEqual(value.nextUnread(after: letters[1].id)?.id, letters[2].id)
        XCTAssertEqual(value.unread, 2)
        value.apply(.read(letters[2].id))
        XCTAssertEqual(value.nextUnread(after: letters[2].id)?.id, letters[0].id)
        value.apply(.read(letters[0].id))
        XCTAssertNil(value.nextUnread(after: letters[0].id))
        XCTAssertEqual(diary([], date: day(3, 2), previous: value.journal).unread, 0)
    }

    func testClosedMonthsSubscriptionAndPaidInstallments() {
        let cap = BudgetSetting(period: .month, amount: amount(20), ledgerID: ledger.id)
        let sub = Subscription(ledgerID: ledger.id, name: "TV", amount: amount(10), cycle: .monthly, nextBillingDate: day(4, 5))
        let plan = InstallmentPlan(ledgerID: ledger.id, name: "Book", totalAmount: amount(10),
                                   feePerPeriod: amount(0), periodCount: 1, firstPaymentDate: day(1, 1))
        var rows = (1...3).map { row(day($0, 1)) }
        rows[1].matchedPlan = sub.id
        let part = InstallmentPeriod(planID: plan.id, periodIndex: 0, dueDate: day(1, 1), isPaid: true, transactionID: rows[0].id)
        func awards(_ date: Date) -> [String: Date] {
            let facts = GrowthFacts(ledger: ledger, transactions: rows, budget: cap, subscriptions: [sub],
                                    plans: [plan], periods: [part], now: date, calendar: calendar)
            return GrowthDiary(facts: facts, journal: GrowthJournal(ledgerID: ledger.id)).journal.awards
        }
        XCTAssertNil(awards(day(3, 31))["shield"])
        let earned = awards(day(4, 1))
        XCTAssertNotNil(earned["shield"])
        XCTAssertNotNil(earned["cycle"])
        XCTAssertNotNil(earned["graduate"])
        XCTAssertNil(earned["balance"])
    }

    func testProtectedSnapshotStripsGrowthAndExpiresAtMidnight() throws {
        let date = day(3, 7)
        var value = WidgetSnapshot(day: calendar.startOfDay(for: date), locale: "en", metrics: nil)
        value.growth = .init(days: 70, active: true, badges: 4, stage: 2)
        XCTAssertNotNil(value.companion(at: date, calendar: calendar))
        XCTAssertNil(value.companion(at: day(3, 8), calendar: calendar))
        value.protected = true
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        XCTAssertTrue(try value.publish(to: file))
        let decoded = try JSONDecoder().decode(WidgetSnapshot.self, from: Data(contentsOf: file))
        XCTAssertNil(decoded.growth)
    }

    func testJournalValidationBeforeRestore() {
        var snapshot = BookkeepingSnapshot(ledgers: [ledger], categories: [], accounts: [])
        snapshot.backupPreferences = BackupPreferences()
        var journal = GrowthJournal(ledgerID: ledger.id)
        journal.quietDays = [20260431]
        snapshot.backupPreferences?.journals = [journal]
        XCTAssertThrowsError(try snapshot.validateForRestore())
        journal.quietDays = []
        journal.pins = ["hello"]
        snapshot.backupPreferences?.journals = [journal]
        XCTAssertThrowsError(try snapshot.validateForRestore())
    }
}
