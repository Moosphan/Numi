import XCTest
import NumiCore
@testable import NumiAppUI

final class PrivacyAmountDisplayPolicyTests: XCTestCase {
    func testDisplayMasksMoneyOnlyWhenPolicyIsHidden() throws {
        let amount = try Money(decimalString: "1234.56", currencyCode: "CNY")

        XCTAssertEqual(
            PrivacyAmountDisplayPolicy(isHidden: false).display(amount),
            amount.formatted()
        )
        XCTAssertEqual(
            PrivacyAmountDisplayPolicy(isHidden: true).display(amount),
            "••••"
        )
    }

    func testLedgerAverageRespectsPrivacyForNormalEmptyAndMissingRateStates() {
        let ledger = Ledger(name: "Travel", currencyCode: "USD")
        let amount = Money(minorUnits: 98765, currencyCode: "USD")
        let hidden = PrivacyAmountDisplayPolicy(isHidden: true)
        let stats = LedgerStatistics(ledger: ledger, transactions: [
            Transaction.sample(type: .expense, amount: amount, ledgerID: ledger.id)
        ], exchangeRateHistory: .init())
        XCTAssertEqual(stats.displayedAverageExpense(privacy: .init()), amount.formatted())
        XCTAssertEqual(stats.displayedAverageExpense(privacy: hidden), "••••")

        let empty = LedgerStatistics(ledger: ledger, transactions: [], exchangeRateHistory: .init())
        XCTAssertEqual(empty.displayedAverageExpense(privacy: hidden), "••••")

        let missing = LedgerStatistics(ledger: ledger, transactions: [
            Transaction.sample(type: .expense, amount: Money(minorUnits: 100, currencyCode: "JPY"), ledgerID: ledger.id)
        ], exchangeRateHistory: .init())
        XCTAssertEqual(missing.displayedAverageExpense(privacy: hidden), "—")
        XCTAssertEqual(missing.displayedAverageExpense(privacy: .init()), "—")
    }

    func testDisplayPreservesSignForHiddenSignedAmounts() throws {
        let amount = try Money(decimalString: "42.00", currencyCode: "CNY")

        XCTAssertEqual(
            PrivacyAmountDisplayPolicy(isHidden: true).display(amount, prefix: "-"),
            "-••••"
        )
    }
}
