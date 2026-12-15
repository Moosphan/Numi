import XCTest
import NumiCore
import NumiPersistence

final class LedgerConversionTests: XCTestCase {
    @MainActor func testCorrectionPreservesAccountAndPersistsToBackup() throws {
        let store = try SwiftDataBookkeepingStore(inMemory: true)
        try DemoDataSeeder.seed(profile: .foreignExpense, into: store, resetBeforeSeeding: false)
        let original = try XCTUnwrap(store.visibleTransactions.first)
        let balances = store.accounts
        let history = ExchangeRateHistory(snapshots: [
            .init(baseCode: "USD", rates: ["USD": 1, "CNY": 7], effectiveDate: original.occurredAt)
        ])
        let fixed = Money(minorUnits: 8925, currencyCode: "CNY")
        XCTAssertEqual(LedgerConversion(original, currencyCode: "CNY", history: nil), .unavailable)
        XCTAssertEqual(LedgerConversion(original, currencyCode: "CNY", history: history),
                       .historical(Money(minorUnits: 8750, currencyCode: "CNY"), effectiveDate: original.occurredAt))
        try store.setLedgerConversion(fixed, for: original, ledgerCurrency: "CNY")
        let revised = try XCTUnwrap(store.visibleTransaction(id: original.id))
        XCTAssertEqual(LedgerConversion(revised, currencyCode: "CNY", history: history), .fixed(fixed))
        XCTAssertEqual(revised.amount, original.amount)
        XCTAssertEqual(store.accounts, balances)
        XCTAssertEqual(try TransactionSummary.monthly(transactions: store.visibleTransactions, currencyCode: "CNY",
                                                      exchangeRateHistory: history).expense, fixed)

        XCTAssertEqual(try BudgetSpendingCalculator.spending(from: [revised], currencyCode: "CNY",
                                                             exchangeRateHistory: history), fixed)
        XCTAssertEqual(try CategoryDistribution.expense(transactions: [revised], currencyCode: "CNY",
                                                        exchangeRateHistory: history).first?.amount, fixed)
        let interval = try XCTUnwrap(Calendar.current.dateInterval(of: .day, for: revised.occurredAt))
        XCTAssertEqual(try CashflowTrend.daily(transactions: [revised], interval: interval, currencyCode: "CNY",
                                               exchangeRateHistory: history, calendar: .current).first?.expense, fixed)

        let data = try NumiJSONExporter.exportSnapshot(from: store.exportSnapshot())
        let backup = try NumiJSONExporter.importSnapshot(from: data)
        try backup.validateForRestore()
        XCTAssertEqual(backup.transactions.first?.convertedAmountAtRecord, fixed)
        XCTAssertTrue(NumiCSVExporter.exportTransactions([revised]).contains("89.25,CNY"))

        XCTAssertThrowsError(try store.setLedgerConversion(nil, for: original, ledgerCurrency: "CNY"))
        try store.setLedgerConversion(nil, for: revised, ledgerCurrency: "CNY")
        XCTAssertEqual(store.visibleTransactions, [original])
        XCTAssertEqual(store.accounts, balances)
    }

    @MainActor func testRejectsInvalidAmountsObsoleteCurrencyAndDeletedRows() throws {
        let store = try SwiftDataBookkeepingStore(inMemory: true)
        try DemoDataSeeder.seed(profile: .foreignExpense, into: store, resetBeforeSeeding: false)
        let transaction = try XCTUnwrap(store.visibleTransactions.first)
        let revision = store.changeRevision
        for amount in [Money.zero(currencyCode: "CNY"), .init(minorUnits: -100, currencyCode: "CNY"),
                       .init(minorUnits: 1, currencyCode: "EUR")] {
            XCTAssertThrowsError(try store.setLedgerConversion(amount, for: transaction, ledgerCurrency: "CNY"))
        }
        XCTAssertThrowsError(try store.setLedgerConversion(nil, for: transaction, ledgerCurrency: "EUR"))
        XCTAssertEqual(store.changeRevision, revision)
        try store.softDeleteTransaction(id: transaction.id)
        XCTAssertThrowsError(try store.setLedgerConversion(.init(minorUnits: 100, currencyCode: "CNY"),
                                                           for: transaction, ledgerCurrency: "CNY"))
        XCTAssertNil(store.allTransactions.first?.convertedAmountAtRecord)
    }
}
