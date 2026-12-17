import Foundation
import NumiCore

struct InsightsPeriods {
    let current: DateInterval
    let previous: DateInterval

    init(interval: DateInterval, dimension: InsightsTimeDimension, custom: Bool, today: Date, calendar: Calendar) {
        if custom {
            current = interval
            previous = InsightsCustomRangePolicy.previousInterval(for: interval, calendar: calendar)
            return
        }

        let step: DateComponents
        switch dimension {
        case .day: step = DateComponents(day: -1)
        case .week: step = DateComponents(day: -7)
        case .month: step = DateComponents(month: -1)
        case .quarter: step = DateComponents(month: -3)
        case .year: step = DateComponents(year: -1)
        }
        let start = calendar.date(byAdding: step, to: interval.start) ?? interval.start
        // Compare through the corresponding local date, clamping e.g. March 31 to February 28.
        if InsightsCustomRangePolicy.contains(today, in: interval),
           let day = calendar.dateInterval(of: .day, for: today),
           let previousDay = calendar.date(byAdding: step, to: day.start),
           let end = calendar.dateInterval(of: .day, for: previousDay)?.end {
            current = DateInterval(start: interval.start, end: day.end)
            previous = DateInterval(start: start, end: min(end, interval.start))
        } else {
            current = interval
            previous = DateInterval(start: start, end: interval.start)
        }
    }
}

/// One ledger/account selection shared by the header, trend, comparisons and drill-downs.
public struct InsightsSnapshot {
    public let transactions: [NumiCore.Transaction]
    public let receipt: MonthlyReceipt?
    public let summary: TransactionSummary
    public let previousSummary: TransactionSummary?
    public let currentInterval: DateInterval
    public let previousInterval: DateInterval?
    public let trend: [CashflowTrendPoint]
    public let expenses: [InsightsDistributionRow]
    public let income: [InsightsDistributionRow]
    public let currentRateMissing: Bool
    public let previousRateMissing: Bool

    public init(
        visible: [NumiCore.Transaction], ledgerID: UUID?, accountID: UUID?,
        categories: [NumiCore.Category], currencyCode: String, history: ExchangeRateHistory,
        interval: DateInterval, dimension: InsightsTimeDimension, custom: Bool,
        compare: Bool, calendar: Calendar, today: Date = Date()
    ) {
        let periods = InsightsPeriods(interval: interval, dimension: dimension, custom: custom, today: today, calendar: calendar)
        var current: [NumiCore.Transaction] = []
        var previous: [NumiCore.Transaction] = []
        for tx in visible where (ledgerID == nil || tx.ledgerID == ledgerID)
            && InsightsAccountFilterPolicy.includes(tx, accountID: accountID) {
            if InsightsCustomRangePolicy.contains(tx.occurredAt, in: periods.current) {
                current.append(tx)
            } else if compare && InsightsCustomRangePolicy.contains(tx.occurredAt, in: periods.previous) {
                previous.append(tx)
            }
        }

        func totals(_ rows: [NumiCore.Transaction]) -> TransactionSummary? {
            try? TransactionSummary.monthly(transactions: rows, currencyCode: currencyCode, exchangeRateHistory: history)
        }
        let currentTotals = totals(current)
        let previousTotals = compare ? totals(previous) : nil
        receipt = compare && !custom && dimension == .month && previousTotals != nil && currentTotals != nil ?
            MonthlyReceipt(previous: previous, current: current, categories: categories, currency: currencyCode, history: history) : nil
        transactions = current
        currentRateMissing = currentTotals == nil
        previousRateMissing = compare && previousTotals == nil
        previousSummary = currentTotals == nil ? nil : previousTotals
        currentInterval = periods.current
        previousInterval = compare ? periods.previous : nil
        let zero = Money.zero(currencyCode: currencyCode)
        summary = currentTotals ?? TransactionSummary(expense: zero, income: zero, balance: zero, recordCount: current.count)
        guard currentTotals != nil else {
            trend = []
            expenses = []
            income = []
            return
        }
        trend = (try? CashflowTrend.daily(
            transactions: current, interval: periods.current, currencyCode: currencyCode,
            exchangeRateHistory: history, calendar: calendar
        )) ?? []

        let byID = Dictionary(categories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        func rows(_ distribution: ([NumiCore.Transaction], String, ExchangeRateHistory?) throws -> [CategoryDistributionItem]) -> [InsightsDistributionRow] {
            let items = (try? distribution(current, currencyCode, history)) ?? []
            let prior = previousTotals == nil ? [] : (try? distribution(previous, currencyCode, history)) ?? []
            let shares = Dictionary(uniqueKeysWithValues: prior.map { ($0.categoryID, $0.percentage) })
            return items.map { item in
                let category = byID[item.categoryID]
                return InsightsDistributionRow(
                    categoryID: item.categoryID,
                    fallbackCategoryName: category?.localizedDisplayName ?? NumiLocalized.string("other.fallback"),
                    fallbackIconName: category?.icon ?? "ellipsis.circle",
                    amount: item.amount,
                    percentage: item.percentage,
                    previousPercentage: prior.isEmpty ? nil : shares[item.categoryID] ?? 0
                )
            }
        }
        expenses = rows(CategoryDistribution.expense)
        income = rows(CategoryDistribution.income)
    }
}

enum InsightsTrendMode: CaseIterable {
    case both, expense, income

    var title: String {
        switch self {
        case .both: NumiLocalized.string("insight.trend.both")
        case .expense: NumiLocalized.string("insight.expense")
        case .income: NumiLocalized.string("insight.income")
        }
    }

    func maximum(_ points: [CashflowTrendPoint]) -> Int64 {
        points.reduce(1) { max($0, self == .income ? 0 : $1.expense.minorUnits, self == .expense ? 0 : $1.income.minorUnits) }
    }

    func transactions(on day: Date, from rows: [NumiCore.Transaction], calendar: Calendar) -> [NumiCore.Transaction] {
        rows.filter {
            calendar.isDate($0.occurredAt, inSameDayAs: day)
                && (($0.reportingType == .income && self != .expense) || ($0.reportingType == .expense && self != .income))
        }.sorted { $0.occurredAt > $1.occurredAt }
    }
}
