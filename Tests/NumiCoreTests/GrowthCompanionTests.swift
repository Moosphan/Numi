import XCTest
@testable import NumiCore

final class GrowthCompanionTests: XCTestCase {
    private let ledger = Ledger(name: "Local", currencyCode: "CNY")
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/New_York")!
        value.firstWeekday = 2
        return value
    }

    private func date(_ day: Int, hour: Int = 9, year: Int = 2026) -> Date {
        calendar.date(from: DateComponents(year: year, month: 3, day: day, hour: hour))!
    }

    private func row(_ time: Date, _ note: String = "", category: UUID? = nil, book: UUID? = nil,
                     tags: [String]? = nil) -> Transaction {
        var result = Transaction(type: .expense, amount: Money(minorUnits: 100, currencyCode: "CNY"),
                                 occurredAt: time, categoryID: category, ledgerID: book ?? ledger.id, note: note)
        result.tags = tags
        return result
    }

    private func diary(_ rows: [Transaction], now: Date, journal: GrowthJournal? = nil,
                       categories: [NumiCore.Category] = [], wishes: [Wish] = [], budget: BudgetSetting? = nil) -> GrowthDiary {
        GrowthDiary(facts: GrowthFacts(ledger: ledger, transactions: rows, wishes: wishes, budget: budget,
                                       categories: categories, now: now, calendar: calendar),
                    journal: journal ?? GrowthJournal(ledgerID: ledger.id))
    }

    func testBreakfastLabelsNeedAWordBoundaryAndAnExpense() {
        for label in ["早餐 三明治和美式", " 早飯：麵包", "Breakfast, tea", "朝食 パン"] {
            XCTAssertEqual(diary([row(date(3), label)], now: date(3)).challenges.first?.progress, 1, label)
        }
        for label in ["早餐店房租", "skipped breakfast", "早餐券", "打车", ""] {
            XCTAssertEqual(diary([row(date(3), label)], now: date(3)).challenges.first?.progress, 0, label)
        }
        let income = Transaction(type: .income, amount: Money(minorUnits: 50, currencyCode: "CNY"),
                                 occurredAt: date(3), ledgerID: ledger.id, note: "早餐")
        XCTAssertEqual(diary([income], now: date(3)).challenges.first?.progress, 0)
    }

    func testChallengesCrossDSTAndResetWithoutMovingFirstReview() {
        let breakfast = Category(kind: .expense, name: "朝食", icon: "cup", sortOrder: 0)
        let records = [row(date(2), " BREAKFAST "), row(date(2), "早饭"), row(date(6), category: breakfast.id),
                       row(date(8), tags: ["早餐"]), row(date(3), "没吃早餐"), row(date(5), "早餐", book: UUID()),
                       row(date(8, hour: 11), "早餐"), row(date(1), "早餐")]
        var sunday = diary(records, now: date(8), categories: [breakfast])
        XCTAssertEqual(sunday.challenges.map(\.progress), [3, 0, 1])
        XCTAssertEqual(sunday.mood(at: date(8), hidden: false), .breakfast)
        sunday.apply(.reviewed)
        sunday.apply(.reviewed)
        XCTAssertTrue(sunday.challenges.allSatisfy(\.complete))
        let edited = diary(records.filter { $0.tags == nil }, now: date(8), journal: sunday.journal, categories: [breakfast])
        XCTAssertEqual(edited.challenges.map(\.progress), [2, 1, 0])
        var monday = diary(records, now: date(9), journal: sunday.journal, categories: [breakfast])
        XCTAssertEqual(monday.challenges.map(\.progress), [0, 0, 0])
        monday.apply(.reviewed)
        XCTAssertEqual(monday.challenges.map(\.progress), [0, 1, 0])
        XCTAssertEqual(monday.journal.awards["review"], sunday.journal.awards["review"])
        XCTAssertEqual(monday.journal.events["review"], sunday.journal.events["review"])
    }

    func testDecorationsAreLedgerScopedAndOldDataKeepsDefaults() throws {
        let old = GrowthJournal(ledgerID: ledger.id)
        let data = try JSONEncoder().encode(old)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("decorations"))
        var state = diary([], now: date(3), journal: try JSONDecoder().decode(GrowthJournal.self, from: data))
        XCTAssertEqual(state.decorations, [.blanket])
        state.apply(.decorate(.season))
        XCTAssertNil(state.journal.decorations)
        state.apply(.decorate(.blanket))
        XCTAssertTrue(state.decorations.isEmpty)
        state.apply(.quiet(true))
        state.apply(.decorate(.cushion))
        state.apply(.quiet(false))
        XCTAssertEqual(state.decorations, [.cushion])
        let restored = try JSONDecoder().decode(GrowthJournal.self, from: JSONEncoder().encode(state.journal))
        XCTAssertTrue(restored.valid)
        XCTAssertEqual(diary([], now: date(4), journal: restored).decorations, [.cushion])
        let other = GrowthFacts(ledger: Ledger(name: "Other", currencyCode: "CNY"), transactions: [], now: date(4), calendar: calendar)
        XCTAssertEqual(GrowthDiary(facts: other, journal: restored).decorations, [.blanket])
        var invalid = restored
        invalid.decorations = ["season"]
        XCTAssertFalse(invalid.valid)
        invalid.decorations = ["nonexistent"]
        XCTAssertFalse(invalid.valid)
    }

    func testPostcardsUseTrueDatesAndDisappearAfterRemovalEvenIfBadgesRemain() {
        let travel = Category(kind: .expense, name: "Trip", builtInKey: "category.default.expense.travel",
                              icon: "airplane", sortOrder: 1)
        let first = date(1, year: 2025)
        let rows = (0..<100).map { row(calendar.date(byAdding: .day, value: $0, to: first)!) }
        let many = (0..<899).map { _ in row(date(1)) }
        let records = rows + many + [row(date(2), category: travel.id), row(date(3), "旅行")]
        let state = diary(records.reversed(), now: date(3), categories: [travel])
        let dates = Dictionary(uniqueKeysWithValues: state.memories.map { ($0.id, GrowthDay.key($0.date, calendar: calendar)) })
        XCTAssertEqual(dates, [.first: 20250301, .lastYear: 20250303, .hundred: 20250608, .thousand: 20260302, .travel: 20260302])
        let edited = diary([row(date(3), "旅行"), row(date(4), category: travel.id), row(first, book: UUID())],
                           now: date(3), journal: state.journal, categories: [travel])
        XCTAssertEqual(edited.memories.map(\.id), [.first])
        XCTAssertNotNil(edited.journal.awards["library"])
        XCTAssertTrue(diary([], now: date(3), journal: edited.journal).memories.isEmpty)
    }

    func testMoodPriorityAndPrivacy() throws {
        let today = date(9, hour: 14)
        let expense = row(today)
        let budget = BudgetSetting(period: .month, amount: Money(minorUnits: 80, currencyCode: "CNY"), ledgerID: ledger.id)
        let state = diary([expense], now: today, budget: budget)
        XCTAssertEqual(state.mood(at: today, hidden: false), .reset)
        XCTAssertEqual(state.mood(at: today, hidden: true), .hello)
        XCTAssertEqual(state.mood(at: date(9, hour: 23), hidden: false), .rest)
        XCTAssertEqual(state.mood(at: date(10), hidden: false), .morning)
        XCTAssertEqual(state.mood(at: date(14, hour: 14), hidden: false), .picnic)
        XCTAssertEqual(diary([expense], now: today).mood(at: today, hidden: false), .writing)
        XCTAssertEqual(diary([expense, row(date(1))], now: today).mood(at: today, hidden: false), .reunion)
        var quiet = diary([], now: today)
        quiet.apply(.quiet(true))
        XCTAssertEqual(quiet.mood(at: today, hidden: false), .quiet)
        let wish = Wish(ledgerID: ledger.id, name: "Test", logo: nil, amount: expense.amount, deadline: date(20))
        let half = try XCTUnwrap(wish.applying(Money(minorUnits: 50, currencyCode: "CNY"), at: today))
        let full = try XCTUnwrap(wish.applying(expense.amount, at: today))
        XCTAssertEqual(diary([], now: today, wishes: [half]).mood(at: today, hidden: false), .saving)
        XCTAssertEqual(diary([], now: today, wishes: [full]).mood(at: today, hidden: false), .wish)
        XCTAssertEqual(diary([], now: today, wishes: [full]).mood(at: today, hidden: true), .hello)
    }
}
