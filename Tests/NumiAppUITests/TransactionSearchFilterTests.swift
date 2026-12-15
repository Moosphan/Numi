import XCTest
import Foundation
import NumiCore
@testable import NumiAppUI

final class TransactionSearchFilterTests: XCTestCase {
    func testSearchDaysRespectDaylightSavingAndExcludeNextMidnight() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let noon = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 12)))
        let days = try XCTUnwrap(TransactionSearchFilter.days(from: noon, through: noon, calendar: cal))
        XCTAssertEqual(days.duration, 23 * 3600)
        let tx = Transaction(type: .expense, amount: Money(minorUnits: 987654, currencyCode: "CNY"),
                             occurredAt: days.end)
        let row = TransactionSearchRow(transaction: tx, fallbackCategoryName: "Food", fallbackIconName: "fork", fallbackSubtitle: nil)
        XCTAssertFalse(TransactionSearchFilter(dateInterval: days).matches(row: row, categoryName: "Food", subtitle: nil))
        let byAmount = TransactionSearchFilter(query: tx.amount.formatted())
        XCTAssertTrue(byAmount.matches(row: row, categoryName: "Food", subtitle: nil))
        XCTAssertFalse(byAmount.matches(row: row, categoryName: "Food", subtitle: nil, hideAmounts: true))
    }

    func testCombinedFilterMatchesAllSelectedDimensions() throws {
        let ledgerID = UUID()
        let categoryID = UUID()
        let accountID = UUID()
        let date = ISO8601DateFormatter().date(from: "2026-08-15T12:00:00Z")!
        let transaction = Transaction(
            type: .expense,
            amount: try Money(decimalString: "88.50", currencyCode: "CNY"),
            occurredAt: date,
            categoryID: categoryID,
            accountID: accountID,
            ledgerID: ledgerID,
            note: "周末聚餐"
        )
        let row = TransactionSearchRow(
            transaction: transaction,
            fallbackCategoryName: "餐饮",
            fallbackIconName: "fork.knife",
            fallbackSubtitle: "现金"
        )
        let filter = TransactionSearchFilter(
            query: "聚餐",
            type: .expense,
            categoryID: categoryID,
            accountID: accountID,
            dateInterval: DateInterval(start: date.addingTimeInterval(-3600), end: date.addingTimeInterval(3600)),
            minimumAmount: try Money(decimalString: "80", currencyCode: "CNY"),
            maximumAmount: try Money(decimalString: "90", currencyCode: "CNY")
        )

        XCTAssertTrue(filter.matches(row: row, categoryName: "餐饮", subtitle: "现金"))
    }

    func testFilterRejectsTransactionOutsideAmountAndDateRange() throws {
        let transaction = Transaction(
            type: .income,
            amount: try Money(decimalString: "120", currencyCode: "CNY"),
            occurredAt: ISO8601DateFormatter().date(from: "2026-07-01T12:00:00Z")!,
            note: "工资"
        )
        let row = TransactionSearchRow(transaction: transaction, fallbackCategoryName: "工资", fallbackIconName: "banknote", fallbackSubtitle: nil)
        let filter = TransactionSearchFilter(
            type: .income,
            dateInterval: DateInterval(
                start: ISO8601DateFormatter().date(from: "2026-08-01T00:00:00Z")!,
                end: ISO8601DateFormatter().date(from: "2026-08-31T23:59:59Z")!
            ),
            minimumAmount: try Money(decimalString: "100", currencyCode: "CNY"),
            maximumAmount: try Money(decimalString: "130", currencyCode: "CNY")
        )

        XCTAssertFalse(filter.matches(row: row, categoryName: "工资", subtitle: nil))
    }
}

extension TransactionSearchFilterTests {
    func testTransferMatchesBothAccountsAndRespectsOriginalCurrency() throws {
        let source = UUID(), target = UUID()
        let tx = Transaction(type: .transfer, amount: Money(minorUnits: 355, currencyCode: "JPY"),
                             accountID: source, targetAccountID: target)
        let row = TransactionSearchRow(transaction: tx, fallbackCategoryName: "Transfer",
                                        fallbackIconName: "transfer", fallbackSubtitle: nil)
        for id in [source, target] {
            var filter = TransactionSearchFilter(accountID: id, minimumAmount: tx.amount, maximumAmount: tx.amount)
            XCTAssertTrue(filter.matches(row: row, categoryName: "", subtitle: nil))
            filter.minimumAmount = .zero(currencyCode: "CNY")
            XCTAssertFalse(filter.matches(row: row, categoryName: "", subtitle: nil))
            XCTAssertTrue(filter.matches(row: row, categoryName: "", subtitle: nil, hideAmounts: true))
        }
        XCTAssertFalse(TransactionSearchFilter(accountID: UUID()).accepts(tx, hideAmounts: false))
    }

    func testBoundsRejectMalformedValuesAndSupportZeroDecimalCurrencies() throws {
        let bounds = try TransactionSearchFilter.bounds(minimum: " 0 ", maximum: " ", currency: "JPY")
        XCTAssertEqual(bounds.min, .zero(currencyCode: "JPY"))
        XCTAssertNil(bounds.max)
        for invalid in ["-", ".", "1.01", "01a", "-2", "0.0", String(repeating: "9", count: 40)] {
            XCTAssertThrowsError(try TransactionSearchFilter.bounds(minimum: invalid, maximum: "", currency: "JPY"))
        }
        XCTAssertThrowsError(try TransactionSearchFilter.bounds(minimum: "1.11", maximum: "1.1", currency: "USD")) {
            XCTAssertEqual($0 as? TransactionSearchFilter.AmountError, .reversed)
        }
        let exact = try TransactionSearchFilter.bounds(minimum: ".25", maximum: "0.25", currency: "USD")
        XCTAssertEqual(exact.min?.minorUnits, 25)
        XCTAssertEqual(exact.min, exact.max)
    }

    func testPresetsUseCalendarDaysNotFixedSeconds() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let now = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 18)))
        for (period, days) in [(TransactionSearchFilter.Period.week, 7), (.today, 1), (.month, 10)] {
            let interval = try XCTUnwrap(period.interval(now: now, calendar: cal))
            XCTAssertEqual(cal.dateComponents([.day], from: interval.start, to: interval.end).day, days)
            XCTAssertEqual(cal.component(.hour, from: interval.start), 0)
            XCTAssertEqual(cal.component(.day, from: interval.end), 11)
        }
    }

    func testSearchAccountNoteAndPrivateAmount() async throws {
        let account = Account(name: "Metro", type: .debitCard, balance: .zero(currencyCode: "CNY"))
        let tx = Transaction(type: .expense, amount: Money(minorUnits: 678910, currencyCode: "CNY"),
                             accountID: account.id, note: "Tea")
        let rows = TransactionListBuilder(categories: [], accounts: [account]).searchRows([tx], ledgerID: nil)
        func search(_ query: String, hidden: Bool) async throws -> Int {
            try await TransactionSearchRequest(rows: rows, filter: .init(query: query), accounts: [account], categories: [],
                                              hideAmounts: hidden, locale: NumiLocalized.currentLocale).results().count
        }
        for (query, hidden, expected) in [(" meTro ", true, 1), ("Tea", false, 1), (tx.amount.formatted(), true, 0),
                                          (tx.amount.formatted(), false, 1)] {
            let count = try await search(query, hidden: hidden)
            XCTAssertEqual(count, expected)
        }
    }

    func testGroupedAndPlainAmountsRespectPrivacyAcrossCurrencies() async throws {
        let records = ["USD", "JPY"].map {
            Transaction(type: .expense, amount: Money(minorUnits: 1234567, currencyCode: $0))
        }
        let builder = TransactionListBuilder(categories: [], accounts: [])
        let rows = try await builder.prepareSearchRows(records)
        for (query, match) in [("12,345.67", records[0]), ("12345.67", records[0]), ("1234567", records[1])] {
            for hidden in [true, false] {
                let request = TransactionSearchRequest(rows: rows, filter: .init(query: query), accounts: [], categories: [],
                                                       hideAmounts: hidden, locale: Locale(identifier: "en_US"))
                let results = try await request.results()
                XCTAssertEqual(results.map(\.id), hidden ? [] : [match.id])
            }
        }
    }

    func testLargeSearchCanCancelAndMatchNotes() async throws {
        let amount = Money(minorUnits: 300, currencyCode: "EUR")
        let records = (0..<50_000).map { index in
            Transaction(type: .expense, amount: amount, occurredAt: Date(timeIntervalSince1970: Double(index * 3600)),
                        note: index.isMultiple(of: 10) ? "Coffee" : "Other")
        }
        let rows = TransactionListBuilder(categories: [], accounts: []).searchRows(records, ledgerID: nil)
        let request = TransactionSearchRequest(rows: rows, filter: .init(query: "Coffee"), accounts: [],
                                               categories: [], hideAmounts: false, locale: Locale(identifier: "en_US"))
        let task = Task { try await request.results() }
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("A cancelled query should not publish results")
        } catch is CancellationError {}
        let start = ContinuousClock.now
        let matches = try await request.results()
        print("50k keyword scan: \(ContinuousClock.now - start)")
        XCTAssertEqual(matches.count, 5_000)
        XCTAssertEqual(matches.first?.id, records[49_990].id)
    }
}

extension TransactionSearchFilterTests {
    func testSearchTotalsUseAllMatchingRowsAndReportingCurrency() async throws {
        let unit = Money(minorUnits: 100, currencyCode: "CNY")
        var entries = (0..<65).map { _ in Transaction(type: .expense, amount: unit) }
        entries += [
            Transaction(type: .income, amount: unit, refundOfTransactionID: entries[0].id),
            Transaction(type: .expense, amount: unit, reimbursementID: UUID()),
            Transaction(type: .transfer, amount: unit),
            Transaction(type: .income, amount: Money(minorUnits: 100, currencyCode: "USD"),
                        convertedAmountAtRecord: Money(minorUnits: 710, currencyCode: "CNY"))
        ]
        var request = searchTotalsRequest(entries)
        let result = try await request.resultsWithSummary()
        XCTAssertEqual(result.matches.count, 69)
        guard case .totals(let totals) = result.summary else { return XCTFail("Expected amounts") }
        XCTAssertEqual(totals.expense.minorUnits, 6400)
        XCTAssertEqual(totals.income.minorUnits, 710)
        XCTAssertEqual(totals.balance.minorUnits, -5690)
        request.filter.type = .transfer
        let transfers = try await request.resultsWithSummary()
        XCTAssertEqual(transfers.summary, .excluded)
    }

    func testSummarySuppressesHiddenEmptyAndIncompleteAmounts() async throws {
        var request = searchTotalsRequest([Transaction(type: .expense, amount: Money(minorUnits: 1, currencyCode: "EUR"))])
        let missing = try await request.resultsWithSummary()
        XCTAssertEqual(missing.summary, .unavailable)
        request.hideAmounts = true
        let hidden = try await request.resultsWithSummary()
        XCTAssertEqual(hidden.summary, .hidden)
        request.hideAmounts = false
        request.filter.query = "Nonexistent"
        let empty = try await request.resultsWithSummary()
        XCTAssertEqual(empty.summary, .hidden)
    }

    private func searchTotalsRequest(_ entries: [Transaction]) -> TransactionSearchRequest {
        let rows = entries.map {
            TransactionSearchRow(transaction: $0, fallbackCategoryName: "Food", fallbackIconName: "fork", fallbackSubtitle: nil)
        }
        return TransactionSearchRequest(rows: rows, filter: .init(query: "Food"), accounts: [], categories: [],
                                        hideAmounts: false, locale: Locale(identifier: "en"), currency: "CNY")
    }
}

extension TransactionSearchFilterTests {
    func testWidgetSpendingLinksMatchReportingRulesAcrossMonthBoundary() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        let now = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 3, day: 2, hour: 8)))
        let unit = Money(minorUnits: 100, currencyCode: "CNY")
        let category = UUID()
        let purchase = Transaction(type: .expense, amount: unit, occurredAt: now.addingTimeInterval(-172800), categoryID: category)
        var refund = Transaction(type: .income, amount: unit, occurredAt: now, refundOfTransactionID: purchase.id)
        refund.refundCategoryID = category
        for (destination, days) in [(WidgetDestination.today, 1), (.week, 7), (.month, 2)] {
            var filter = try XCTUnwrap(destination.spendingFilter(now: now, calendar: cal))
            XCTAssertEqual(filter.dateInterval?.duration, Double(days * 86400))
            XCTAssertEqual(filter.accepts(purchase, hideAmounts: false), days == 7)
            XCTAssertTrue(filter.accepts(refund, hideAmounts: false))
            XCTAssertFalse(filter.accepts(Transaction(type: .expense, amount: unit, occurredAt: now, reimbursementID: UUID()), hideAmounts: false))
            XCTAssertFalse(filter.accepts(Transaction(type: .expense, amount: unit, occurredAt: now.addingTimeInterval(1)), hideAmounts: false))
            filter.categoryID = category
            XCTAssertTrue(filter.accepts(refund, hideAmounts: false))
        }
    }

    func testHistoricalWidgetFiltersRespectMidnightAndRefundsAcrossDST() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        for (month, day, hours) in [(3, 9, 23), (11, 2, 25), (1, 1, 24)] {
            let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12)))
            let midnight = calendar.startOfDay(for: now)
            for (route, extra) in [(WidgetDestination.yesterday, 0), (.throughYesterday, 6)] {
                let filter = try XCTUnwrap(route.spendingFilter(now: now, calendar: calendar))
                let range = try XCTUnwrap(filter.dateInterval)
                XCTAssertEqual(range.end, midnight)
                XCTAssertEqual(range.duration, TimeInterval((hours + extra * 24) * 3600))
                let cash = Money(minorUnits: 800, currencyCode: "CNY")
                let row = Transaction(type: .expense, amount: cash, occurredAt: range.start)
                XCTAssertTrue(filter.accepts(row, hideAmounts: false))
                XCTAssertTrue(filter.accepts(Transaction(type: .income, amount: cash, occurredAt: midnight.addingTimeInterval(-1),
                                                         refundOfTransactionID: row.id), hideAmounts: false))
                for excluded in [range.start.addingTimeInterval(-1), midnight, now] {
                    XCTAssertFalse(filter.accepts(Transaction(type: .expense, amount: cash, occurredAt: excluded), hideAmounts: false))
                }
                XCTAssertFalse(filter.accepts(Transaction(type: .transfer, amount: cash, occurredAt: range.start), hideAmounts: false))
            }
        }
        XCTAssertNil(WidgetDestination.refresh.spendingFilter())
    }

    func testWidgetLinksAreLimitedToKnownDestinations() {
        for link in WidgetDestination.allCases {
            XCTAssertEqual(WidgetDestination(url: link.url), link)
            XCTAssertNil(link.url.query)
        }
        XCTAssertNil(WidgetDestination(url: URL(string: "https://week")!))
        XCTAssertNil(WidgetDestination(url: URL(string: "numi://record?text=write")!))
        XCTAssertNil(WidgetDestination.upcoming.spendingFilter())
    }
}

extension TransactionSearchFilterTests {
    func testNetSpendingCardShowsOnlyRelevantBreakdown() async throws {
        let now = Date()
        let a = Transaction(type: .expense, amount: Money(minorUnits: 4000, currencyCode: "CNY"), occurredAt: now)
        let b = Transaction(type: .expense, amount: Money(minorUnits: 9999, currencyCode: "JPY"), occurredAt: now,
                            convertedAmountAtRecord: Money(minorUnits: 3000, currencyCode: "CNY"))
        let refund = Transaction(type: .income, amount: Money(minorUnits: 500, currencyCode: "CNY"),
                                 occurredAt: now, refundOfTransactionID: a.id)
        var request = searchTotalsRequest([a, b, refund])
        request.filter = try XCTUnwrap(WidgetDestination.week.spendingFilter(now: now))
        let result = try await request.resultsWithSummary()
        XCTAssertEqual(result.summary, .spending(net: Money(minorUnits: 6500, currencyCode: "CNY"),
                                                highest: a.amount, refunded: refund.amount))
        var single = searchTotalsRequest([b])
        single.filter = request.filter
        let one = try await single.resultsWithSummary()
        XCTAssertEqual(one.summary, .spending(net: b.convertedAmountAtRecord!, highest: nil, refunded: nil))
    }
}
