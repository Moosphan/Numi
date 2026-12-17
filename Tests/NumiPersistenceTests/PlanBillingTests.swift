import XCTest
import NumiCore
@testable import NumiPersistence

final class PlanBillingTests: XCTestCase {
    @MainActor
    func testOverridesWorkInBothDirectionsAfterBackupAndManualConfirmation() throws {
        let db = try SwiftDataBookkeepingStore(inMemory: true)
        try db.seedDefaultsIfNeeded()
        let ledger = try XCTUnwrap(db.ledgers.first)
        let account = try XCTUnwrap(db.accounts.first)
        let due = Date(timeIntervalSince1970: 1700000000)
        for mode: Bool? in [nil, false, true] {
            var sub = Subscription(ledgerID: ledger.id, name: "Music",
                                   amount: Money(minorUnits: 500, currencyCode: ledger.currencyCode),
                                   cycle: .monthly, accountID: account.id, nextBillingDate: due)
            sub.confirmationOverride = mode
            try db.createSubscription(sub)
        }
        let copy = try SwiftDataBookkeepingStore(inMemory: true)
        try copy.importSnapshot(JSONDecoder().decode(BookkeepingSnapshot.self, from: JSONEncoder().encode(db.exportSnapshot())))
        let auto = try XCTUnwrap(copy.subscriptions.first { $0.confirmationOverride == false })
        let manual = try XCTUnwrap(copy.subscriptions.first { $0.confirmationOverride == true })
        XCTAssertEqual(try copy.processDueSubscriptions(asOf: due, globalConfirmation: true), 1)
        XCTAssertEqual(copy.visibleTransactions.first?.matchedPlan, auto.id)
        XCTAssertEqual(try copy.processDueSubscriptions(asOf: due, globalConfirmation: false), 1)
        XCTAssertEqual(try copy.processDueSubscriptions(asOf: due, globalConfirmation: false), 0)
        XCTAssertTrue(try copy.subscriptionCharges(id: manual.id, ledgerID: ledger.id).isEmpty)
        let tx = try XCTUnwrap(copy.recordNextSubscriptionBilling(id: manual.id, asOf: due))
        XCTAssertNil(try copy.recordNextSubscriptionBilling(id: manual.id, asOf: due))
        XCTAssertNil(try copy.recordNextSubscriptionBilling(id: manual.id,
            asOf: due.addingTimeInterval(90 * 86400), expected: manual))
        XCTAssertTrue(try copy.subscriptionCharges(id: manual.id, ledgerID: UUID()).isEmpty)
        XCTAssertEqual(copy.visibleTransactions.count, 3)
        let edited = try copy.updateTransaction(id: tx.id, type: .expense, amount: manual.amount, categoryID: nil,
                                                accountID: account.id, note: "Updated", occurredAt: due.addingTimeInterval(86400))
        XCTAssertEqual(edited.planDueDate, due)
        XCTAssertEqual(try copy.subscriptionCharges(id: manual.id, ledgerID: ledger.id), [edited])
        try copy.softDeleteTransaction(id: tx.id)
        XCTAssertTrue(try copy.subscriptionCharges(id: manual.id, ledgerID: ledger.id).isEmpty)
        XCTAssertEqual(try copy.processDueSubscriptions(asOf: due), 0)
        try copy.restoreTransaction(id: tx.id)
        XCTAssertEqual(try copy.subscriptionCharges(id: manual.id, ledgerID: ledger.id), [edited])
        try copy.deleteSubscription(id: manual.id)
        XCTAssertNil(copy.visibleTransaction(id: tx.id)?.matchedPlan)
        XCTAssertNil(copy.visibleTransaction(id: tx.id)?.planDueDate)
        XCTAssertEqual(copy.visibleTransactions.count, 3)
    }

    @MainActor
    func testInstallmentDeleteUndoAndConflictingReplacement() throws {
        let db = try SwiftDataBookkeepingStore(inMemory: true)
        try db.seedDefaultsIfNeeded()
        let ledger = try XCTUnwrap(db.ledgers.first)
        let account = try XCTUnwrap(db.accounts.first)
        let plan = InstallmentPlan(name: "Phone", totalAmount: Money(minorUnits: 500, currencyCode: ledger.currencyCode),
            feePerPeriod: .zero(currencyCode: ledger.currencyCode), periodCount: 1, firstPaymentDate: Date(), accountID: account.id)
        try db.createInstallmentPlan(plan)
        let period = try XCTUnwrap(db.installmentPeriods.first)
        let tx = try db.recordInstallmentPayment(periodID: period.id, ledgerID: ledger.id)
        XCTAssertEqual(tx.planDueDate, period.dueDate)
        try db.softDeleteTransaction(id: tx.id)
        XCTAssertNil(db.installmentPeriods.first?.transactionID)
        XCTAssertEqual(db.installmentPeriods.first?.isPaid, false)
        try db.restoreTransaction(id: tx.id)
        XCTAssertEqual(db.installmentPeriods.first?.transactionID, tx.id)
        XCTAssertEqual(db.installmentPeriods.first?.isPaid, true)
        try db.softDeleteTransaction(id: tx.id)
        let replacement = try db.recordInstallmentPayment(periodID: period.id, ledgerID: ledger.id)
        XCTAssertThrowsError(try db.restoreTransaction(id: tx.id))
        XCTAssertEqual(db.visibleTransactions.map(\.id), [replacement.id])
        try db.deleteInstallmentPlan(id: plan.id)
        XCTAssertEqual(db.visibleTransactions.map(\.id), [replacement.id])
        XCTAssertNil(db.visibleTransactions.first?.planDueDate)
    }
}
