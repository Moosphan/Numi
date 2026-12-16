import XCTest
import NumiCore
@testable import NumiPersistence

final class SubscriptionRolloverTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return value
    }

    private func date(_ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: 2027, month: month, day: day, hour: 10))!
    }

    @MainActor
    private func seed(_ store: SwiftDataBookkeepingStore) throws -> Subscription {
        try store.seedDefaultsIfNeeded()
        let account = try XCTUnwrap(store.accounts.first)
        let ledger = try XCTUnwrap(store.ledgers.first)
        let sub = Subscription(ledgerID: ledger.id, name: "Music",
                               amount: Money(minorUnits: 900, currencyCode: ledger.currencyCode), cycle: .monthly,
                               accountID: account.id, nextBillingDate: date(1, 31), note: "Family")
        try store.createSubscription(sub)
        return sub
    }

    @MainActor
    func testSkippingThenReopeningAndRecordingRestoresDay() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("calendar.store")
        let id: UUID
        do {
            let store = try SwiftDataBookkeepingStore(storeURL: url)
            id = try seed(store).id
            XCTAssertTrue(try store.skipNextSubscriptionBilling(id: id, calendar: calendar))
            XCTAssertTrue(store.visibleTransactions.isEmpty)
        }
        let reopened = try SwiftDataBookkeepingStore(storeURL: url)
        XCTAssertEqual(reopened.subscriptions.first?.nextBillingDate, date(2, 28))
        let tx = try XCTUnwrap(reopened.recordNextSubscriptionBilling(id: id, asOf: date(2, 28), calendar: calendar))
        XCTAssertEqual(tx.note, "Family")
        XCTAssertEqual(tx.matchedPlan, id)
        XCTAssertEqual(reopened.visibleTransaction(id: tx.id)?.matchedPlan, id)
        XCTAssertEqual(reopened.subscriptions.first?.nextBillingDate, date(3, 31))
        XCTAssertEqual(try reopened.processDueSubscriptions(asOf: date(3, 30), calendar: calendar), 0)
    }

    @MainActor
    func testAutomaticCatchUpNeverBillsEarlyOrTwice() throws {
        let store = try SwiftDataBookkeepingStore(inMemory: true)
        _ = try seed(store)
        XCTAssertEqual(try store.processDueSubscriptions(asOf: date(5, 30), calendar: calendar), 4)
        XCTAssertEqual(store.visibleTransactions.map(\.occurredAt).sorted(),
                       [date(1, 31), date(2, 28), date(3, 31), date(4, 30)])
        XCTAssertEqual(try store.processDueSubscriptions(asOf: date(5, 30), calendar: calendar), 0)
        XCTAssertEqual(store.subscriptions.first?.nextBillingDate, date(5, 31))
        XCTAssertEqual(store.accounts.first?.balance.minorUnits, -3600)
    }

    @MainActor
    func testMatchedExpenseAndEncryptedBackupRetainPreferredDay() throws {
        let store = try SwiftDataBookkeepingStore(inMemory: true)
        let sub = try seed(store)
        let forecast = UpcomingPlanCashflowForecast.make(subscriptions: [sub], installmentPlans: [], installmentPeriods: [],
            from: date(1, 1), through: date(2, 1), currencyCode: sub.amount.currencyCode, calendar: calendar)
        let tx = try store.createTransaction(type: .expense, amount: sub.amount, categoryID: nil,
            accountID: XCTUnwrap(sub.accountID), ledgerID: XCTUnwrap(sub.ledgerID), note: "Music", occurredAt: sub.nextBillingDate)
        try store.matchPlan(XCTUnwrap(forecast.items.first), expenseID: tx.id, calendar: calendar)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try BackupService.shared.protect(store.exportSnapshot(), password: "temporary", at: url)
        guard case .success(let restored) = BackupService.shared.restoreBackup(from: url, password: "temporary") else { return XCTFail() }
        let copy = try SwiftDataBookkeepingStore(inMemory: true)
        try copy.importSnapshot(restored)
        var edited = try XCTUnwrap(copy.subscriptions.first)
        edited.name = "Edited"
        try copy.updateSubscription(edited)
        XCTAssertEqual(copy.subscriptions.first?.originalBillingDay, 31)
        XCTAssertTrue(try copy.skipNextSubscriptionBilling(id: sub.id, calendar: calendar))
        XCTAssertEqual(copy.subscriptions.first?.nextBillingDate, date(3, 31))
        XCTAssertEqual(copy.visibleTransactions.map(\.id), [tx.id])
    }
}
