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

    func testForecastAndReminderUseTheOwningPlanLogo() {
        var sub = subscription(owner: home.id)
        sub.logo = .brand("spotify")
        let date = sub.nextBillingDate
        var plan = InstallmentPlan(ledgerID: home.id, name: "Phone", totalAmount: amount,
                                   feePerPeriod: .zero(currencyCode: "CNY"), periodCount: 2, firstPaymentDate: date)
        plan.logo = .brand("apple-light")
        let periods = [InstallmentPeriod(planID: plan.id, periodIndex: 0, dueDate: date)]
        let reminders = PlanReminderDirectory(ledgers: [home], subscriptions: [sub], plans: [plan], periods: periods)
        XCTAssertEqual(reminders.entries[.subscription(sub.id)]?.logo, sub.logo)
        XCTAssertEqual(reminders.entries[.installment(plan.id)]?.logo, plan.logo)
        let forecast = UpcomingPlanCashflowForecast.make(subscriptions: [sub], installmentPlans: [plan],
            installmentPeriods: periods, from: date, through: date, currencyCode: "CNY")
        XCTAssertEqual(forecast.items.map(\.logo), [sub.logo, plan.logo])
    }

    func testListUsesOnlyConfirmedFutureDatesAndEnabledChoices() {
        let now = Date()
        let plans = ["Later", "Earlier", "Off", "Awaiting", "Elapsed"].map {
            Subscription(ledgerID: home.id, name: $0, amount: amount, cycle: .monthly,
                         nextBillingDate: now.addingTimeInterval(3600))
        }
        let ids = plans.map { PlanReminderID.subscription($0.id) }
        let scheduled = [ids[0]: now.addingTimeInterval(7200), ids[1]: now.addingTimeInterval(3600),
                         ids[2]: now.addingTimeInterval(1800), ids[4]: now]
        let enabled = Set(ids).subtracting([ids[2]])
        let rows = directory([home], plans).sortedEntries(enabled: enabled, scheduled: scheduled, now: now)
        XCTAssertEqual(rows.map(\.name), ["Earlier", "Later", "Awaiting", "Elapsed"])
        XCTAssertTrue(rows.allSatisfy { $0.ledger == home })
    }

    func testReminderOpeningAndListCopyIsLocalized() {
        NumiAppUILocalization.registerBundle()
        for code in ["zh-Hans", "zh-Hant", "en", "ja"] {
            let locale = Locale(identifier: code)
            for key in ["route.switch", "route.view", "route.pending", "route.unavailable", "route.missing",
                        "list.heading", "list.waiting", "list.paused", "list.settled", "list.failed",
                        "list.unassigned", "list.inactive"] {
                let full = "plan." + key
                XCTAssertNotEqual(NumiLocalized.lookup(full, locale: locale), full)
            }
            for key in ["route.owner", "list.manage", "list.scheduled"] {
                let label = NumiLocalized.format("plan." + key, arguments: ["Sample"], locale: locale)
                XCTAssertTrue(label.contains("Sample"))
            }
        }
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

    func testArchivedReminderNeverSwitchesOrReassignsItsLedger() {
        var archived = work
        archived.archivedAt = Date()
        let books = [home, archived]
        let target = PlanReminderID.subscription(id)
        let route = directory(books, [subscription(owner: work.id)])
        XCTAssertEqual(route.destination(for: target, currentLedgerID: home.id, confirmedLedgerID: work.id), .archived)
        XCTAssertEqual(directory(books, [subscription()]).destination(for: target, currentLedgerID: home.id), .unavailable)
    }
}
