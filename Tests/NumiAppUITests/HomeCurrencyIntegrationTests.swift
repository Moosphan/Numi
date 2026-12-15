import XCTest
import NumiCore
import NumiAppUI

final class HomeCurrencyIntegrationTests: XCTestCase {
    func testMissingRateOnlySuppressesAffectedDayAndPeriod() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let midnight = try XCTUnwrap(calendar.date(from: DateComponents(year: 2024, month: 3, day: 11)))
        let usd = Money(minorUnits: 100, currencyCode: "USD")
        let cny = Money(minorUnits: 700, currencyCode: "CNY")
        let records = [
            NumiCore.Transaction(type: .expense, amount: usd, occurredAt: midnight.addingTimeInterval(-1)),
            NumiCore.Transaction(type: .income, amount: usd, occurredAt: midnight, convertedAmountAtRecord: cny)
        ]
        let data = TransactionListBuilder(categories: [], accounts: []).summaryAndSections(
            records, currencyCode: "CNY", history: ExchangeRateHistory(), calendar: calendar)
        XCTAssertTrue(data.hasUnavailableHistoricalRate)
        XCTAssertEqual(data.summary.recordCount, 2)
        XCTAssertEqual(data.summary.income, .zero(currencyCode: "CNY"))
        XCTAssertEqual(data.sections.map(\.id), ["2024-03-11", "2024-03-10"])
        XCTAssertEqual(data.sections.map(\.hasUnavailableHistoricalRate), [false, true])
        XCTAssertEqual(data.sections.first?.dailyIncome, cny)
        XCTAssertNil(data.sections.last?.dailyExpense)
    }

    func testHomeAndInsightsDiscloseUnavailableHistoricalRates() throws {
        let sourceRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let rootShellSource = try String(
            contentsOf: sourceRoot.appendingPathComponent("App/NumiApp/RootShellView.swift"),
            encoding: .utf8
        )
        let homeSource = try String(
            contentsOf: sourceRoot.appendingPathComponent("Sources/NumiAppUI/Pages/TransactionsHomeView.swift"),
            encoding: .utf8
        )
        let insightsSource = try String(
            contentsOf: sourceRoot.appendingPathComponent("Sources/NumiAppUI/Pages/InsightsView.swift"),
            encoding: .utf8
        )

        XCTAssertTrue(rootShellSource.contains("hasUnavailableHistoricalRate: data.hasUnavailableHistoricalRate"))
        XCTAssertTrue(rootShellSource.contains("hasUnavailableHistoricalRate: report.currentRateMissing"))
        XCTAssertTrue(homeSource.contains("private let hasUnavailableHistoricalRate: Bool"))
        XCTAssertTrue(insightsSource.contains("private let hasUnavailableHistoricalRate: Bool"))
    }
}
