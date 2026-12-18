import XCTest
import NumiCore
import SwiftData
@testable import NumiPersistence

final class LedgerOrganizationTests: XCTestCase {
    // The pre-archive SwiftData table, including its original uniqueness constraint.
    enum Legacy {
        @Model final class LedgerEntity {
            @Attribute(.unique) var id: UUID
            var name: String
            var builtInKey: String?
            var currencyCode: String

            init(_ ledger: Ledger) {
                id = ledger.id
                name = ledger.name
                currencyCode = ledger.currencyCode
            }
        }
    }

    @MainActor
    func testExistingDatabaseMigratesWithHistoryAndReopensAfterArchive() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("Numi.store")
        let home = Ledger(name: "Home", currencyCode: "CNY")
        let trip = Ledger(name: "Travel", currencyCode: "CNY")
        let rowID = UUID()
        try autoreleasepool {
            let container = try ModelContainer(for: Legacy.LedgerEntity.self, CategoryEntity.self, AccountEntity.self,
                TransactionEntity.self, BudgetSettingEntity.self, SubscriptionEntity.self, RecurringEntity.self,
                InstallmentPlanEntity.self, InstallmentPeriodEntity.self,
                configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
            let context = ModelContext(container)
            context.insert(Legacy.LedgerEntity(home))
            context.insert(Legacy.LedgerEntity(trip))
            context.insert(TransactionEntity(id: rowID, type: .expense, amount: Money(minorUnits: 800, currencyCode: "CNY"),
                occurredAt: Date(), categoryID: nil, accountID: nil, targetAccountID: nil, ledgerID: trip.id,
                note: "Lunch", isSoftDeleted: false))
            try context.save()
        }
        try autoreleasepool {
            let db = try SwiftDataBookkeepingStore(storeURL: url)
            XCTAssertEqual(db.ledgers.activeLedgers, [home, trip])
            try db.reorderLedgers([trip.id, home.id], replacing: [home.id, trip.id])
            try db.setLedgerArchived(true, id: trip.id, currentID: home.id)
        }
        let db = try SwiftDataBookkeepingStore(storeURL: url)
        XCTAssertEqual(db.ledgers.activeLedgers.map(\.id), [home.id])
        XCTAssertEqual(db.visibleTransaction(id: rowID)?.ledgerID, trip.id)
        XCTAssertEqual(db.visibleTransaction(id: rowID)?.amount.minorUnits, 800)
        try db.setLedgerArchived(false, id: trip.id, currentID: home.id)
        XCTAssertEqual(db.ledgers.activeLedgers.map(\.id), [trip.id, home.id])
    }

    @MainActor
    func testOrderSurvivesSnapshotsAndRestoringMiddleBookPreservesItsSlot() throws {
        let db = try SwiftDataBookkeepingStore(inMemory: true)
        try db.seedDefaultsIfNeeded()
        let home = try XCTUnwrap(db.defaultLedger())
        let trip = try db.createLedger(name: "Trip", currencyCode: "USD")
        let work = try db.createLedger(name: "Work", currencyCode: "CNY")
        let initial = db.ledgers.activeLedgers.map(\.id)
        let manual = [work.id, trip.id, home.id]
        try db.reorderLedgers(manual, replacing: initial)
        XCTAssertThrowsError(try db.reorderLedgers([home.id, home.id, trip.id], replacing: manual))
        try db.setLedgerArchived(true, id: trip.id, currentID: home.id)
        XCTAssertThrowsError(try db.reorderLedgers(initial, replacing: manual))
        XCTAssertThrowsError(try db.deleteLedger(id: trip.id))
        XCTAssertEqual(db.defaultLedger()?.id, work.id)
        try db.reorderLedgers([home.id, work.id], replacing: [work.id, home.id])
        let restored = try SwiftDataBookkeepingStore(inMemory: true)
        let file = try NumiJSONExporter.exportSnapshot(from: db.exportSnapshot())
        try restored.importSnapshot(NumiJSONExporter.importSnapshot(from: file))
        XCTAssertEqual(restored.ledgers.activeLedgers.map(\.id), [home.id, work.id])
        XCTAssertEqual(CurrentLedgerSelectionPolicy.resolve(currentLedgerID: trip.id, from: restored.ledgers)?.id, home.id)
        try restored.setLedgerArchived(false, id: trip.id, currentID: home.id)
        XCTAssertEqual(restored.ledgers.activeLedgers.map(\.id), [home.id, trip.id, work.id])
    }

    @MainActor
    func testCannotArchiveSelectedBookDeleteLastActiveOrImportOnlyArchivedBooks() throws {
        let db = try SwiftDataBookkeepingStore(inMemory: true)
        try db.seedDefaultsIfNeeded()
        let home = try XCTUnwrap(db.defaultLedger())
        let second = try db.createLedger(name: "Other", currencyCode: "CNY")
        XCTAssertThrowsError(try db.setLedgerArchived(true, id: home.id, currentID: home.id))
        XCTAssertThrowsError(try db.setLedgerArchived(true, id: second.id, currentID: UUID()))
        try db.setLedgerArchived(true, id: second.id, currentID: home.id)
        XCTAssertThrowsError(try db.deleteLedger(id: home.id))
        var invalid = db.exportSnapshot()
        for index in invalid.ledgers.indices { invalid.ledgers[index].archivedAt = Date() }
        XCTAssertThrowsError(try db.importSnapshot(invalid))
        XCTAssertEqual(db.ledgers.activeLedgers, [home])
        let legacy = #"{"name":"Old","id":"0D0566E3-5320-47FE-BB9F-2071644086F5","currencyCode":"CNY"}"#
        let old = try JSONDecoder().decode(Ledger.self, from: Data(legacy.utf8))
        XCTAssertFalse(old.isArchived)
        XCTAssertNil(old.sortOrder)
    }

    @MainActor
    func testArchivePausesWritesWithoutMovingBalancesOrReassigningPlans() throws {
        let db = try SwiftDataBookkeepingStore(inMemory: true)
        try db.seedDefaultsIfNeeded()
        let home = try XCTUnwrap(db.defaultLedger())
        let trip = try db.createLedger(name: "Trip", currencyCode: "CNY")
        let account = try XCTUnwrap(db.accounts.first)
        let category = try XCTUnwrap(db.categories.first { $0.kind == .expense })
        let amount = Money(minorUnits: 100, currencyCode: "CNY")
        let due = Calendar.current.startOfDay(for: Date())
        let original = try db.createTransaction(type: .expense, amount: amount, categoryID: category.id,
                                                accountID: account.id, ledgerID: trip.id, note: "Food")
        for owner in [trip.id, nil] {
            try db.createSubscription(Subscription(ledgerID: owner, name: "Music", amount: amount,
                cycle: .monthly, accountID: account.id, nextBillingDate: due))
        }
        try db.addRecurringRule(RecurringRule(ledgerID: trip.id, accountID: account.id, categoryID: category.id,
            name: "Rent", income: false, amount: amount, first: due, weekend: .unchanged, count: 1, automatic: true))
        let before = db.accounts
        try db.setLedgerArchived(true, id: trip.id, currentID: home.id)
        let shortcut = TransactionService(store: db, storageMode: .sharedAppGroup) { trip.id }
        let receipts = ReceiptBookingService(store: db, selection: { trip.id }, locked: { false })
        XCTAssertNil(shortcut.currentLedger)
        XCTAssertThrowsError(try receipts.session())
        XCTAssertThrowsError(try db.createTransaction(type: .expense, amount: amount, categoryID: category.id,
                                                     accountID: account.id, ledgerID: trip.id, note: "New"))
        let imported = Transaction(type: .expense, amount: amount, categoryID: category.id, accountID: account.id,
                                   ledgerID: trip.id, note: "Statement")
        XCTAssertThrowsError(try db.appendTransactions([imported]))
        XCTAssertEqual(try db.processDueSubscriptions(asOf: due), 0)
        XCTAssertEqual(try db.processRecurringRules(asOf: due), 0)
        XCTAssertEqual(db.accounts, before)
        XCTAssertEqual(db.visibleTransactions, [original])
        try db.setLedgerArchived(false, id: trip.id, currentID: home.id)
        XCTAssertEqual(shortcut.currentLedger?.id, trip.id)
        XCTAssertEqual(try receipts.session().ledger.id, trip.id)
        XCTAssertEqual(try db.processDueSubscriptions(asOf: due), 1)
        XCTAssertEqual(try db.processRecurringRules(asOf: due), 1)
        XCTAssertEqual(try db.processDueSubscriptions(asOf: due), 0)
        XCTAssertEqual(try db.processRecurringRules(asOf: due), 0)
        XCTAssertEqual(db.transactions(for: trip.id).count, 3)
        XCTAssertTrue(db.transactions(for: home.id).isEmpty)
    }
}
