import XCTest
import NumiCore
@testable import NumiAppUI

final class PlanReminderDirectoryTests: XCTestCase {
    private let home = Ledger(name: "Home", currencyCode: "CNY")
    private let work = Ledger(name: "Work", currencyCode: "CNY")
    private let id = UUID()
    private let amount = Money(minorUnits: 2000, currencyCode: "CNY")

    private func subscription(owner: UUID? = nil, enabled: Bool = true) -> Subscription {
        Subscription(id: id, ledgerID: owner, name: "Phone", amount: amount, cycle: .monthly,
                     nextBillingDate: Date(), isEnabled: enabled)
    }

    private func directory(_ ledgers: [Ledger], _ subscriptions: [Subscription]) -> PlanReminderDirectory {
        PlanReminderDirectory(ledgers: ledgers, subscriptions: subscriptions, plans: [], periods: [])
    }

    func testLegacySingleLedgerOnlyAndNeverFallbackFromDeletedOwner() {
        let target = PlanReminderID.subscription(id)
        XCTAssertEqual(directory([home], [subscription()]).destination(for: target, currentLedgerID: home.id), .open(home.id))
        for ledgers in [[], [home, work], [home, home]] {
            XCTAssertEqual(directory(ledgers, [subscription()]).destination(for: target, currentLedgerID: home.id), .unavailable)
        }
        XCTAssertEqual(directory([home], [subscription(owner: work.id)]).destination(for: target, currentLedgerID: home.id), .unavailable)
    }

    func testOwnerMustStillMatchAfterConfirmation() {
        let target = PlanReminderID.subscription(id)
        let original = directory([home, work], [subscription(owner: work.id)])
        XCTAssertEqual(original.destination(for: target, currentLedgerID: home.id), .confirm(work))
        XCTAssertEqual(original.destination(for: target, currentLedgerID: home.id, confirmedLedgerID: work.id), .open(work.id))
        let moved = directory([home, work], [subscription(owner: home.id)])
        XCTAssertEqual(moved.destination(for: target, currentLedgerID: home.id, confirmedLedgerID: work.id), .unavailable)
    }

    func testDeletedPausedAndDuplicateIDsCannotOpen() {
        for subs in [[], [subscription(enabled: false)], [subscription(), subscription(), subscription()]] {
            XCTAssertEqual(directory([home], subs).destination(for: .subscription(id), currentLedgerID: home.id), .unavailable)
        }
    }

    func testTypedIdentifiersKeepSameNamedSubscriptionAndInstallmentSeparate() throws {
        let plan = InstallmentPlan(id: id, ledgerID: work.id, name: "Phone", totalAmount: amount,
                                   feePerPeriod: .zero(currencyCode: "CNY"), periodCount: 2, firstPaymentDate: Date())
        var periods = [InstallmentPeriod(planID: id, periodIndex: 0, dueDate: Date(), isPaid: true),
                       InstallmentPeriod(planID: id, periodIndex: 1, dueDate: Date())]
        func catalog() -> PlanReminderDirectory {
            .init(ledgers: [home, work], subscriptions: [subscription(owner: home.id)], plans: [plan], periods: periods)
        }
        let target = try XCTUnwrap(PlanReminderID("installment-reminder-" + id.uuidString))
        XCTAssertEqual(catalog().destination(for: target, currentLedgerID: home.id), .confirm(work))
        XCTAssertEqual(catalog().destination(for: .subscription(id), currentLedgerID: home.id), .open(home.id))
        periods[1].isSkipped = true
        XCTAssertEqual(catalog().destination(for: target, currentLedgerID: work.id), .unavailable)
        XCTAssertEqual(catalog().destination(for: .installment(periods[0].id), currentLedgerID: work.id), .unavailable)
    }
}
