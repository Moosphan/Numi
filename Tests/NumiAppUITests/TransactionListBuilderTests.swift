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

extension TransactionListBuilderTests {
    func testLocalEditUpdatesLabelsAndOrderAndRejectsUnknownSource() async throws {
        let ledger = UUID()
        let cash = Account(name: "Cash", type: .cash, balance: .zero(currencyCode: "CNY"))
        let card = Account(name: "Card", type: .creditCard, balance: .zero(currencyCode: "CNY"))
        let builder = TransactionListBuilder(categories: [], accounts: [cash, card])
        let amount = Money(minorUnits: 320, currencyCode: "CNY")
        func record(_ time: Double, id: UUID = UUID(), in book: UUID? = nil, transfer: Bool = false) -> NumiCore.Transaction {
            .init(id: id, type: transfer ? .transfer : .expense, amount: amount,
                  occurredAt: Date(timeIntervalSince1970: time), accountID: cash.id,
                  targetAccountID: transfer ? card.id : nil, ledgerID: book ?? ledger, note: "Receipt")
        }
        let records = [record(3), record(2), record(2), record(1)]
        let original = records[1]
        let rows = try await builder.prepareSearchRows(records)
        let transfer = record(2, id: original.id, transfer: true)
        let updated = try await builder.applyingEdit(transfer, to: rows)
        XCTAssertEqual(updated?.map(\.id), records.map(\.id))
        XCTAssertEqual(updated?[1].fallbackSubtitle, "\(cash.localizedDisplayName) -> \(card.localizedDisplayName)")
        XCTAssertEqual(updated?[1].transaction, transfer)
        XCTAssertEqual(rows[1].transaction, original)
        let earlier = try await builder.applyingEdit(record(0, id: original.id), to: rows)
        XCTAssertEqual(earlier?.last?.id, original.id)
        let later = try await builder.applyingEdit(record(4, id: original.id), to: rows)
        XCTAssertEqual(later?.first?.id, original.id)
        let missing = try await builder.applyingEdit(record(4), to: rows)
        let other = try await builder.applyingEdit(record(4, id: original.id, in: UUID()), to: rows)
        XCTAssertNil(missing)
        XCTAssertNil(other)
    }

    func testSingleEditInFiftyThousandRows() async throws {
        let ledger = UUID()
        let amount = Money(minorUnits: 500, currencyCode: "JPY")
        let records = (1...50_000).map { index in
            NumiCore.Transaction(type: .expense, amount: amount,
                                 occurredAt: Date(timeIntervalSince1970: -Double(index)), ledgerID: ledger)
        }
        let builder = TransactionListBuilder(categories: [], accounts: [])
        let rows = try await builder.prepareSearchRows(records)
        let previous = records[40_000]
        let edit = NumiCore.Transaction(id: previous.id, type: .expense, amount: amount,
                                        occurredAt: previous.occurredAt, ledgerID: ledger, note: "New note")
        let start = ContinuousClock.now
        let patched = try await builder.applyingEdit(edit, to: rows)
        let patchedAt = ContinuousClock.now
        var replacement = records
        replacement[40_000] = edit
        let rebuild = ContinuousClock.now
        let full = try await builder.prepareSearchRows(replacement)
        print("50k edit: patch \(patchedAt - start), full rebuild \(ContinuousClock.now - rebuild)")
        XCTAssertEqual(patched, full)
    }
}
