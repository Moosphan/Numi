import XCTest
import NumiCore
@testable import NumiAppUI

final class RenewalTests: XCTestCase {
    let ledger = Ledger(name: "Personal", currencyCode: "CNY")
    let calendar = Calendar(identifier: .gregorian)
    let category = UUID()
    let account = UUID()
    func date(_ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day))!
    }
    func money(_ value: Int64) -> Money { Money(minorUnits: value, currencyCode: "CNY") }
    var sub: Subscription {
        Subscription(ledgerID: ledger.id, name: "Video", amount: money(3000), cycle: .monthly,
                     categoryID: category, accountID: account, nextBillingDate: date(1,31))
    }
    func testPauseKeepsMonthEndAndStopsBeforeExpiry() {
        var item = sub
        var form = RenewalDraft(item)
        form.price = "8"
        form.state = .timed
        form.resume = date(2, 15)
        form.ends = true
        form.end = date(4, 30)
        form.apply(to: &item)
        XCTAssertEqual(item.status(at: date(1, 31)), .paused)
        XCTAssertEqual(item.status(at: date(4, 30)), .expired)
        XCTAssertEqual(item.previewDates(), [date(2,28), date(3,31)])
        let forecast = UpcomingPlanCashflowForecast.make(subscriptions: [item], installmentPlans: [],
            installmentPeriods: [], from: date(1,1), through: date(5,1), currencyCode: "CNY")
        XCTAssertEqual(forecast.items.map(\.amount), [money(800),money(3000)])
        XCTAssertEqual(SubscriptionReview(ledger: ledger, subscriptions: [item], records: [], now: date(1,1)).annual, money(3800))
        form.site = "https://merchant.example/manage"
        XCTAssertTrue(form.valid(currency: "CNY"))
        form.site = "http://merchant.example"
        XCTAssertFalse(form.valid(currency: "CNY"))
    }

    func testReviewNetsRefundsAndRecommendsOnlyRepeatedLocalPayments() {
        var item = sub
        item.terms = SubscriptionTerms()
        item.terms?.nextPrice = money(800)
        let other = Subscription(ledgerID: ledger.id, name: "Stream", amount: money(200), cycle: .yearly,
                                 categoryID: category, nextBillingDate: date(4,1))
        func expense(_ month: Int) -> Transaction {
            Transaction(type: .expense, amount: money(100), occurredAt: date(month, 15), categoryID: category,
                        accountID: account, ledgerID: ledger.id, note: "Music")
        }
        var paid = expense(1)
        paid.matchedPlan = item.id
        let refund = Transaction(type: .income, amount: money(20), occurredAt: date(1,18), ledgerID: ledger.id,
                                 refundOfTransactionID: paid.id)
        let outside = Transaction(type: .expense, amount: money(100), occurredAt: date(1,17),
                                  categoryID: category, accountID: account, ledgerID: UUID(), note: "Music")
        let review = SubscriptionReview(ledger: ledger, subscriptions: [item, other],
                                        records: [expense(-1), expense(0), expense(1), paid, refund, outside], now: date(1, 31))
        XCTAssertEqual(review.overlaps.count, 1)
        XCTAssertEqual(review.annual, money(34000))
        XCTAssertEqual(review.monthly, money(2833))
        XCTAssertEqual(review.actual, money(80))
        XCTAssertEqual(review.suggestions.map(\.name), ["Music"])
        XCTAssertEqual(review.suggestions.first?.nextBillingDate, date(2,15))
        XCTAssertEqual(review.suggestions.first?.confirmationOverride, true)
    }

    func testTrialReminderProtectsDetails() throws {
        var plan = sub
        plan.terms = SubscriptionTerms()
        plan.terms?.trial = true
        plan.terms?.nextPrice = money(800)
        func notice(_ locked: Bool) throws -> PlanReminder {
            let options = PlanReminderOptions(showDetails: true, locked: locked)
            return try XCTUnwrap(PlanReminderSchedule(subscriptions: [plan], plans: [], periods: [],
                options: options, now: date(1,1)).requests[.subscription(plan.id)])
        }
        let normal = try notice(false)
        XCTAssertTrue(normal.body.contains("Video"))
        XCTAssertTrue(normal.body.contains("8.00"))
        let locked = try notice(true)
        XCTAssertNotEqual(normal.title, locked.title)
        XCTAssertFalse(locked.body.contains("Video"))
    }
}
