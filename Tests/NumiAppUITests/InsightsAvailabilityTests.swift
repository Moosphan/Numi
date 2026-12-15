import XCTest
import NumiCore
@testable import NumiAppUI

final class InsightsAvailabilityTests: XCTestCase {
    @MainActor
    func testMissingPreviousRateOnlySuppressesComparison() throws {
        let summary = try TransactionSummary.monthly(transactions: [], currencyCode: "USD")
        let view = InsightsView(summary: summary, previousPeriodSummary: summary, comparisonRateMissing: true, distribution: [])
        XCTAssertFalse(view.currentAmountsUnavailable)
        XCTAssertNil(view.previousPeriodSummary)
    }
}
