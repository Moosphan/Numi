import XCTest
import NumiCore
import NumiPersistence

final class TemplateRecordingTests: XCTestCase {
    @MainActor private final class Fixture {
        let store: SwiftDataBookkeepingStore
        let defaults: UserDefaults
        let suite = UUID().uuidString
        var selection: UUID
        var template: QuickTemplate
        var locked = false
        lazy var service = TransactionService(store: store, storageMode: .sharedAppGroup, defaults: defaults) { [unowned self] in selection }

        init(fixed: Bool = true, transfer: Bool = false) throws {
            defaults = UserDefaults(suiteName: suite)!
            store = try SwiftDataBookkeepingStore(inMemory: true)
            try store.seedDefaultsIfNeeded()
            selection = try XCTUnwrap(store.ledgers.first).id
            let ledger = try store.createLedger(name: "Trip", currencyCode: "CNY")
            let cash = try XCTUnwrap(store.accounts.first { $0.type == .cash })
            let bank = try XCTUnwrap(store.accounts.first { $0.type == .debitCard })
            let category = try XCTUnwrap(store.categories.first { $0.kind == .expense })
            let row = Transaction(type: transfer ? .transfer : .expense, amount: Money(minorUnits: 86750, currencyCode: "CNY"),
                                  categoryID: transfer ? nil : category.id, accountID: cash.id, targetAccountID: transfer ? bank.id : nil,
                                  ledgerID: ledger.id, note: "Trip cafe 867")
            template = QuickTemplate(record: row, name: "Morning", fixed: fixed)
            try save()
        }

        deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

        func save() throws {
            defaults.set(String(decoding: try JSONEncoder().encode([template]), as: UTF8.self), forKey: QuickTemplate.storageKey)
        }

        @discardableResult
        func run(ask: () async throws -> String = { XCTFail(); return "" },
                 confirm: (String) async throws -> Void = { _ in XCTFail() }) async throws -> String {
            try await service.recordTemplate(id: template.id, locked: { self.locked }, hideAmounts: { true }, ask: ask, confirm: confirm)
        }
    }

    @MainActor func testFixedUsesOriginalLedgerAndStopsRepeatedRuns() async throws {
        let f = try Fixture()
        XCTAssertTrue(f.service.templateChoices(locked: true).isEmpty)
        XCTAssertEqual(f.service.templateChoices(locked: false).first?.ledger, "Trip")
        try await f.run(confirm: { prompt in
            XCTAssertTrue(prompt.contains("Trip"))
            XCTAssertFalse(prompt.contains("867"))
            XCTAssertTrue(f.store.visibleTransactions.isEmpty)
        })
        let repeatMessage = try await f.run()
        XCTAssertEqual(repeatMessage, NumiLocalized.string("shortcut.repeated"))
        let tx = try XCTUnwrap(f.store.visibleTransactions.first)
        XCTAssertEqual(tx.note, "Trip cafe 867")
        XCTAssertEqual(tx.amount.minorUnits, 86750)
        XCTAssertEqual(tx.ledgerID, f.template.record.ledgerID)
        XCTAssertNotEqual(tx.ledgerID, f.selection)
        XCTAssertEqual(f.store.visibleTransactions.count, 1)
        XCTAssertEqual(f.store.accounts.first { $0.type == .cash }?.balance.minorUnits, -86750)
    }

    @MainActor func testVariableTransferRevalidatesAndCancellationDoesNotWrite() async throws {
        let f = try Fixture(fixed: false, transfer: true)
        for bad in ["", "-3", "0", "1.333", "2 3", "5 USD"] { try await f.run(ask: { bad }) }
        do {
            try await f.run(ask: { "18" }, confirm: { _ in throw CancellationError() })
            XCTFail()
        } catch is CancellationError {}
        XCTAssertTrue(f.store.visibleTransactions.isEmpty)
        try await f.run(ask: { "１２.０５" }, confirm: { _ in })
        XCTAssertEqual(f.store.accounts.first { $0.type == .cash }?.balance.minorUnits, -1205)
        XCTAssertEqual(f.store.accounts.first { $0.type == .debitCard }?.balance.minorUnits, 1205)
        XCTAssertEqual(f.store.visibleTransactions.count, 1)
    }

    @MainActor func testRemovedEditedHiddenLockedAndSwitched() async throws {
        for scenario in 0...7 {
            let f = try Fixture(fixed: scenario != 0)
            if scenario == 0 {
                try await f.run(ask: {
                    f.defaults.removeObject(forKey: QuickTemplate.storageKey)
                    return "1"
                })
            } else {
                try await f.run(confirm: { _ in
                    switch scenario {
                    case 1: f.locked = true
                    case 2: f.selection = f.template.record.ledgerID
                    case 3: f.template.fixed = false; try f.save()
                    case 4: _ = try f.store.updateAccountVisibility(id: XCTUnwrap(f.template.record.accountID), isHidden: true)
                    case 5: _ = try f.store.updateCategoryVisibility(id: XCTUnwrap(f.template.record.categoryID), isHidden: true)
                    case 6: f.defaults.set(true, forKey: "app.sync.icloudMigrationNeedsRelaunch")
                    default: f.defaults.removeObject(forKey: QuickTemplate.storageKey)
                    }
                })
            }
            XCTAssertTrue(f.store.visibleTransactions.isEmpty)
            f.locked = true
            try await f.run()
        }
    }

    @MainActor func testSecondConfirmationCannotDoublePost() async throws {
        let f = try Fixture()
        try await f.run(confirm: { _ in
            try await f.run(confirm: { _ in })
        })
        XCTAssertEqual(f.store.visibleTransactions.count, 1)
    }

    @MainActor func testArchiveDuringConfirmationInvalidatesTemplateUntilRestored() async throws {
        let f = try Fixture()
        let id = f.template.record.ledgerID
        try await f.run(confirm: { _ in
            try f.store.setLedgerArchived(true, id: id, currentID: f.selection)
        })
        XCTAssertTrue(f.store.visibleTransactions.isEmpty)
        XCTAssertTrue(f.service.templateChoices(locked: false).isEmpty)
        try f.store.setLedgerArchived(false, id: id, currentID: f.selection)
        XCTAssertEqual(f.service.templateChoices(locked: false).first?.id, f.template.id)
    }
}
