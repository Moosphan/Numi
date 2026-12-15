import XCTest
@testable import NumiCore

final class RateRefreshTests: XCTestCase {
    private func response(_ url: URL, _ json: String, status: Int = 200) throws -> (Data, URLResponse) {
        let http = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil))
        return (Data(json.utf8), http)
    }

    private let valid = #"[{"date":"2025-03-03","base":"USD","quote":"CNY","rate":7.12}]"#

    @MainActor func testInvalidProviderResponsePreservesCacheAndHistory() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let invalid = ["[]", "invalid", valid.replacingOccurrences(of: "7.12", with: "-1"),
                       valid.replacingOccurrences(of: "USD", with: "EUR"),
                       valid.replacingOccurrences(of: "2025", with: "2999"),
                       valid.replacingOccurrences(of: "03-03", with: "02-30")]
        for json in invalid {
            let service = ExchangeRateService(defaults: defaults) { url in try self.response(url, json) }
            XCTAssertTrue(service.setManualRate(base: "USD", quote: "CNY", rate: 7))
            let before = service.history
            guard case .failure(.invalidResponse) = await service.fetchRates(base: "USD") else {
                return XCTFail("Invalid response accepted")
            }
            XCTAssertEqual(service.history, before)
            XCTAssertEqual(ExchangeRateService(defaults: defaults).history, before)
            XCTAssertTrue(service.usesManualRate)
        }
    }

    @MainActor func testInFlightResponseCannotReplaceUserChanges() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        for operation in 0...2 {
            weak var pending: ExchangeRateService?
            let service = ExchangeRateService(defaults: defaults) { url in
                let active = try XCTUnwrap(pending)
                switch operation {
                case 0: XCTAssertTrue(active.setManualRate(base: "USD", quote: "CNY", rate: 8))
                case 1: active.replaceHistory(.init())
                default: active.invalidatePendingRequest()
                }
                return try self.response(url, self.valid)
            }
            pending = service
            guard case .superseded = await service.fetchRates(base: "USD") else {
                return XCTFail("Stale request applied")
            }
            XCTAssertEqual(service.rate(from: "USD", to: "CNY"), operation == 0 ? 8 : nil)
        }
    }

    @MainActor func testQuoteDatesCacheAndOfflineRetention() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var requests = 0
        let service = ExchangeRateService(defaults: defaults) { url in
            requests += 1
            if requests > 1 { throw URLError(.notConnectedToInternet) }
            return try self.response(url, #"[{"date":"2025-03-01","base":"USD","quote":"JPY","rate":141},{"date":"2025-03-03","base":"USD","quote":"CNY","rate":7.12}]"#)
        }
        await service.fetchRatesIfNeeded(base: "usd")
        await service.fetchRatesIfNeeded(base: "USD")
        XCTAssertEqual(requests, 1)
        XCTAssertEqual(service.history.snapshots.count, 2)
        XCTAssertNil(service.rate(from: "CNY", to: "JPY"))
        XCTAssertEqual(service.rate(from: "USD", to: "JPY"), 141)
        let before = service.history
        guard case .failure(.network) = await service.fetchRates(base: "USD") else { return XCTFail("Expected offline") }
        XCTAssertEqual(service.history, before)
        XCTAssertEqual(ExchangeRateService(defaults: defaults).history, before)
        XCTAssertTrue(service.setManualRate(base: "USD", quote: "CNY", rate: 8))
        XCTAssertEqual(service.history.quote(from: "USD", to: "JPY", on: Date())?.effectiveDate, before.snapshots.first?.effectiveDate)
        XCTAssertFalse(service.setManualRate(base: "USD", quote: "USD", rate: 9))
    }
}
