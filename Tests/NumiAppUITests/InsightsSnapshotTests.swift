import XCTest
import NumiCore
@testable import NumiAppUI

final class InsightsSnapshotTests: XCTestCase {
    private var calendar: Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        result.firstWeekday = 2
        return result
    }
    private let ledger = UUID()
    private let account = UUID()
    private let category = UUID()

    private func date(_ month: Int, _ day: Int, _ year: Int = 2024) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private func tx(_ day: Date, _ amount: Int64, _ type: TransactionType = .expense,
                    categoryID: UUID? = nil, accountID: UUID? = nil, ledgerID: UUID? = nil,
                    currency: String = "USD", converted: Money? = nil) -> NumiCore.Transaction {
        NumiCore.Transaction(type: type, amount: Money(minorUnits: amount, currencyCode: currency),
                             occurredAt: day, categoryID: categoryID ?? category, accountID: accountID ?? account,
                             ledgerID: ledgerID ?? ledger, convertedAmountAtRecord: converted)
    }

    private func report(_ rows: [NumiCore.Transaction], compare: Bool = true) -> InsightsSnapshot {
        InsightsSnapshot(visible: rows, ledgerID: ledger, accountID: account, categories: [],
                         currencyCode: "USD", history: ExchangeRateHistory(),
                         interval: DateInterval(start: date(3, 1), end: date(4, 1)),
                         dimension: .month, custom: false, compare: compare, calendar: calendar, today: date(3, 12))
    }

    func testCurrentPeriodUsesLocalDaysAcrossDSTAndClampsToFebruary() {
        let interval = DateInterval(start: date(3, 1), end: date(4, 1))
        let partial = InsightsPeriods(interval: interval, dimension: .month, custom: false, today: date(3, 12), calendar: calendar)
        XCTAssertEqual(partial.current.end, date(3, 13))
        XCTAssertEqual(partial.previous, DateInterval(start: date(2, 1), end: date(2, 13)))
        let last = InsightsPeriods(interval: interval, dimension: .month, custom: false, today: date(3, 31), calendar: calendar)
        XCTAssertEqual(last.previous, DateInterval(start: date(2, 1), end: date(3, 1)))
        let completed = InsightsPeriods(interval: interval, dimension: .month, custom: false, today: date(5, 1), calendar: calendar)
        XCTAssertEqual(completed.previous, last.previous)
        let custom = InsightsPeriods(interval: interval, dimension: .month, custom: true, today: date(3, 12), calendar: calendar)
        XCTAssertEqual(custom.current, interval)
        XCTAssertEqual(custom.previous, DateInterval(start: date(1, 30), end: date(3, 1)))
    }

    func testWeekQuarterAndYearAlignToCalendarBoundaries() {
        let cases: [(InsightsTimeDimension, Date, Date, Date, Date)] = [
            (.day, date(1, 1), date(1, 2), date(12, 31, 2023), date(1, 1)),
            (.week, date(1, 1), date(1, 8), date(12, 25, 2023), date(12, 26, 2023)),
            (.quarter, date(1, 1), date(4, 1), date(10, 1, 2023), date(10, 2, 2023)),
            (.year, date(1, 1), date(1, 1, 2025), date(1, 1, 2023), date(1, 2, 2023))
        ]
        for (dimension, start, end, previousStart, previousEnd) in cases {
            let periods = InsightsPeriods(interval: DateInterval(start: start, end: end), dimension: dimension,
                                          custom: false, today: start, calendar: calendar)
            XCTAssertEqual(periods.previous, DateInterval(start: previousStart, end: previousEnd))
        }
    }

    func testSharedFiltersRatesAndDaySelectionExcludeTransfersAndUnrelatedRows() {
        let day = date(3, 10)
        let expense = tx(day, 300, currency: "EUR", converted: Money(minorUnits: 400, currencyCode: "USD"))
        let income = tx(day, 900, .income)
        let snapshot = report([
            tx(date(2, 10), 100), tx(date(2, 11), 300, categoryID: UUID()), tx(date(2, 13), 500),
            tx(date(2, 9), 50, accountID: UUID()), tx(date(2, 8), 60, ledgerID: UUID()),
            expense, income, tx(day, 2000, .transfer), tx(day, 50, ledgerID: UUID()),
            tx(day, 200, accountID: UUID()), tx(date(3, 13), 50), tx(date(3, 11), 400, categoryID: UUID())
        ])
        XCTAssertEqual(snapshot.summary.expense.minorUnits, 800)
        XCTAssertEqual(snapshot.previousSummary?.expense.minorUnits, 400)
        XCTAssertEqual(snapshot.expenses.first { $0.id == category }?.percentagePointChange, 25)
        XCTAssertEqual(snapshot.expenses.first { $0.id != category }?.percentagePointChange, 50)
        XCTAssertNil(snapshot.income.first?.percentagePointChange)
        XCTAssertEqual(snapshot.trend.count, 12)
        XCTAssertEqual(InsightsTrendMode.expense.maximum(snapshot.trend), 400)
        XCTAssertEqual(InsightsTrendMode.income.maximum(snapshot.trend), 900)
        XCTAssertEqual(InsightsTrendMode.both.maximum(snapshot.trend), 900)
        XCTAssertEqual(InsightsTrendMode.expense.transactions(on: day, from: snapshot.transactions, calendar: calendar), [expense])
        XCTAssertEqual(InsightsTrendMode.income.transactions(on: day, from: snapshot.transactions, calendar: calendar), [income])
        XCTAssertEqual(InsightsTrendMode.both.transactions(on: day, from: snapshot.transactions, calendar: calendar).count, 2)
    }

    func testMissingRatesOnlySuppressAffectedMetricsAndFreeTierSkipsComparisons() {
        let rows = [tx(date(2, 11), 1, currency: "EUR"), tx(date(3, 1), 42)]
        let snapshot = report(rows)
        XCTAssertTrue(snapshot.previousRateMissing)
        XCTAssertNil(snapshot.previousSummary)
        XCTAssertFalse(snapshot.currentRateMissing)
        XCTAssertEqual(snapshot.trend.first?.expense.minorUnits, 42)
        XCTAssertNil(snapshot.expenses.first?.percentagePointChange)
        let free = report(rows, compare: false)
        XCTAssertFalse(free.previousRateMissing)
        XCTAssertNil(free.previousSummary)
        XCTAssertNil(free.previousInterval)
        let unavailable = report(rows + [tx(date(3, 11), 1, currency: "EUR")])
        XCTAssertTrue(unavailable.currentRateMissing)
        XCTAssertTrue(unavailable.trend.isEmpty)
        XCTAssertTrue(unavailable.expenses.isEmpty)
        XCTAssertNil(unavailable.previousSummary)
    }

    func testEmptyPeriodHasZeroDaysAndNonZeroChartDenominator() {
        let snapshot = report([])
        XCTAssertEqual(snapshot.trend.count, 12)
        XCTAssertTrue(snapshot.trend.allSatisfy { $0.expense.minorUnits == 0 })
        XCTAssertEqual(InsightsTrendMode.both.maximum(snapshot.trend), 1)
        XCTAssertTrue(snapshot.expenses.isEmpty)
    }
}
