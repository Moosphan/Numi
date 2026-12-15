import XCTest
@testable import NumiCore

final class RateHistoryTests: XCTestCase {
    private let day = Date(timeIntervalSince1970: 1_700_000_000)
    private let dollars = Money(minorUnits: 1000, currencyCode: "USD")

    func testNewerReverseQuoteBeatsOlderDirectAndNeverLooksAhead() {
        let history = ExchangeRateHistory(snapshots: [
            .init(baseCode: "USD", rates: ["USD": 1, "CNY": 6], effectiveDate: day),
            .init(baseCode: "CNY", rates: ["CNY": 1, "USD": 0.125], effectiveDate: day.addingTimeInterval(1))
        ])
        XCTAssertEqual(history.convert(dollars, to: "CNY", on: day)?.minorUnits, 6000)
        XCTAssertEqual(history.convert(dollars, to: "CNY", on: day.addingTimeInterval(1))?.minorUnits, 8000)
        XCTAssertNil(history.convert(dollars, to: "CNY", on: day.addingTimeInterval(-1)))
    }

    func testCrossRateRequiresOneSnapshotAndHandlesMinorUnitScales() {
        var history = ExchangeRateHistory(snapshots: [
            .init(baseCode: "EUR", rates: ["EUR": 1, "USD": 1.25], effectiveDate: day),
            .init(baseCode: "EUR", rates: ["EUR": 1, "JPY": 150], effectiveDate: day.addingTimeInterval(1))
        ])
        XCTAssertNil(history.convert(dollars, to: "JPY", on: day.addingTimeInterval(1)))
        history.append(.init(baseCode: "EUR", rates: ["EUR": 1, "USD": 1.25, "JPY": 150], effectiveDate: day.addingTimeInterval(2)))
        XCTAssertEqual(history.convert(dollars, to: "JPY", on: day.addingTimeInterval(2))?.minorUnits, 1200)
    }

    func testLatestPartialSnapshotDoesNotEraseOtherPairsOrHideOverflow() {
        var history = ExchangeRateHistory(snapshots: [
            .init(baseCode: "USD", rates: ["USD": 1, "CNY": 0.5], effectiveDate: day),
            .init(baseCode: "USD", rates: ["USD": 1, "JPY": 150], effectiveDate: day.addingTimeInterval(1))
        ])
        XCTAssertEqual(history.convert(dollars, to: "CNY", on: day.addingTimeInterval(1))?.minorUnits, 500)
        history.append(.init(baseCode: "CNY", rates: ["CNY": 1, "USD": 0.1], effectiveDate: day.addingTimeInterval(2)))
        XCTAssertNil(history.convert(.init(minorUnits: .max, currencyCode: "USD"), to: "CNY", on: day.addingTimeInterval(2)))
    }

    func testUnsortedBackupAndHalfCentRounding() throws {
        let early = ExchangeRateSnapshot(baseCode: "USD", rates: ["USD": 1, "CNY": 1.005], effectiveDate: day)
        let late = ExchangeRateSnapshot(baseCode: "CNY", rates: ["CNY": 1, "USD": 0.1], effectiveDate: day.addingTimeInterval(1))
        let data = try JSONEncoder().encode(["snapshots": [late, early]])
        let history = try JSONDecoder().decode(ExchangeRateHistory.self, from: data)
        XCTAssertEqual(history.snapshots, [early, late])
        XCTAssertEqual(history.convert(.init(minorUnits: 100, currencyCode: "USD"), to: "CNY", on: day)?.minorUnits, 101)
        XCTAssertEqual(history.quote(from: "USD", to: "CNY", on: day), early)
    }

    @MainActor func testEmptyRestoreClearsBothCachesOnRelaunch() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let service = ExchangeRateService(defaults: defaults)
        XCTAssertTrue(service.setManualRate(base: "USD", quote: "CNY", rate: 7, effectiveDate: day))
        service.replaceHistory(.init())
        XCTAssertNil(service.rateData)
        let reopened = ExchangeRateService(defaults: defaults)
        XCTAssertNil(reopened.rateData)
        XCTAssertFalse(reopened.usesManualRate)
        XCTAssertTrue(reopened.history.snapshots.isEmpty)
    }
}
