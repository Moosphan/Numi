import XCTest
@testable import NumiCore

final class WidgetLedgerSummaryTests: XCTestCase {
    private let ledger = Ledger(name: "家", currencyCode: "CNY")
    private let other = UUID()
    private let calendar = Calendar(identifier: .gregorian)
    private let locale = Locale(identifier: "zh-Hans")
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 12))! }
    private func cash(_ units: Int64) -> Money { Money(minorUnits: units, currencyCode: "CNY") }

    private func summary(_ records: [Transaction], budget: Bool = false) -> WidgetSnapshot {
        let setting = BudgetSetting(period: .month, amount: cash(100000), ledgerID: ledger.id)
        let music = Subscription(ledgerID: ledger.id, name: "Music", amount: cash(1800), cycle: .monthly,
                                 nextBillingDate: now.addingTimeInterval(86400))
        let unrelated = Subscription(ledgerID: other, name: "Other", amount: cash(500), cycle: .monthly, nextBillingDate: now)
        return WidgetSnapshot.make(ledger: ledger, ledgerIDs: [ledger.id, other], records: records,
            budget: budget ? setting : nil, subscriptions: [unrelated, music], plans: [], periods: [],
            rates: ExchangeRateHistory(), now: now, calendar: calendar, locale: locale)
    }

    func testWidgetUsesCurrentLedgerAndNetExpensesWithRecordedRates() throws {
        let original = Transaction(type: .expense, amount: cash(8200), occurredAt: now, ledgerID: ledger.id)
        let rows = [
            original,
            Transaction(type: .income, amount: cash(2000), occurredAt: now, ledgerID: ledger.id, refundOfTransactionID: original.id),
            Transaction(type: .expense, amount: cash(2000), occurredAt: now, ledgerID: other),
            Transaction(type: .transfer, amount: cash(10000), occurredAt: now, ledgerID: ledger.id),
            Transaction(type: .expense, amount: cash(1000), occurredAt: now.addingTimeInterval(60), ledgerID: ledger.id),
            Transaction(type: .expense, amount: Money(minorUnits: 100, currencyCode: "USD"),
                        occurredAt: now.addingTimeInterval(-86400), ledgerID: ledger.id, convertedAmountAtRecord: cash(720))
        ]
        let result = try XCTUnwrap(summary(rows, budget: true).metrics)
        XCTAssertEqual(result.dailyAmounts, [0, 0, 0, 0, 0, 720, 6200])
        XCTAssertEqual(result.today, cash(6200).formatted(locale: locale))
        XCTAssertEqual(result.weekly, cash(6920).formatted(locale: locale))
        XCTAssertEqual(result.available, cash(91280).formatted(locale: locale))
        XCTAssertEqual(result.nextName, "Music")
    }

    func testWithoutBudgetStillShowsMonthAndUpcomingCharge() throws {
        let snapshot = summary([])
        let result = try XCTUnwrap(snapshot.validMetrics(at: now, calendar: calendar))
        XCTAssertEqual(result.monthly, cash(0).formatted(locale: locale))
        XCTAssertNil(result.available)
        XCTAssertEqual(result.nextAmount, cash(1800).formatted(locale: locale))
        XCTAssertNil(snapshot.validMetrics(at: now.addingTimeInterval(86400), calendar: calendar))
        let hidden = WidgetSnapshot(day: snapshot.day, locale: snapshot.locale, metrics: nil)
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(hidden), as: UTF8.self).contains("Music"))
    }

    func testPublishMakesLatestSnapshotReadableBeforeRefreshAndRedactsOnLock() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let first = summary([])
        XCTAssertTrue(try first.publish(to: url))
        XCTAssertFalse(try first.publish(to: url))
        let second = summary([Transaction(type: .expense, amount: cash(1200), occurredAt: now, ledgerID: ledger.id)])
        XCTAssertTrue(try second.publish(to: url))
        XCTAssertEqual(try JSONDecoder().decode(WidgetSnapshot.self, from: Data(contentsOf: url)), second)
        let hidden = WidgetSnapshot(day: first.day, locale: first.locale, metrics: nil)
        XCTAssertTrue(try hidden.publish(to: url))
        XCTAssertNil(try JSONDecoder().decode(WidgetSnapshot.self, from: Data(contentsOf: url)).metrics)
    }

    func testMissingRateDoesNotPretendForeignSpendingIsZero() throws {
        let row = Transaction(type: .expense, amount: Money(minorUnits: 100, currencyCode: "USD"),
                              occurredAt: now, ledgerID: ledger.id)
        let result = try XCTUnwrap(summary([row], budget: true).metrics)
        XCTAssertNil(result.today)
        XCTAssertNil(result.available)
        XCTAssertNil(result.monthly)
        XCTAssertTrue(result.dailyAmounts.isEmpty)
    }
}
