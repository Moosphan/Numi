import XCTest
@testable import NumiAppUI
import NumiCore

final class PlanFormCurrencyResolverTests: XCTestCase {
    func testExistingPlanCurrencyOverridesCurrentLedgerCurrency() {
        XCTAssertEqual(
            PlanFormCurrencyResolver.currencyCode(existingCurrencyCode: "USD", defaultCurrencyCode: "CNY"),
            "USD"
        )
    }

    func testNewPlanUsesCurrentLedgerCurrency() {
        XCTAssertEqual(
            PlanFormCurrencyResolver.currencyCode(existingCurrencyCode: nil, defaultCurrencyCode: "JPY"),
            "JPY"
        )
    }

    func testCompatibleAccountsKeepsOnlyMatchingCurrencyInSourceOrder() {
        let usd = Account(name: "USD", type: .cash, balance: Money(minorUnits: 0, currencyCode: "USD"))
        let cny = Account(name: "CNY", type: .cash, balance: Money(minorUnits: 0, currencyCode: "CNY"))
        let secondUSD = Account(name: "USD Card", type: .debitCard, balance: Money(minorUnits: 0, currencyCode: "USD"))

        XCTAssertEqual(
            PlanFormCurrencyResolver.compatibleAccounts([usd, cny, secondUSD], currencyCode: "USD").map(\.id),
            [usd.id, secondUSD.id]
        )
    }
}

extension PlanFormCurrencyResolverTests {
    func testHiddenAccountCannotBecomeTheDefault() {
        let cash = Account(name: "Cash", type: .cash, balance: .zero(currencyCode: "CNY"), isHidden: true)
        let card = Account(name: "Card", type: .debitCard, balance: .zero(currencyCode: "CNY"))
        XCTAssertEqual(PlanFormCurrencyResolver.compatibleAccounts([cash, card], currencyCode: "CNY"), [card])
        XCTAssertTrue(PlanFormCurrencyResolver.compatibleAccounts([cash], currencyCode: "CNY").isEmpty)
    }
}

final class PlanPaymentDraftTests: XCTestCase {
    func testPreviewIncludesEveryFee() throws {
        let payment = try PlanPaymentDraft.validate(total: "1200", fee: "3.45", count: "12", currency: "CNY").get()
        XCTAssertEqual(payment.fees.minorUnits, 4140)
        XCTAssertEqual(payment.repayment.minorUnits, 124140)
        let plan = InstallmentPlan(name: "Travel", totalAmount: payment.total, feePerPeriod: payment.fee,
                                   periodCount: payment.count, firstPaymentDate: Date())
        XCTAssertEqual(plan.amountPerPeriod.minorUnits, 10345)
    }

    func testOnlyBlankOrExplicitZeroFeesBecomeZero() throws {
        for fee in ["", " ", "0", "0.00"] {
            XCTAssertEqual(try PlanPaymentDraft.validate(total: "100", fee: fee, count: "2", currency: "CNY")
                .get().fee.minorUnits, 0)
        }
        for fee in ["-1", ".", "3.456", "3.４５", "oops"] {
            assertInvalid(.fee, fee: fee)
        }
        assertInvalid(.fee, fee: "1.1", currency: "JPY")
    }

    func testInvalidAmountsCountsAndOverflow() {
        for total in ["", "0", "-1", "0.001"] { assertInvalid(.amount, total: total) }
        for count in ["0", "-1", "1.2", "1201", String(Int.max)] { assertInvalid(.count, count: count) }
        assertInvalid(.overflow, fee: "92233720368547758.07")
        assertInvalid(.overflow, total: "92233720368547758.07", fee: "0.01")
    }

    private func assertInvalid(_ issue: PlanPaymentDraft.Issue, total: String = "100", fee: String = "0",
                               count: String = "12", currency: String = "CNY", line: UInt = #line) {
        XCTAssertThrowsError(try PlanPaymentDraft.validate(total: total, fee: fee, count: count, currency: currency).get(),
                             line: line) { XCTAssertEqual($0 as? PlanPaymentDraft.Issue, issue, line: line) }
    }
}
