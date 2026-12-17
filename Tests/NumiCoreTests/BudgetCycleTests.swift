import XCTest
@testable import NumiCore

final class BudgetCycleTests: XCTestCase {
    private let ledger = Ledger(name: "Main", currencyCode: "CNY")
    private var cal: Calendar {
        var result = Calendar(identifier: .gregorian)
        result.firstWeekday = 2
        result.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return result
    }
    private func day(_ m: Int, _ d: Int, year: Int = 2024) -> Date {
        cal.date(from: DateComponents(year: year, month: m, day: d))!
    }
    private func cash(_ value: Int64) -> Money { Money(minorUnits: value, currencyCode: "CNY") }
    private func expense(_ n: Int64, _ date: Date) -> Transaction {
        Transaction(type: .expense, amount: cash(n), occurredAt: date, ledgerID: ledger.id)
    }

    func testShortMonthPaydayReturnsTo31AndExcludesTheNextCycle() throws {
        let cycle = BudgetCycle(startDay: 31)
        for (year, end) in [(2024, 29), (2025, 28)] {
            let date = day(2, end, year: year)
            let window = try cycle.window(for: .month, at: date, calendar: cal)
            XCTAssertEqual(window.current, DateInterval(start: date, end: day(3, 31, year: year)))
            XCTAssertEqual(window.previous, DateInterval(start: day(1, 31, year: year), end: date))
            XCTAssertEqual(try cycle.window(for: .month, at: date.addingTimeInterval(-1), calendar: cal).current, window.previous)
        }
        let january = try cycle.window(for: .month, at: day(1, 1), calendar: cal)
        XCTAssertEqual(january.current.start, day(12, 31, year: 2023))
        XCTAssertThrowsError(try BudgetCycle(startDay: 0).window(for: .month, at: day(1, 1), calendar: cal))
    }

    func testWeeklyAndBiweeklyUseAnchorEvenBeforeItAcrossDST() throws {
        let cycle = BudgetCycle(anchor: day(3, 20))
        let window = try cycle.window(for: .fortnight, at: day(3, 10), calendar: cal)
        XCTAssertEqual(window.current.start, day(3, 6))
        XCTAssertEqual(window.current.end, day(3, 20))
        XCTAssertEqual(window.previous?.start, day(2, 21))
        XCTAssertEqual(try cycle.window(for: .week, at: day(3, 15), calendar: cal).current.start, day(3, 13))
        XCTAssertEqual(try BudgetCycle().window(for: .week, at: day(3, 15), calendar: cal).current.start, day(3, 11))
        let setting = BudgetSetting(period: .fortnight, amount: cash(1400), ledgerID: ledger.id, cycle: cycle)
        let result = try BudgetOutlook(period: .fortnight, amount: setting.amount, records: [], setting: setting,
                                       today: day(3, 10), calendar: cal)
        XCTAssertEqual(result.daysRemaining, 10)
        XCTAssertEqual(result.status.dailySuggestion, cash(140))
    }

    func testSignedRolloverAndRefundUseOriginalScopeAndCapturedFX() throws {
        let category = UUID(), account = UUID()
        var setting = BudgetSetting(period: .month, amount: cash(10000), isRolloverEnabled: true, ledgerID: ledger.id,
                                    categoryID: category, accountID: account, cycle: BudgetCycle(startDay: 25))
        let original = Transaction(type: .expense, amount: Money(minorUnits: 2000, currencyCode: "USD"),
            occurredAt: day(1, 25), categoryID: category, accountID: account, ledgerID: ledger.id, convertedAmountAtRecord: cash(14000))
        let refund = Transaction(type: .income, amount: cash(1000), occurredAt: day(2, 25),
                                 accountID: UUID(), ledgerID: ledger.id, refundOfTransactionID: original.id)
        var repayment = Transaction(type: .income, amount: cash(900), occurredAt: day(2, 26),
                                    ledgerID: ledger.id, refundOfTransactionID: original.id)
        repayment.loanID = UUID()
        let rows = [original, refund, repayment, expense(100, day(2, 28))]
        func result() throws -> BudgetOutlook {
            try BudgetOutlook(period: .month, amount: setting.amount, records: rows, setting: setting, today: day(2, 29), calendar: cal)
        }
        XCTAssertEqual(try result().carryover, cash(0))
        setting.cycle.includeOverspend = true
        XCTAssertEqual(try result().carryover, cash(-4000))
        XCTAssertEqual(try result().spent, cash(-1000))
        XCTAssertEqual(try result().status.remaining, cash(7000))
        setting.amount = cash(15000)
        XCTAssertEqual(try result().carryover, cash(1000))
        setting.isEnabled = false
        XCTAssertEqual(try result().carryover, cash(0))
    }

    func testSpecialProjectsRespectDatesTagsAndLedger() throws {
        let cycle = BudgetCycle(anchor: day(12, 30), end: day(1, 2, year: 2025), name: "Trip", tag: "Kyoto")
        var included = expense(100, day(1, 2, year: 2025).addingTimeInterval(3600))
        included.tags = ["kyoto"]
        var other = expense(900, day(12, 29))
        other.tags = ["Kyoto"]
        var foreign = Transaction(type: .expense, amount: cash(100), occurredAt: day(12, 31))
        foreign.tags = ["Kyoto"]
        for period in [BudgetPeriod.trip, .holiday] {
            let cap = BudgetSetting(period: period, amount: cash(1000), ledgerID: ledger.id, cycle: cycle)
            let result = try BudgetOutlook(period: period, amount: cap.amount, records: [included, other, foreign, expense(800, day(12, 31))],
                setting: cap, today: day(1, 3, year: 2025), calendar: cal)
            XCTAssertEqual(result.spent, cash(100))
            XCTAssertEqual(result.daysRemaining, 0)
            XCTAssertNil(BudgetSetting.primary(in: [cap], ledger: ledger))
        }
    }

    func testDailyAllowanceExcludesMatchedOccurrencesAndReservesForeignPaymentOnce() throws {
        let now = day(3, 1)
        let setting = BudgetSetting(period: .month, amount: cash(30000), ledgerID: ledger.id, cycle: BudgetCycle(startDay: 25))
        let repeating = Subscription(ledgerID: ledger.id, name: "Weekly", amount: cash(1000), cycle: .weekly,
                                     nextBillingDate: day(2, 27))
        var paid = expense(1000, day(2, 28))
        paid.matchedPlan = repeating.id
        paid.planDueDate = day(2, 27)
        let usd = Subscription(ledgerID: ledger.id, name: "FX", amount: Money(minorUnits: 100, currencyCode: "USD"),
                               cycle: .monthly, nextBillingDate: day(3, 24))
        let rates = ExchangeRateHistory(snapshots: [.init(baseCode: "USD", rates: ["USD": 1, "CNY": 7], effectiveDate: now)])
        let rows = [paid, expense(30000, now.addingTimeInterval(60))]
        let result = try BudgetOutlook(period: .month, amount: setting.amount, records: rows, setting: setting, today: now, calendar: cal)
        let plans = [repeating, usd]
        let allowance = MonthlyAllowance(outlook: result, subscriptions: plans, plans: [], periods: [],
                                         unresolved: false, today: now, calendar: cal, rates: rates)
        XCTAssertEqual(allowance.items.count, 4)
        XCTAssertEqual(allowance.reserved, cash(3700))
        XCTAssertEqual(allowance.available, cash(25300))
        XCTAssertEqual(allowance.daily, cash(25300 / 24))
        XCTAssertNil(MonthlyAllowance(outlook: result, subscriptions: plans, plans: [], periods: [],
            unresolved: false, today: now, calendar: cal).daily)
        let locale = Locale(identifier: "zh-Hans")
        let snapshot = WidgetSnapshot.make(ledger: ledger, ledgerIDs: [ledger.id], records: rows, budget: setting,
            subscriptions: plans, plans: [], periods: [], rates: rates, now: now, calendar: cal, locale: locale)
        XCTAssertEqual(snapshot.metrics?.dailyAllowance, allowance.daily?.formatted(locale: locale))
        XCTAssertEqual(snapshot.metrics?.monthly, cash(0).formatted(locale: locale))
        guard case .yesterday(_, let old) = snapshot.display(at: day(3, 2), calendar: cal) else { return XCTFail() }
        XCTAssertNil(old.dailyAllowance)
    }

    func testBudgetStreakWaitsForPayday() {
        let setting = BudgetSetting(period: .month, amount: cash(100), ledgerID: ledger.id, cycle: BudgetCycle(startDay: 15))
        let rows = (1...3).map { expense(50, day($0, 17)) }
        func count(_ date: Date) -> Int {
            GrowthFacts(ledger: ledger, transactions: rows, budget: setting, now: date, calendar: cal).dates[.budget]?.count ?? 0
        }
        XCTAssertEqual(count(day(4, 1)), 2)
        XCTAssertEqual(count(day(4, 15)), 3)
    }
}
