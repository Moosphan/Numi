import XCTest
@testable import NumiCore

final class FinancialReviewTests: XCTestCase {
    private let book = Ledger(name: "Home", currencyCode: "CNY")
    private let wallet = UUID(), food = UUID()
    private var cal: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return calendar
    }
    private func date(_ day: Int) -> Date {
        let anchor = cal.date(from: DateComponents(year: 2024, month: 3, day: 11))!
        return cal.date(byAdding: .day, value: day, to: anchor)!
    }
    private func cash(_ amount: Int64) -> Money { Money(minorUnits: amount, currencyCode: "CNY") }
    private func tx(_ amount: Int64, _ day: Int, type: TransactionType = .expense, plan: UUID? = nil) -> Transaction {
        var transaction = Transaction(type: type, amount: cash(amount), occurredAt: date(day),
                                      categoryID: food, accountID: wallet, ledgerID: book.id)
        transaction.matchedPlan = plan
        return transaction
    }
    private func review(_ rows: [Transaction], subscriptions: [Subscription] = [], installments: [InstallmentPeriod] = [], budgets: [BudgetSetting] = []) -> FinancialReview {
        FinancialReview(ledger: book, accountID: wallet, accounts: [], records: rows, plans: subscriptions, installments: installments,
                        settings: budgets, rates: .init(snapshots: []), current: .init(start: date(-6), end: date(3)),
                        previous: .init(start: date(-13), end: date(-6)), now: date(0), calendar: cal)
    }

    func testNetChangeSeparatesRefundsFrequencyAndFixedCosts() throws {
        let sub = Subscription(ledgerID: book.id, name: "Video", amount: cash(200), cycle: .monthly,
                               accountID: wallet, nextBillingDate: date(1))
        let previous = tx(200, -10, plan: sub.id)
        let refund = Transaction(type: .income, amount: cash(50), occurredAt: date(-3), accountID: wallet,
                                 ledgerID: book.id, refundOfTransactionID: previous.id)
        let other = Transaction(type: .expense, amount: cash(999), occurredAt: date(0), accountID: UUID(), ledgerID: book.id)
        let foreign = Transaction(type: .expense, amount: cash(999), occurredAt: date(0), accountID: wallet)
        let budget = BudgetSetting(period: .month, amount: cash(2000), isRolloverEnabled: true, ledgerID: book.id,
                                   cycle: BudgetCycle(startDay: 5))
        let result = review([previous, refund, tx(200, -6, plan: sub.id), tx(300, -4, plan: UUID()),
                             tx(50, 0), tx(1000, 0, type: .income), tx(2000, 1), foreign, other],
                            subscriptions: [sub], budgets: [budget])
        let item = try XCTUnwrap(result.changes.first)
        XCTAssertEqual(result.changes.count, 1)
        XCTAssertEqual(item.current.purchases, 3)
        XCTAssertEqual(item.current.average, cash(183))
        XCTAssertEqual(item.current.net, cash(500))
        XCTAssertEqual(item.difference, cash(300))
        XCTAssertEqual(item.driver, .morePurchases)
        XCTAssertEqual(result.subscriptions.driver, .moreRefunds)
        XCTAssertEqual(result.savingsRate, 0.5)
        XCTAssertEqual(result.fixedShare, 0.9)
        XCTAssertEqual(result.subscriptionShare, 0.3)
        XCTAssertEqual(result.fixed.difference, cash(250))
        XCTAssertEqual(result.subscriptions.current.rows.map(\.id).first, refund.id)
        // The active budget covers all accounts and the preceding cycle's unused amount.
        XCTAssertEqual(result.budgetUsed, 1499.0 / 3800.0)
    }

    func testAutomaticAndManualInstallmentsCountOnceIncludingLinkedRefund() {
        let paid = tx(100, -2)
        let manual = tx(200, -3, plan: UUID())
        let refund = Transaction(type: .income, amount: cash(20), occurredAt: date(0), accountID: wallet,
                                 ledgerID: book.id, refundOfTransactionID: paid.id)
        let periods = [paid, manual].map { row in
            InstallmentPeriod(id: row.matchedPlan ?? UUID(), planID: UUID(), periodIndex: 0,
                              dueDate: row.occurredAt, isRecorded: true, isPaid: true, transactionID: row.id)
        }
        let result = review([paid, manual, refund], installments: periods)
        XCTAssertEqual(result.fixed.current.net, cash(280))
        XCTAssertEqual(result.subscriptions.current.net, cash(0))
        XCTAssertEqual(result.fixedShare, 1)
    }

    func testPriceChangeAndMixedDrivers() {
        let lower = review([tx(500, -8), tx(100, 0), tx(100, -1)])
        XCTAssertEqual(lower.changes.first?.driver, .lowerTicket)
        XCTAssertEqual(review([tx(100, -7), tx(120, 0)]).changes.first?.driver, .higherTicket)
        XCTAssertNil(review([tx(100, -7), tx(100, 0)]).changes.first?.driver)
        XCTAssertNil(review([tx(80, 0)]).changes.first?.driver)
    }

    func testOverlapsRequireActiveSameNameInScope() {
        func plan(_ name: String) -> Subscription {
            Subscription(ledgerID: book.id, name: name, amount: cash(200), cycle: .monthly,
                         categoryID: food, accountID: wallet, nextBillingDate: date(1))
        }
        var paused = plan("TV")
        paused.isEnabled = false
        var other = plan("TV")
        other.ledgerID = UUID()
        var cancelled = plan("TV")
        cancelled.terms = .init()
        cancelled.terms?.cancelled = true
        let review = review([], subscriptions: [plan("TV"), paused, plan("Ｔ v"), other, cancelled, plan("Audio")])
        XCTAssertEqual(review.overlaps.map(\.count), [2])
        XCTAssertNil(review.savingsRate)
        XCTAssertNil(review.fixedShare)
        XCTAssertFalse(review.comparable)
    }

    func testMissingRateDoesNotFabricateZeroOrEraseIndependentDetails() {
        let usd = Transaction(type: .expense, amount: .init(minorUnits: 100, currencyCode: "USD"),
                              occurredAt: date(0), categoryID: UUID(), accountID: wallet, ledgerID: book.id)
        let result = review([usd, tx(50, -8), tx(100, -1)])
        XCTAssertNil(result.summary)
        XCTAssertNil(result.fixedShare)
        XCTAssertEqual(result.changes.first?.difference, cash(50))
        XCTAssertNil(result.changes.last?.difference)
        XCTAssertNil(result.changes.last?.current.net)
        XCTAssertNil(review([tx(100, 0)]).changes.first?.difference)
    }

    private func assets(_ accounts: [Account], _ rows: [Transaction], rates: ExchangeRateHistory = .init(snapshots: [])) throws -> NetWorthHistory {
        try NetWorthHistory(accounts: accounts, records: rows, currency: "CNY", rates: rates,
                            now: date(0), calendar: cal)
    }

    func testDailyValuationReversesCrossLedgerTransferChecksAndFutureExpense() throws {
        var bank = Account(id: wallet, name: "A", type: .debitCard, balance: cash(650))
        bank.checks = [.init(before: cash(600), after: cash(700), reason: "count", date: date(0))]
        let b = Account(name: "B", type: .virtual, balance: cash(300))
        let hidden = Account(name: "C", type: .cash, balance: cash(1000), isIncludedInAssets: false)
        let transfer = Transaction(type: .transfer, amount: cash(300), occurredAt: date(-1), accountID: wallet, targetAccountID: b.id)
        let result = try assets([bank, b, hidden], [tx(100, -2), transfer, tx(50, 1)])
        XCTAssertEqual(result.daily.count, 30)
        XCTAssertEqual(result.monthly.count, 12)
        XCTAssertEqual(result.daily.suffix(4).map(\.net), [nil, cash(900), cash(900), cash(1000)])
        XCTAssertEqual(result.liquid, cash(700))
        XCTAssertNil(result.coverageMonths)
        XCTAssertEqual(Set(result.daily.map { cal.startOfDay(for: $0.date) }).count, 30)
    }

    func testBorrowingAndRepaymentMoveDebtWithoutChangingWealth() throws {
        let bank = Account(id: wallet, name: "Cash", type: .cash, balance: cash(1500))
        let card = Account(name: "Card", type: .creditCard, balance: cash(-200))
        var borrowed = Transaction(type: .income, amount: cash(700), occurredAt: date(-2), accountID: wallet,
                                   ledgerID: book.id, note: "Rent")
        borrowed.loanID = borrowed.id
        var paid = Transaction(type: .expense, amount: cash(200), occurredAt: date(-1), accountID: wallet, ledgerID: book.id)
        paid.loanID = borrowed.id
        let value = try assets([bank, card], [borrowed, paid, tx(300, -89)])
        XCTAssertEqual(value.debt, cash(700))
        XCTAssertEqual(value.daily.suffix(4).map(\.net), Array(repeating: cash(800), count: 4))
        XCTAssertEqual(value.coverageMonths, 15)
    }

    func testMonthlyClosesUseOnlyRatesAvailableAtTheTime() throws {
        let usd = Money(minorUnits: 100, currencyCode: "USD")
        let bank = Account(id: wallet, name: "USD", type: .cash, balance: usd)
        let rates = ExchangeRateHistory(snapshots: [(-15, 7.0), (0, 7.2), (1, 8.0)].map {
            .init(baseCode: "USD", rates: ["CNY": $1, "USD": 1], effectiveDate: date($0))
        })
        let row = Transaction(type: .income, amount: usd, occurredAt: date(-90), accountID: wallet, ledgerID: book.id)
        let result = try assets([bank], [row], rates: rates)
        XCTAssertTrue(result.missingValue)
        XCTAssertEqual(result.monthly.suffix(3).map(\.net), [nil, cash(700), cash(720)])
        XCTAssertEqual(result.monthly[10].date, date(-11))
        XCTAssertEqual(result.daily[28].date, date(-1))
        XCTAssertNil(try assets([], []).daily.last?.net)
    }
}
