import XCTest
import NumiCore
@testable import NumiAppUI

final class InsightsAvailabilityTests: XCTestCase {
    func testComparingExtremeBalancesDoesNotOverflow() {
        let min = Money(minorUnits: .min, currencyCode: "JPY")
        let max = Money(minorUnits: .max, currencyCode: "JPY")
        XCTAssertTrue(InsightsReportFormatter.deltaText(current: min, previous: max).hasPrefix("−"))
        XCTAssertTrue(InsightsReportFormatter.deltaText(current: max, previous: min).hasPrefix("+"))
    }

    @MainActor
    func testMissingPreviousRateOnlySuppressesComparison() throws {
        let summary = try TransactionSummary.monthly(transactions: [], currencyCode: "USD")
        let view = InsightsView(summary: summary, previousPeriodSummary: summary, comparisonRateMissing: true, distribution: [])
        XCTAssertFalse(view.currentAmountsUnavailable)
        XCTAssertNil(view.previousPeriodSummary)
    }
}
