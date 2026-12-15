import XCTest
@testable import NumiCore

final class WidgetLedgerSummaryTests: XCTestCase {
    private let ledger = Ledger(name: "家", currencyCode: "CNY")
    private let other = UUID()
    private let calendar = Calendar(identifier: .gregorian)
    private let locale = Locale(identifier: "zh-Hans")
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 12))! }
    private func cash(_ units: Int64) -> Money { Money(minorUnits: units, currencyCode: "CNY") }

    private func summary(_ records: [Transaction], budget: Bool = false, categories: [NumiCore.Category] = [], upcoming: Bool = true) -> WidgetSnapshot {
        let setting = BudgetSetting(period: .month, amount: cash(100000), ledgerID: ledger.id)
        let music = Subscription(ledgerID: ledger.id, name: "Music", amount: cash(1800), cycle: .monthly,
                                 nextBillingDate: now.addingTimeInterval(86400))
        let unrelated = Subscription(ledgerID: other, name: "Other", amount: cash(500), cycle: .monthly, nextBillingDate: now)
        return WidgetSnapshot.make(ledger: ledger, ledgerIDs: [ledger.id, other], records: records, categories: categories,
            budget: budget ? setting : nil, subscriptions: upcoming ? [unrelated, music] : [unrelated], plans: [], periods: [],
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
        var protected = snapshot
        protected.protected = true
        XCTAssertNil(protected.validMetrics(at: now, calendar: calendar))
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

extension WidgetLedgerSummaryTests {
    func testSevenDayDeltaAndLeadingCategoryUseNetSpendingOnly() throws {
        let food = Category(kind: .expense, name: "Lunch", icon: "custom", sortOrder: 1)
        let train = Category(kind: .expense, name: "Train", icon: "custom", sortOrder: 2)
        let lunch = Transaction(type: .expense, amount: cash(4000), occurredAt: now, categoryID: food.id, ledgerID: ledger.id)
        var refund = Transaction(type: .income, amount: cash(2000), occurredAt: now, ledgerID: ledger.id, refundOfTransactionID: lunch.id)
        refund.refundCategoryID = food.id
        func daysAgo(_ days: Int) -> Date { calendar.date(byAdding: .day, value: -days, to: now)! }
        let records = [
            lunch, refund,
            Transaction(type: .expense, amount: cash(2600), occurredAt: daysAgo(6), categoryID: train.id, ledgerID: ledger.id),
            Transaction(type: .expense, amount: cash(5000), occurredAt: daysAgo(7), categoryID: food.id, ledgerID: ledger.id),
            Transaction(type: .expense, amount: cash(400), occurredAt: daysAgo(13), categoryID: food.id, ledgerID: ledger.id),
            Transaction(type: .expense, amount: cash(900), occurredAt: daysAgo(14), categoryID: food.id, ledgerID: ledger.id),
            Transaction(type: .expense, amount: cash(8000), occurredAt: now, categoryID: food.id, ledgerID: other)
        ]
        XCTAssertNil(summary(records, categories: [food, train]).metrics?.leadingCategory)
        let result = try XCTUnwrap(summary(records, categories: [food, train], upcoming: false).metrics)
        XCTAssertEqual(result.weekly, cash(4600).formatted(locale: locale))
        XCTAssertEqual(result.changeAmount, cash(800).formatted(locale: locale))
        XCTAssertEqual(result.changeDirection, .down)
        XCTAssertEqual(result.leadingCategory, "Train")
        XCTAssertEqual(result.leadingAmount, cash(2600).formatted(locale: locale))
        var hidden = train
        hidden.isHidden = true
        XCTAssertNil(summary(records, categories: [food, hidden], upcoming: false).metrics?.leadingCategory)
    }

    func testMissingComparisonDoesNotInvalidateCurrentWeekOrInventChange() throws {
        let current = Transaction(type: .expense, amount: cash(400), occurredAt: now, ledgerID: ledger.id)
        let old = Transaction(type: .expense, amount: Money(minorUnits: 800, currencyCode: "EUR"),
                              occurredAt: now.addingTimeInterval(-8 * 86400), ledgerID: ledger.id)
        for rows in [[current], [old, current]] {
            let metrics = try XCTUnwrap(summary(rows).metrics)
            XCTAssertNil(metrics.changeDirection)
            XCTAssertNil(metrics.changeAmount)
            XCTAssertEqual(metrics.weekly, cash(400).formatted(locale: locale))
        }
        let same = Transaction(type: .expense, amount: cash(400), occurredAt: old.occurredAt, ledgerID: ledger.id)
        XCTAssertEqual(summary([current, same]).metrics?.changeDirection, .flat)
        XCTAssertEqual(summary([current, current, same]).metrics?.changeDirection, .up)
    }
}

extension WidgetLedgerSummaryTests {
    func testTiedCategoriesHaveStableOrderEvenIfCombinedAmountExceedsInt64() throws {
        let ids = [UUID(), UUID()].sorted { $0.uuidString < $1.uuidString }
        let rows = ids.reversed().map { Transaction(type: .expense, amount: cash(.max), categoryID: $0) }
        let distribution = try CategoryDistribution.expense(transactions: rows, currencyCode: "CNY")
        XCTAssertEqual(distribution.map(\.categoryID), ids)
        XCTAssertEqual(distribution.map(\.percentage), [0.5, 0.5])
    }
}
