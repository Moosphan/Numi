import XCTest
import NumiCore
@testable import NumiPersistence

final class RenewalStoreTests: XCTestCase {
    @MainActor
    func testIntroPriceIsConsumedOnceAndHistorySurvivesRestore() throws {
        let store = try SwiftDataBookkeepingStore(inMemory: true)
        try store.seedDefaultsIfNeeded()
        let ledger = try XCTUnwrap(store.ledgers.first)
        func money(_ value: Int64) -> Money { Money(minorUnits: value, currencyCode: ledger.currencyCode) }
        let day = Date()
        var sub = Subscription(ledgerID: ledger.id, name: "Video", amount: money(2500), cycle: .monthly,
                               accountID: store.accounts.first?.id, nextBillingDate: day)
        sub.terms = SubscriptionTerms()
        sub.terms?.nextPrice = money(800)
        sub.terms?.trial = true
        try store.createSubscription(sub)
        sub.amount = money(3000)
        sub.terms?.manual = true
        try store.updateSubscription(sub)
        let backup = try NumiJSONExporter.exportSnapshot(from: store.exportSnapshot())
        try store.importSnapshot(NumiJSONExporter.importSnapshot(from: backup))
        let saved = try XCTUnwrap(store.subscriptions.first)
        XCTAssertEqual(saved.terms?.changes.last?.previous, money(2500))
        XCTAssertEqual(saved.nextPrice, money(800))
        XCTAssertEqual(try store.processDueSubscriptions(asOf: day), 0)
        XCTAssertEqual(try store.recordNextSubscriptionBilling(id: sub.id, asOf: day)?.amount, money(800))
        let next = try XCTUnwrap(store.subscriptions.first)
        XCTAssertEqual(next.terms?.trial, false)
        XCTAssertEqual(next.nextPrice, money(3000))
        XCTAssertEqual(try store.recordNextSubscriptionBilling(id: sub.id, asOf: next.nextBillingDate)?.amount, money(3000))
        var cancelled = try XCTUnwrap(store.subscriptions.first)
        cancelled.terms?.cancelled = true
        try store.updateSubscription(cancelled)
        XCTAssertNil(try store.recordNextSubscriptionBilling(id: sub.id, asOf: cancelled.nextBillingDate))
        XCTAssertEqual(store.visibleTransactions.count, 2)
    }
}
