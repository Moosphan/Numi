import XCTest
@testable import NumiCore

final class BudgetOutlookTests: XCTestCase {
    private let calendar = Calendar(identifier: .gregorian)
    private func date(_ day: Int) -> Date {
        calendar.date(from: DateComponents(year: 2024, month: 2, day: day))!
    }
    private func money(_ units: Int64) -> Money { Money(minorUnits: units, currencyCode: "JPY") }

    func testPaceUsesLocalCalendarAndExclusiveEnd() throws {
        let transactions = [Transaction(type: .expense, amount: money(100), occurredAt: date(10)),
                            Transaction(type: .expense, amount: money(500), occurredAt: date(20)),
                            Transaction(type: .expense, amount: money(500), occurredAt: date(30))]
        let outlook = try BudgetOutlook(period: .month, amount: money(500), records: transactions,
                                        today: date(10), calendar: calendar)
        XCTAssertEqual(outlook.daysRemaining, 20)
        XCTAssertEqual(outlook.status.dailySuggestion.minorUnits, 20)
        XCTAssertEqual(outlook.projectedBalance?.minorUnits, 210)
        XCTAssertEqual(outlook.timeProgress, 10 / 29.0, accuracy: 0.001)
    }

    func testLastDayEmptyAndOverBudget() throws {
        let empty = try BudgetOutlook(period: .month, amount: money(100), records: [], today: date(29), calendar: calendar)
        XCTAssertEqual(empty.daysRemaining, 1)
        XCTAssertEqual(empty.projectedBalance, money(100))
        let over = try BudgetOutlook(period: .month, amount: money(100),
            records: [Transaction(type: .expense, amount: money(150), occurredAt: date(1))],
            today: date(29), calendar: calendar)
        XCTAssertEqual(over.status.dailySuggestion, money(0))
        XCTAssertEqual(over.projectedBalance, money(-50))
    }

    func testUnknownRatesDoNotBecomeZeroSpend() {
        let foreign = Transaction(type: .expense, amount: .init(minorUnits: 200, currencyCode: "USD"), occurredAt: date(1))
        XCTAssertThrowsError(try BudgetOutlook(period: .month, amount: money(500),
            records: [foreign], today: date(10), calendar: calendar))
    }
}
