import XCTest
@testable import NumiCore

final class LedgerStatisticsTests: XCTestCase {
    private let ledger = Ledger(name: "Travel", currencyCode: "JPY")
    private let date = Date(timeIntervalSince1970: 1_700_000_000)

    func testCurrentLedgerUsesCapturedAndHistoricalAmountsForBothAverageAndRanking() {
        let food = UUID()
        let travel = UUID()
        let yesterday = date.addingTimeInterval(-86_400)
        let history = ExchangeRateHistory(snapshots: [
            ExchangeRateSnapshot(baseCode: "USD", rates: ["USD": 1, "JPY": 150], effectiveDate: yesterday),
            ExchangeRateSnapshot(baseCode: "USD", rates: ["USD": 1, "JPY": 170], effectiveDate: date)
        ])
        let stats = LedgerStatistics(ledger: ledger, transactions: [
            Transaction(type: .expense, amount: Money(minorUnits: 100, currencyCode: "USD"),
                        occurredAt: date, categoryID: food, ledgerID: ledger.id,
                        convertedAmountAtRecord: Money(minorUnits: 141, currencyCode: "JPY")),
            Transaction(type: .expense, amount: Money(minorUnits: 100, currencyCode: "USD"),
                        occurredAt: yesterday, categoryID: food, ledgerID: ledger.id,
                        convertedAmountAtRecord: Money(minorUnits: 720, currencyCode: "CNY")),
            Transaction(type: .expense, amount: Money(minorUnits: 280, currencyCode: "JPY"),
                        occurredAt: date, categoryID: travel, ledgerID: ledger.id),
            Transaction(type: .expense, amount: Money(minorUnits: 900, currencyCode: "EUR"),
                        occurredAt: .distantPast, categoryID: travel, ledgerID: UUID())
        ], exchangeRateHistory: history)

        XCTAssertEqual(stats.recordCount, 3)
        XCTAssertEqual(stats.recordDays, 2)
        XCTAssertEqual(stats.averageDailyExpense, Money(minorUnits: 286, currencyCode: "JPY"))
        XCTAssertEqual(stats.topExpenseCategoryID, food)
        XCTAssertFalse(stats.hasUnavailableHistoricalRate)
    }

    func testMissingRateForUncategorizedExpensePreventsPartialResultsButKeepsActivity() {
        let history = ExchangeRateHistory(snapshots: [
            ExchangeRateSnapshot(baseCode: "USD", rates: ["USD": 1, "JPY": 150], effectiveDate: date)
        ])
        let stats = LedgerStatistics(ledger: ledger, transactions: [
            Transaction(type: .expense, amount: Money(minorUnits: 500, currencyCode: "JPY"),
                        occurredAt: date, categoryID: UUID(), ledgerID: ledger.id),
            Transaction(type: .expense, amount: Money(minorUnits: 100, currencyCode: "USD"),
                        occurredAt: date.addingTimeInterval(-86_400), ledgerID: ledger.id),
            Transaction(type: .income, amount: Money(minorUnits: 100, currencyCode: "JPY"),
                        occurredAt: date, ledgerID: ledger.id)
        ], exchangeRateHistory: history, now: date)
        XCTAssertTrue(stats.hasUnavailableHistoricalRate)
        XCTAssertNil(stats.averageDailyExpense)
        XCTAssertNil(stats.topExpenseCategoryID)
        XCTAssertEqual(stats.recordCount, 3)
        XCTAssertEqual(stats.recordDays, 2)
        XCTAssertEqual(stats.streakDays, 2)
    }

    func testRecordDaysIncludeIncomeAndTransfersAndStreakUsesLocalDaysAcrossDST() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let today = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 9, hour: 1)))
        let transactions = [
            Transaction(type: .transfer, amount: Money(minorUnits: 1_000, currencyCode: "GBP"),
                        occurredAt: today.addingTimeInterval(-7_200), ledgerID: ledger.id),
            Transaction(type: .income, amount: Money(minorUnits: 2_000, currencyCode: "GBP"),
                        occurredAt: today, ledgerID: ledger.id),
            Transaction(type: .expense, amount: Money(minorUnits: 300, currencyCode: "JPY"),
                        occurredAt: today.addingTimeInterval(-48 * 3_600), ledgerID: ledger.id)
        ]
        func statistics(after days: Int) throws -> LedgerStatistics {
            let now = try XCTUnwrap(calendar.date(byAdding: .day, value: days, to: today))
            return LedgerStatistics(ledger: ledger, transactions: transactions, exchangeRateHistory: .init(),
                                    now: now, calendar: calendar)
        }
        let stats = try statistics(after: 0)
        XCTAssertEqual(stats.recordDays, 3)
        XCTAssertEqual(stats.recordCount, 3)
        XCTAssertEqual(stats.averageDailyExpense, Money(minorUnits: 100, currencyCode: "JPY"))
        XCTAssertFalse(stats.hasUnavailableHistoricalRate)
        XCTAssertEqual(stats.streakDays, 3)
        XCTAssertEqual(try statistics(after: 1).streakDays, 3)
        XCTAssertEqual(try statistics(after: 2).streakDays, 0)
    }

    func testTransferOnlyLedgerNeedsNoRateAndHasNoSpending() {
        let stats = LedgerStatistics(ledger: ledger, transactions: [
            Transaction(type: .transfer, amount: Money(minorUnits: 100, currencyCode: "USD"),
                        occurredAt: date, ledgerID: ledger.id)
        ], exchangeRateHistory: .init(), now: date)
        XCTAssertEqual(stats.recordDays, 1)
        XCTAssertEqual(stats.recordCount, 1)
        XCTAssertEqual(stats.streakDays, 1)
        XCTAssertEqual(stats.averageDailyExpense, .zero(currencyCode: "JPY"))
        XCTAssertNil(stats.topExpenseCategoryID)
        XCTAssertFalse(stats.hasUnavailableHistoricalRate)
    }

    func testEmptyLedgerAndNoSelectionNeverUseOtherLedgerAmounts() {
        let records = [Transaction.sample(type: .expense, amount: Money(minorUnits: 300, currencyCode: "CNY"))]
        let empty = LedgerStatistics(ledger: ledger, transactions: records, exchangeRateHistory: .init())
        XCTAssertEqual(empty.averageDailyExpense, .zero(currencyCode: "JPY"))
        XCTAssertNil(empty.topExpenseCategoryID)
        XCTAssertEqual(empty.recordCount, 0)
        XCTAssertEqual(empty.recordDays, 0)
        XCTAssertEqual(empty.streakDays, 0)
        XCTAssertFalse(empty.hasUnavailableHistoricalRate)

        let unselected = LedgerStatistics(ledger: nil, transactions: records, exchangeRateHistory: .init())
        XCTAssertNil(unselected.averageDailyExpense)
        XCTAssertEqual(unselected.recordCount, 0)
        XCTAssertFalse(unselected.hasUnavailableHistoricalRate)
    }
}
