import XCTest
import NumiCore
@testable import NumiPersistence

final class ShortcutSafetyTests: XCTestCase {
    @MainActor private func withStore(_ body: (SwiftDataBookkeepingStore, URL) throws -> Void) throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("Test.store")
        let store = try SwiftDataBookkeepingStore(storeURL: url)
        try store.seedDefaultsIfNeeded()
        try body(store, url)
    }

    @MainActor func testUnresolvedOrAmbiguousAccountNeverChangesBalance() throws {
        try withStore { store, url in
            for _ in 0..<2 {
                _ = try store.createAccount(name: "Daily", type: .other, balance: .zero(currencyCode: "CNY"))
            }
            _ = try store.createAccount(name: "Secret", type: .other, balance: .zero(currencyCode: "CNY"), isHidden: true)
            let service = TransactionService(storeURL: url)
            for name in ["Missing", "Daily", "Secret", "Cas", " "] {
                XCTAssertThrowsError(try service.createTransaction(from: .init(type: .expense, amount: 12, categoryName: "餐饮", accountName: name)))
            }
            let reopened = try SwiftDataBookkeepingStore(storeURL: url)
            XCTAssertTrue(reopened.visibleTransactions.isEmpty)
            XCTAssertTrue(reopened.accounts.allSatisfy { $0.balance.minorUnits == 0 })
        }
    }

    @MainActor func testInvalidAmountsAndIncompleteTransfersAreNotWritten() throws {
        try withStore { store, url in
            let service = TransactionService(storeURL: url)
            for amount: Decimal in [0, -2] {
                XCTAssertThrowsError(try service.createTransaction(from: .init(type: .income, amount: amount, categoryName: "工资")))
            }
            for target in store.accounts {
                XCTAssertThrowsError(try service.createTransaction(from: .init(type: .transfer, amount: 50, categoryName: "", targetAccountName: target.name)))
            }
            XCTAssertTrue(try SwiftDataBookkeepingStore(storeURL: url).visibleTransactions.isEmpty)
        }
    }

    @MainActor func testTransferChangesBothBalancesOnce() throws {
        try withStore { store, url in
            let service = TransactionService(storeURL: url)
            let draft = try service.preview(.init(type: .transfer, amount: 20, categoryName: "", accountName: "Cash", targetAccountName: "银行卡"))
            XCTAssertTrue(store.visibleTransactions.isEmpty)
            try service.createTransaction(confirming: draft)
            let reopened = try SwiftDataBookkeepingStore(storeURL: url)
            XCTAssertEqual(reopened.visibleTransactions.count, 1)
            XCTAssertNil(reopened.visibleTransactions.first?.categoryID)
            XCTAssertEqual(reopened.accounts.first { $0.id == draft.accountID }?.balance.minorUnits, -2000)
            XCTAssertEqual(reopened.accounts.first { $0.id == draft.targetID }?.balance.minorUnits, 2000)
        }
    }

    @MainActor func testRecheckSelectionAccountAndCategoryAtConfirmation() throws {
        try withStore { store, _ in
            let original = try XCTUnwrap(store.ledgers.first)
            let other = try store.createLedger(name: "Other", currencyCode: "CNY")
            var selection = original.id
            let service = TransactionService(store: store, storageMode: .sharedAppGroup) { selection }
            let draft = try service.preview(.init(type: .expense, amount: 28, categoryName: "Dining"))
            selection = other.id
            XCTAssertThrowsError(try service.createTransaction(confirming: draft))
            selection = UUID()
            XCTAssertThrowsError(try service.createTransaction(confirming: draft))
            selection = original.id
            XCTAssertThrowsError(try service.preview(.init(type: .income, amount: 28, categoryName: "Dining")))
            _ = try store.updateAccountVisibility(id: draft.accountID, isHidden: true)
            XCTAssertThrowsError(try service.createTransaction(confirming: draft))
            XCTAssertTrue(store.visibleTransactions.isEmpty)
        }
    }

    @MainActor func testTargetOverflowRollsBackEntireTransfer() throws {
        try withStore { store, url in
            _ = try store.createAccount(name: "Full", type: .other, balance: Money(minorUnits: .max, currencyCode: "CNY"))
            let service = TransactionService(storeURL: url)
            XCTAssertThrowsError(try service.createTransaction(from: .init(type: .transfer, amount: 1, categoryName: "", accountName: "Cash", targetAccountName: "Full")))
            let reopened = try SwiftDataBookkeepingStore(storeURL: url)
            XCTAssertTrue(reopened.visibleTransactions.isEmpty)
            XCTAssertEqual(reopened.accounts.first { $0.type == .cash }?.balance.minorUnits, 0)
            XCTAssertEqual(reopened.accounts.first { $0.name == "Full" }?.balance.minorUnits, .max)
        }
    }
}
