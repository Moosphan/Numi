import XCTest
import NumiCore
import NumiPersistence

final class SplitExpenseTests: XCTestCase {
    private func money(_ units: Int64) -> Money { Money(minorUnits: units, currencyCode: "CNY") }

    func testExactRemainderAndInvalidParts() throws {
        let account = UUID(), category = UUID()
        func part(_ value: Money?, collect: Bool = false) -> SplitExpense.Part {
            .init(accountID: account, categoryID: category, amount: value, collect: collect)
        }
        func make(_ parts: [SplitExpense.Part]) -> SplitExpense? {
            SplitExpense(ledgerID: UUID(), total: money(100), date: Date(), note: "", parts: parts)
        }
        let split = try XCTUnwrap(make([part(money(33)), part(money(33)), part(nil)]))
        XCTAssertEqual(split.rows.map(\.amount), [money(33), money(33), money(34)])
        XCTAssertNil(make([part(nil), part(nil)]))
        XCTAssertNil(make([part(money(100)), part(nil)]))
        XCTAssertNil(make([part(money(-1)), part(nil)]))
        XCTAssertNil(make([part(Money(minorUnits: 1, currencyCode: "JPY")), part(nil)]))
        XCTAssertNil(make([part(money(20), collect: true), part(nil, collect: true)]))
    }

    @MainActor func testBudgetBackupsDeleteAndPartialReceipts() throws {
        let store = try SwiftDataBookkeepingStore(inMemory: true)
        try store.seedDefaultsIfNeeded()
        let ledger = try XCTUnwrap(store.defaultLedger())
        let categories = store.categories.filter { $0.kind == .expense }
        let a = store.accounts[0], b = store.accounts[1]
        let split = try XCTUnwrap(SplitExpense(ledgerID: ledger.id, total: money(9999), date: Date(), note: "Pizza", parts: [
            .init(accountID: a.id, categoryID: categories[0].id, amount: money(3000)),
            .init(accountID: b.id, categoryID: categories[1].id, amount: money(2000)),
            .init(accountID: b.id, categoryID: categories[0].id, amount: nil, collect: true)
        ]))
        let head = try store.createSplit(split)
        XCTAssertThrowsError(try store.createSplit(split))
        XCTAssertEqual(store.visibleTransactions.count, 3)
        func balance(_ id: UUID) -> Money? { store.accounts.first { $0.id == id }?.balance }
        XCTAssertEqual(balance(a.id), money(-3000))
        XCTAssertEqual(balance(b.id), money(-6999))
        let advance = try XCTUnwrap(split.rows.last)
        try store.softDeleteTransaction(id: head.id)
        XCTAssertTrue(store.visibleTransactions.isEmpty)
        XCTAssertEqual(balance(a.id), money(0))
        XCTAssertEqual(balance(b.id), money(0))
        try store.restoreTransaction(id: advance.id)
        XCTAssertEqual(balance(b.id), money(-6999))
        func receive(_ units: Int64) throws {
            try store.updateCollection(expenseID: advance.id, action: .receive(account: b.id, amount: money(units)))
        }
        try receive(2000)
        XCTAssertThrowsError(try receive(3000))
        XCTAssertThrowsError(try receive(0))
        XCTAssertThrowsError(try store.softDeleteTransaction(id: head.id))
        XCTAssertThrowsError(try store.updateCollection(expenseID: advance.id, action: .clear))
        let bytes = try JSONEncoder().encode(store.exportSnapshot())
        try store.importSnapshot(JSONDecoder().decode(BookkeepingSnapshot.self, from: bytes))
        XCTAssertEqual(store.visibleTransactions.filter { $0.splitID == head.splitID }.count, 3)
        XCTAssertEqual(CollectionState(expense: advance, records: store.visibleTransactions).remaining, money(2999))
        try receive(2999)
        XCTAssertThrowsError(try receive(1))
        XCTAssertEqual(balance(b.id), money(-2000))
        let all = store.visibleTransactions
        let summary = try TransactionSummary.monthly(transactions: all, currencyCode: "CNY")
        XCTAssertEqual(summary.expense, money(5000))
        XCTAssertEqual(summary.income, money(0))
        XCTAssertEqual(try BudgetSpendingCalculator.spending(from: all, currencyCode: "CNY"), money(5000))
        XCTAssertEqual(try BudgetSpendingCalculator.spending(from: all, categoryID: categories[0].id, currencyCode: "CNY"), money(3000))
        XCTAssertEqual(try BudgetSpendingCalculator.spending(from: all, accountID: b.id, currencyCode: "CNY"), money(2000))
        let receipt = try XCTUnwrap(all.first { $0.type == .income })
        try store.softDeleteTransaction(id: receipt.id)
        try receive(receipt.amount.minorUnits)
        XCTAssertThrowsError(try store.restoreTransaction(id: receipt.id))
        var broken = store.exportSnapshot()
        broken.transactions.removeAll { $0.splitID != nil && $0.id != head.id }
        XCTAssertThrowsError(try store.importSnapshot(broken))
        XCTAssertEqual(store.visibleTransactions.count, 5)
    }

    @MainActor func testFailedDeleteAndRestoreCannotPartiallyChangeBalances() throws {
        let store = try SwiftDataBookkeepingStore(inMemory: true)
        try store.seedDefaultsIfNeeded()
        let first = store.accounts[0], second = store.accounts[1]
        let category = try XCTUnwrap(store.categories.first { $0.kind == .expense })
        let split = try XCTUnwrap(SplitExpense(ledgerID: store.ledgers[0].id, total: money(200), date: Date(), note: "", parts: [
            .init(accountID: first.id, categoryID: category.id, amount: money(100)),
            .init(accountID: second.id, categoryID: category.id, amount: nil)
        ]))
        let head = try store.createSplit(split)
        func setSecond(_ value: Int64) throws {
            try store.updateAccount(id: second.id, name: second.name, type: second.type, balance: money(value),
                                    isIncludedInAssets: true, isHidden: false)
        }
        try setSecond(.max)
        XCTAssertThrowsError(try store.softDeleteTransaction(id: head.id))
        XCTAssertEqual(store.accounts.first { $0.id == first.id }?.balance, money(-100))
        XCTAssertEqual(store.visibleTransactions.count, 2)
        try setSecond(-100)
        try store.softDeleteTransaction(id: head.id)
        try setSecond(.min)
        XCTAssertThrowsError(try store.restoreTransaction(id: head.id))
        XCTAssertEqual(store.accounts.first { $0.id == first.id }?.balance, money(0))
        XCTAssertTrue(store.visibleTransactions.isEmpty)
    }

    @MainActor func testNewPaymentRequiresLiveAccountsAndUndoPreservesDeletedAccount() throws {
        let store = try SwiftDataBookkeepingStore(inMemory: true)
        try store.seedDefaultsIfNeeded()
        let a = store.accounts[0], b = store.accounts[1]
        let category = try XCTUnwrap(store.categories.first { $0.kind == .expense })
        let split = try XCTUnwrap(SplitExpense(ledgerID: store.ledgers[0].id, total: money(15), date: Date(), note: "", parts: [
            .init(accountID: a.id, categoryID: category.id, amount: money(10)),
            .init(accountID: b.id, categoryID: category.id, amount: nil)
        ]))
        try store.updateAccountVisibility(id: b.id, isHidden: true)
        XCTAssertThrowsError(try store.createSplit(split))
        XCTAssertTrue(store.visibleTransactions.isEmpty)
        try store.updateAccountVisibility(id: b.id, isHidden: false)
        let payment = try store.createSplit(split)
        try store.deleteAccount(id: b.id)
        try store.softDeleteTransaction(id: payment.id)
        XCTAssertEqual(store.accounts.first { $0.id == a.id }?.balance, money(0))
        try store.restoreTransaction(id: payment.id)
        XCTAssertEqual(store.accounts.first { $0.id == a.id }?.balance, money(-10))
        XCTAssertNil(store.accounts.first { $0.id == b.id })
    }

    @MainActor func testRollbackIfSecondDebitOverflows() throws {
        let store = try SwiftDataBookkeepingStore(inMemory: true)
        try store.seedDefaultsIfNeeded()
        let first = try XCTUnwrap(store.accounts.first)
        let last = try store.createAccount(name: "Limit", type: .cash, balance: money(.min))
        let category = try XCTUnwrap(store.categories.first { $0.kind == .expense })
        let split = try XCTUnwrap(SplitExpense(ledgerID: store.ledgers[0].id, total: money(2), date: Date(), note: "", parts: [
            .init(accountID: first.id, categoryID: category.id, amount: money(1)),
            .init(accountID: last.id, categoryID: category.id, amount: nil)
        ]))
        XCTAssertThrowsError(try store.createSplit(split))
        XCTAssertTrue(store.visibleTransactions.isEmpty)
        XCTAssertEqual(store.accounts.first { $0.id == first.id }?.balance, first.balance)
    }
}
