import XCTest
import NumiCore
import NumiAppUI

final class TransactionListBuilderTests: XCTestCase {
    func testFiftyThousandRecords() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let ledger = UUID()
        let category = Category(kind: .expense, name: "Lunch", icon: "fork", sortOrder: 0)
        let amount = Money(minorUnits: 1200, currencyCode: "JPY")
        let cash = Account(name: "Wallet", type: .cash, balance: amount)
        let bank = Account(name: "Card", type: .debitCard, balance: amount)
        let accounts = [cash, bank]
        let records = (0..<50_000).map { i in
            let transfer = i.isMultiple(of: 10)
            return NumiCore.Transaction(
                type: transfer ? .transfer : .expense, amount: amount,
                occurredAt: Date(timeIntervalSince1970: Double(i / 200 * 86400 + i % 200)),
                categoryID: transfer ? nil : category.id, accountID: cash.id,
                targetAccountID: transfer ? bank.id : nil, ledgerID: ledger
            )
        }
        let start = ContinuousClock.now
        let home = TransactionListBuilder(categories: [category], accounts: accounts).summaryAndSections(
            records, currencyCode: "JPY", history: ExchangeRateHistory(), calendar: calendar)
        let searched = ContinuousClock.now
        let rows = TransactionListBuilder(categories: [category], accounts: accounts).searchRows(records, ledgerID: ledger)
        let quick = ContinuousClock.now
        let draft = RecordShortcut.latestExpenseDraft(in: records, ledgerID: ledger, categories: [category], accounts: accounts)
        print("50k records: home \(searched - start), search rows \(quick - searched), quick entry \(ContinuousClock.now - quick)")
        XCTAssertEqual(home.summary.recordCount, 50_000)
        XCTAssertEqual(home.summary.expense.minorUnits, 45_000 * 1200)
        XCTAssertFalse(home.hasUnavailableHistoricalRate)
        XCTAssertEqual(home.sections.count, 250)
        XCTAssertTrue(home.sections.allSatisfy { $0.rows.count == 200 && $0.dailyExpense?.minorUnits == 180 * 1200 })
        XCTAssertEqual(home.sections.first?.rows.first?.id, records.last?.id)
        XCTAssertEqual(home.sections.first?.rows.first?.fallbackCategoryName, category.localizedDisplayName)
        XCTAssertEqual(rows.count, 50_000)
        XCTAssertEqual(rows.first?.id, records.last?.id)
        XCTAssertEqual(rows.last?.fallbackSubtitle, "\(cash.localizedDisplayName) -> \(bank.localizedDisplayName)")
        XCTAssertEqual(draft?.categoryID, category.id)
        XCTAssertEqual(draft?.amount, .zero(currencyCode: "JPY"))
    }

    func testLatestExpenseSkipsUnavailableAccountsAndOtherLedgers() {
        let ledger = UUID()
        let category = Category(kind: .expense, name: "Lunch", icon: "fork", sortOrder: 0)
        let amount = Money(minorUnits: 1200, currencyCode: "JPY")
        let cash = Account(name: "Wallet", type: .cash, balance: amount)
        let bank = Account(name: "Card", type: .debitCard, balance: amount)
        var hidden = Account(name: "Old", type: .cash, balance: amount)
        hidden.isHidden = true
        func record(_ second: Double, _ account: Account, _ id: UUID) -> NumiCore.Transaction {
            .init(type: .expense, amount: amount, occurredAt: Date(timeIntervalSince1970: second),
                  categoryID: category.id, accountID: account.id, ledgerID: id)
        }
        let records = [record(3, hidden, ledger), record(2, cash, ledger), record(4, bank, UUID()), record(1, bank, ledger)]
        let draft = RecordShortcut.latestExpenseDraft(in: records, ledgerID: ledger,
                                                      categories: [category], accounts: [cash, bank, hidden])
        XCTAssertEqual(draft?.accountID, cash.id)
        XCTAssertNil(RecordShortcut.latestExpenseDraft(in: records, ledgerID: ledger, categories: [category], accounts: [hidden]))
        let builder = TransactionListBuilder(categories: [], accounts: [])
        XCTAssertEqual(builder.searchRows(records, ledgerID: ledger).map(\.id), [records[0].id, records[1].id, records[3].id])
    }
}
