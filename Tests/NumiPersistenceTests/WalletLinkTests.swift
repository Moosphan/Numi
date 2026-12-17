import XCTest
import NumiCore
@testable import NumiPersistence

final class WalletLinkTests: XCTestCase {
    @MainActor
    func testPlanDebitLinksWithoutASecondChargeAndUndoRestoresSnapshot() throws {
        let db = try SwiftDataBookkeepingStore(inMemory: true)
        try db.seedDefaultsIfNeeded()
        let account = try XCTUnwrap(db.accounts.first)
        let ledger = try XCTUnwrap(db.ledgers.first)
        let cost = Money(minorUnits: 2000, currencyCode: ledger.currencyCode)
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let sub = Subscription(ledgerID: ledger.id, name: "Netflix", amount: cost, cycle: .monthly,
                               accountID: account.id, nextBillingDate: now, note: "Family")
        try db.createSubscription(sub)
        let tx = try XCTUnwrap(db.recordNextSubscriptionBilling(id: sub.id, asOf: now))
        let backup = db.exportSnapshot()
        let incoming = Transaction(type: .expense, amount: cost, occurredAt: now.addingTimeInterval(30),
                                   accountID: account.id, ledgerID: ledger.id, note: "Netflix")
        let index = WalletReconciliation(ledgerID: ledger.id, records: [tx], subscriptions: [sub])
        let match = try XCTUnwrap(index.matches(incoming, kind: .payment).first)
        let batch = StatementBatch(transactions: [], resolutions: [match])
        try db.applyStatement(batch)
        XCTAssertEqual(db.visibleTransactions.count, 1)
        XCTAssertEqual(db.visibleTransactions.first?.walletDebit, incoming.id)
        XCTAssertEqual(db.visibleTransactions.first?.matchedPlan, sub.id)
        XCTAssertEqual(db.accounts.first?.balance, try account.balance.subtracting(cost))
        XCTAssertThrowsError(try db.applyStatement(batch))
        XCTAssertThrowsError(try db.appendTransactions([incoming]))
        let encoded = try NumiJSONExporter.exportSnapshot(from: db.exportSnapshot())
        try db.importSnapshot(NumiJSONExporter.importSnapshot(from: encoded))
        XCTAssertEqual(db.visibleTransactions.first?.walletDebit, incoming.id)
        try db.importSnapshot(backup)
        XCTAssertEqual(db.visibleTransactions, [tx])
        _ = try db.updateTransaction(id: tx.id, type: .expense, amount: cost, categoryID: nil,
                                     accountID: account.id, note: "Changed")
        XCTAssertThrowsError(try db.applyStatement(batch))
        XCTAssertNil(db.visibleTransactions.first?.walletDebit)
    }

    @MainActor
    func testPartialRefundLimitAndTransferBothDirections() throws {
        let db = try SwiftDataBookkeepingStore(inMemory: true)
        try db.seedDefaultsIfNeeded()
        let a = try XCTUnwrap(db.accounts.first)
        let b = try XCTUnwrap(db.accounts.last)
        let ledger = try XCTUnwrap(db.ledgers.first)
        let cost = Money(minorUnits: 1000, currencyCode: ledger.currencyCode)
        let tx = try db.createTransaction(type: .expense, amount: cost, categoryID: db.categories.first?.id,
                                           accountID: a.id, ledgerID: ledger.id, note: "Store")
        let transfer = try db.createTransaction(type: .transfer, amount: cost, categoryID: nil, accountID: a.id,
                                                targetAccountID: b.id, ledgerID: ledger.id, note: "Move")
        let index = WalletReconciliation(ledgerID: ledger.id, records: db.visibleTransactions)
        func incoming(_ amount: Int64, _ type: TransactionType = .income, _ account: UUID? = nil) -> Transaction {
            Transaction(type: type, amount: Money(minorUnits: amount, currencyCode: ledger.currencyCode),
                        accountID: account ?? a.id, ledgerID: ledger.id, note: "Store")
        }
        let debit = try XCTUnwrap(index.matches(incoming(1000, .expense), kind: .transfer).first)
        let credit = try XCTUnwrap(index.matches(incoming(1000, .income, b.id), kind: .transfer).first)
        let one = try XCTUnwrap(index.matches(incoming(600), kind: .refund).first)
        let two = try XCTUnwrap(index.matches(incoming(500), kind: .refund).first)
        XCTAssertThrowsError(try db.applyStatement(StatementBatch(transactions: [], resolutions: [one, two, debit])))
        XCTAssertNil(db.visibleTransaction(id: transfer.id)?.walletDebit)
        XCTAssertEqual(db.visibleTransactions.count, 2)
        try db.applyStatement(StatementBatch(transactions: [], resolutions: [one, debit, credit]))
        XCTAssertEqual(db.visibleTransactions.count, 3)
        XCTAssertEqual(db.visibleTransaction(id: transfer.id)?.walletDebit, debit.incoming.id)
        XCTAssertEqual(db.visibleTransaction(id: transfer.id)?.walletCredit, credit.incoming.id)
        let receipt = try XCTUnwrap(db.visibleTransaction(id: one.incoming.id))
        XCTAssertEqual(receipt.refundOfTransactionID, tx.id)
        XCTAssertEqual(receipt.reportingCategory, tx.categoryID)
        XCTAssertEqual(CollectionState(expense: tx, records: db.visibleTransactions).remaining.minorUnits, 400)
        XCTAssertTrue(WalletReconciliation(ledgerID: ledger.id, records: db.visibleTransactions)
            .matches(two.incoming, kind: .refund).isEmpty)
    }
}
