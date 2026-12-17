import XCTest
import NumiCore
@testable import NumiAppUI

final class FinancialCalendarTests: XCTestCase {
    func testProjectionExcludesActualAndOtherLedgersAndFindsTemporaryShortfall() throws {
        let today = Calendar.current.startOfDay(for: Date())
        let tomorrow = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: today))
        func money(_ value: Int64) -> Money { Money(minorUnits: value, currencyCode: "CNY") }
        let ledger = Ledger(name: "Test", currencyCode: "CNY")
        let account = Account(name: "Cash", type: .cash, balance: money(100))
        let actual = Transaction(type: .expense, amount: money(700), occurredAt: today,
                                 accountID: account.id, ledgerID: ledger.id)
        let expense = Subscription(ledgerID: ledger.id, name: "Video", amount: money(150), cycle: .yearly,
                                   accountID: account.id, nextBillingDate: today)
        let other = Subscription(ledgerID: UUID(), name: "Excluded", amount: money(300), cycle: .yearly,
                                 accountID: account.id, nextBillingDate: today)
        let income = RecurringRule(ledgerID: ledger.id, accountID: account.id, categoryID: UUID(), name: "Salary",
                                   income: true, amount: money(250), first: tomorrow, weekend: .unchanged, count: 1)
        let model = FinancialCalendar(ledger: ledger, rules: [income], subscriptions: [expense, other],
                                      plans: [], periods: [], records: [actual], accounts: [account], month: today, now: today)
        XCTAssertEqual(model.days[today]?.count, 2)
        XCTAssertEqual(model.projections[account.id]?.firstShortfall, today)
        XCTAssertEqual(model.projections[account.id]?.balance, money(200))
        let events = [AccountProjection.Event(day: today, amount: money(150), income: false),
                      AccountProjection.Event(day: today, amount: money(250), income: true),
                      AccountProjection.Event(day: tomorrow, amount: nil, income: true)]
        let net = AccountProjection(balance: account.balance, events: events)
        XCTAssertTrue(net.incomplete)
        XCTAssertNil(net.firstShortfall)
        XCTAssertEqual(net.balance, money(200))
        let overflow = AccountProjection(balance: money(.max), events: [events[1]])
        XCTAssertNil(overflow.balance)
        XCTAssertTrue(overflow.incomplete)
    }
}
