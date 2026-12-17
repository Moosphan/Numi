import XCTest
import NumiCore
@testable import NumiAppUI

final class SavingsGoalDraftTests: XCTestCase {
    private let cash = Account(name: "Cash", type: .cash, balance: Money(minorUnits: 8000, currencyCode: "CNY"))

    func testManualAmountsAndCompletion() throws {
        var draft = SavingsGoalDraft(target: nil, currencyCode: "CNY")
        for invalid in ["", "0", "-12", ".", "12.345", "99999999999999999999999"] {
            draft.total = invalid
            XCTAssertEqual(draft.validated(accounts: []), .failure(.amount))
        }
        draft.total = "12.34"
        XCTAssertEqual(try draft.validated(accounts: []).get().manual.minorUnits, 0)
        for invalid in [".", "-1", "-0.50", "1.234"] {
            draft.manual = invalid
            XCTAssertEqual(draft.validated(accounts: []), .failure(.manual))
        }
        draft.manual = "13"
        let goal = try draft.validated(accounts: []).get()
        XCTAssertEqual(goal.amount.minorUnits, 1234)
        XCTAssertEqual(goal.progress(accounts: [], today: Date(), calendar: .current)?.monthly.minorUnits, 0)
    }

    func testLinkIgnoresInvalidHiddenFieldAndPreservesLastSavedAmount() throws {
        let original = SavingsTarget(amount: cash.balance, deadline: Date(),
                                     accountID: nil, manual: Money(minorUnits: 350, currencyCode: "CNY"))
        var draft = SavingsGoalDraft(target: original, currencyCode: "CNY")
        XCTAssertEqual(try draft.validated(accounts: []).get(), original)
        draft.manual = "1.234"
        draft.accountID = cash.id
        let goal = try draft.validated(accounts: [cash]).get()
        XCTAssertEqual(goal.manual, original.manual)
        XCTAssertEqual(goal.progress(accounts: [cash], today: Date(), calendar: .current)?.saved, cash.balance)
        draft.accountID = nil
        XCTAssertEqual(draft.validated(accounts: [cash]), .failure(.manual))
    }

    func testUnavailableLinkMustBeReplacedExplicitly() {
        var hidden = cash
        hidden.isHidden = true
        var foreign = cash
        foreign.balance = .zero(currencyCode: "JPY")
        var draft = SavingsGoalDraft(target: nil, currencyCode: "CNY")
        draft.total = "100"
        draft.accountID = cash.id
        for accounts in [[], [hidden], [foreign]] {
            XCTAssertTrue(draft.eligibleAccounts(accounts).isEmpty)
            XCTAssertEqual(draft.validated(accounts: accounts), .failure(.account))
        }
        var debt = cash
        debt.balance = Money(minorUnits: .min, currencyCode: "CNY")
        XCTAssertEqual(draft.validated(accounts: [debt]), .failure(.range))
    }

    func testCurrencyChangeRequiresNewAmountAndRespectsPrecision() throws {
        let original = SavingsTarget(amount: cash.balance, deadline: Date(), accountID: nil, manual: cash.balance)
        var draft = SavingsGoalDraft(target: original, currencyCode: "JPY")
        XCTAssertTrue(draft.total.isEmpty)
        XCTAssertTrue(draft.manual.isEmpty)
        draft.total = "80.1"
        XCTAssertEqual(draft.validated(accounts: []), .failure(.amount))
        draft.total = "80"
        XCTAssertEqual(try draft.validated(accounts: []).get().amount, Money(minorUnits: 80, currencyCode: "JPY"))
    }
}
