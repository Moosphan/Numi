import XCTest
import NumiCore
@testable import NumiPersistence

@MainActor
final class BackupIntegrityTests: XCTestCase {
    func testDeletedExpenseStaysDeletedAfterExportAndRestore() throws {
        let store = try SwiftDataBookkeepingStore(inMemory: true)
        try store.seedDefaultsIfNeeded()
        let ledger = try XCTUnwrap(store.ledgers.first)
        let cash = try XCTUnwrap(store.accounts.first)
        func spend(_ units: Int64) throws -> Transaction {
            try store.createTransaction(type: .expense, amount: Money(minorUnits: units, currencyCode: ledger.currencyCode),
                                        categoryID: nil, accountID: cash.id, ledgerID: ledger.id, note: "test")
        }
        let removed = try spend(200)
        let kept = try spend(300)
        try store.softDeleteTransaction(id: removed.id)
        let snapshot = store.exportSnapshot()
        XCTAssertEqual(snapshot.transactions.map(\.id), [kept.id])
        XCTAssertFalse(NumiCSVExporter.exportTransactions(snapshot.transactions).contains(removed.id.uuidString))
        try store.importSnapshot(snapshot)
        XCTAssertEqual(store.visibleTransactions.map(\.id), [kept.id])
        XCTAssertEqual(store.accounts.first(where: { $0.id == cash.id })?.balance.minorUnits, cash.balance.minorUnits - 300)
    }

    func testDuplicateAccountDoesNotReplaceExistingData() throws {
        let store = try SwiftDataBookkeepingStore(inMemory: true)
        try store.seedDefaultsIfNeeded()
        let accounts = store.accounts
        var damaged = store.exportSnapshot()
        damaged.accounts.append(try XCTUnwrap(accounts.first))
        XCTAssertThrowsError(try store.importSnapshot(damaged))
        XCTAssertEqual(store.accounts, accounts)
    }
}
