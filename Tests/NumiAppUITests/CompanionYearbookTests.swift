import XCTest
import NumiCore
@testable import NumiAppUI

final class CompanionYearbookTests: XCTestCase {
    private let ledger = Ledger(name: "Private", currencyCode: "CNY")
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }

    private func date(_ month: Int, _ day: Int, year: Int = 2026) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func money(_ units: Int64) -> Money { Money(minorUnits: units, currencyCode: "CNY") }

    private func row(_ day: Int, month: Int = 3, units: Int64 = 10) -> Transaction {
        Transaction(type: .expense, amount: money(units), occurredAt: date(month, day), ledgerID: ledger.id)
    }

    func testSeventhLocalDayAcrossDaylightSavingsAndUndo() throws {
        let today = row(12)
        let week = (6...12).map { row($0) }
        func moment(_ rows: [Transaction]) -> LedgerMoment {
            LedgerMoment.afterSaving(today, rows: rows, now: today.occurredAt, calendar: calendar)
        }
        XCTAssertEqual(moment([today, row(13)]), .first)
        XCTAssertEqual(moment(week), .saved)
        let earlier = Array(week.dropLast())
        XCTAssertEqual(moment(earlier + [today]), .week)
        XCTAssertEqual(moment(earlier + [row(5)]), .first)
        XCTAssertEqual(moment(Array(earlier.dropFirst())), .first)
        XCTAssertEqual(LedgerMoment.afterSaving(row(13), rows: earlier, now: today.occurredAt, calendar: calendar), .saved)
        let source = YearbookInput(ledger: ledger, rows: week, categories: [], subscriptions: [], history: .init(),
                                   calendar: calendar, now: today.occurredAt)
        let result = try XCTUnwrap(source.report(year: 2026))
        XCTAssertEqual(result.longest, 7)
        XCTAssertEqual(result.keyword, "year.steady")
    }

    func testNetSpendingBrandsSubscriptionsAndLightestCompleteMonth() throws {
        let plan = Subscription(ledgerID: ledger.id, name: "腾讯视频", amount: money(500), cycle: .monthly,
                                nextBillingDate: date(5, 1))
        var bill = row(5, month: 1, units: 500)
        bill.matchedPlan = plan.id
        let refund = Transaction(type: .income, amount: money(80), occurredAt: date(1, 9),
                                 ledgerID: ledger.id, refundOfTransactionID: bill.id)
        let trip = Category(kind: .expense, name: "Private", builtInKey: "category.default.expense.transport",
                            icon: "bus", sortOrder: 0)
        let bus = Transaction(type: .expense, amount: money(300), occurredAt: date(2, 1),
                              categoryID: trip.id, ledgerID: ledger.id)
        let rows = [bill, refund, bus, row(3), row(30), row(2, month: 5),
                    Transaction(type: .income, amount: money(900), occurredAt: date(2, 2), ledgerID: ledger.id),
                    Transaction(type: .expense, amount: money(9000), occurredAt: date(1, 1)),
                    Transaction(type: .transfer, amount: money(9000), occurredAt: date(1, 1), ledgerID: ledger.id),
                    Transaction(type: .expense, amount: money(9000), occurredAt: date(1, 1),
                                ledgerID: ledger.id, reimbursementID: UUID()),
                    Transaction(type: .expense, amount: money(5), occurredAt: date(12, 31, year: 2025), ledgerID: ledger.id)]
        let input = YearbookInput(ledger: ledger, rows: rows, categories: [trip], subscriptions: [plan],
                                  history: .init(), calendar: calendar, now: date(3, 23))
        let result = try XCTUnwrap(input.report(year: 2026))
        XCTAssertEqual(input.years, [2026, 2025])
        XCTAssertEqual(result.totals.expense, money(730))
        XCTAssertEqual(result.totals.balance, money(170))
        XCTAssertEqual(result.merchant?.brand.id, "tencent-video")
        XCTAssertEqual(result.merchant?.amount, money(420))
        XCTAssertEqual(result.largest?.amount, money(500))
        XCTAssertEqual(result.planCount, 1)
        XCTAssertEqual(result.subscriptions, money(420))
        XCTAssertEqual(result.topics[.travel], money(300))
        XCTAssertEqual(result.topics[.media], money(420))
        XCTAssertEqual(result.lightest?.month, 2)
        XCTAssertEqual(try input.report(year: 2025)?.totals.expense, money(5))
        XCTAssertNil(try input.report(year: 2024))
    }

    func testMissingRateAndRecordConversion() throws {
        func source(_ settled: Money?) -> YearbookInput {
            let tx = Transaction(type: .expense, amount: Money(minorUnits: 10, currencyCode: "USD"),
                                 occurredAt: date(1, 1), ledgerID: ledger.id, note: "哔哩哔哩 · personal",
                                 convertedAmountAtRecord: settled)
            return YearbookInput(ledger: ledger, rows: [tx], categories: [], subscriptions: [],
                                 history: .init(), calendar: calendar, now: date(3, 23))
        }
        XCTAssertThrowsError(try source(nil).report(year: 2026))
        let result = try XCTUnwrap(source(money(71)).report(year: 2026))
        XCTAssertEqual(result.merchant?.amount, money(71))
        XCTAssertNil(result.lightest)
    }

    func testWishDepositsAreIndependentOfSpendingAndLedger() throws {
        let first = Wish(ledgerID: ledger.id, name: "Private", logo: nil, amount: money(1000), deadline: date(9, 1))
        let other = Wish(ledgerID: UUID(), name: "Other", logo: nil, amount: money(1000), deadline: date(9, 1))
        let a = try XCTUnwrap(first.applying(money(400), at: date(1, 5))?.applying(money(-100), at: date(1, 6)))
        let b = try XCTUnwrap(other.applying(money(500), at: date(1, 4)))
        let input = YearbookInput(ledger: ledger, rows: [], categories: [], subscriptions: [],
                                  history: .init(), calendar: calendar, now: date(3, 1)).including([a, b])
        let result = try XCTUnwrap(input.report(year: 2026))
        XCTAssertEqual(result.allocated, money(300))
        XCTAssertEqual(result.totals.expense, money(0))
        XCTAssertEqual(result.totals.balance, money(0))
    }

    func testSavingsTimelineAndLockedPurchase() throws {
        let wish = Wish(ledgerID: ledger.id, name: "Music", logo: nil, amount: money(1000), deadline: date(5, 31))
        XCTAssertNil(wish.applying(money(-1)))
        XCTAssertNil(wish.applying(money(1001)))
        XCTAssertNil(wish.applying(Money(minorUnits: 20, currencyCode: "JPY")))
        let first = try XCTUnwrap(wish.applying(money(600), at: date(3, 5)))
        XCTAssertNil(first.progress(today: date(3, 11), calendar: calendar)?.estimate)
        XCTAssertEqual(first.progress(today: date(3, 11), calendar: calendar)?.monthly, money(134))
        let second = try XCTUnwrap(first.applying(money(-100), at: date(3, 10)))
        XCTAssertEqual(second.progress(today: date(3, 12), calendar: calendar)?.estimate, date(3, 19))
        XCTAssertNil(second.completed())
        let paid = try XCTUnwrap(second.applying(money(500), at: date(3, 14))?.completed())
        XCTAssertNil(paid.completed())
        XCTAssertNil(paid.applying(money(-1)))
        XCTAssertEqual(paid.entries.count, 3)
        XCTAssertEqual(wish.saved, money(0))
    }
}
