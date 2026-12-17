import Foundation

/// One pass over visible ledger rows, off the UI actor. No notes, account names
/// or amounts are retained in the calendar projection.
public struct GrowthFacts: Sendable {
    typealias Metric = GrowthBadge.Metric
    public let ledgerID: UUID
    public let calendar: Calendar
    public let today: Date
    public let todayKey: Int
    public internal(set) var entries = Set<Date>()
    public internal(set) var expenses = Set<Int>()
    public internal(set) var wishes: [Wish] = []
    var dates: [Metric: [Date]] = [:]

    public init(ledger: Ledger, transactions: [Transaction], wishes: [Wish] = [],
                history: ExchangeRateHistory = .init(), budget: BudgetSetting? = nil,
                subscriptions: [Subscription] = [], plans: [InstallmentPlan] = [],
                periods: [InstallmentPeriod] = [], now: Date, calendar source: Calendar) {
        ledgerID = ledger.id
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = source.timeZone
        calendar.firstWeekday = source.firstWeekday
        self.calendar = calendar
        today = calendar.startOfDay(for: now)
        todayKey = GrowthDay.key(now, calendar: calendar)
        let subscriptions = Set(subscriptions.filter { $0.ledgerID == ledger.id }.map(\.id))
        var months: [Int: [Transaction]] = [:]
        var currencies: [String: Date] = [:]
        let installments = Dictionary(grouping: periods, by: \.planID)
        let paymentIDs = Set(periods.compactMap(\.transactionID))
        var payments: [UUID: Date] = [:]
        for row in transactions where row.ledgerID == ledger.id && row.occurredAt <= now {
            if paymentIDs.contains(row.id) { payments[row.id] = row.occurredAt }
            let day = calendar.startOfDay(for: row.occurredAt)
            entries.insert(day)
            dates[.entries, default: []].append(day)
            let key = GrowthDay.key(day, calendar: calendar)
            if row.type == .expense && row.loanID == nil { expenses.insert(key) }
            if row.isRefundReceipt { dates[.refund, default: []].append(day) }
            if let match = row.matchedPlan, subscriptions.contains(match) {
                dates[.subscription, default: []].append(day)
            }
            currencies[row.amount.currencyCode] = min(day, currencies[row.amount.currencyCode] ?? day)
            if row.reportingType == .income || row.reportingType == .expense {
                months[key / 100, default: []].append(row)
            }
        }
        dates[.currencies] = Array(currencies.values)
        var chain: [Date] = []
        for month in months.keys.sorted() where month < todayKey / 100 {
            guard let records = months[month], let first = GrowthDay.date(month * 100 + 1, calendar: calendar),
                  let end = calendar.date(byAdding: .month, value: 1, to: first),
                  let summary = try? TransactionSummary.monthly(transactions: records, currencyCode: ledger.currencyCode,
                                                                 exchangeRateHistory: history) else { continue }
            if summary.balance.minorUnits > 0 { dates[.positive, default: []].append(end) }
            // Compare with the current monthly cap, not a reconstructed historical budget.
            if let budget, budget.ledgerID == ledger.id, budget.period == .month, budget.isEnabled,
               budget.accountID == nil && budget.categoryID == nil, budget.amount.currencyCode == ledger.currencyCode,
               summary.expense.minorUnits <= budget.amount.minorUnits {
                if chain.last != first { chain.removeAll() }
                chain.append(end)
                if chain.count > dates[.budget, default: []].count { dates[.budget] = chain }
            }
        }
        for plan in plans where plan.ledgerID == ledger.id {
            guard let parts = installments[plan.id], !parts.isEmpty, parts.count == plan.periodCount,
                  parts.allSatisfy({ $0.isPaid && !$0.isSkipped }) else { continue }
            let ids = parts.compactMap(\.transactionID)
            let posted = ids.compactMap { payments[$0] }
            guard posted.count == ids.count else { continue }
            dates[.paid, default: []].append(posted.max() ?? today)
        }
        self.wishes = wishes.filter { $0.ledgerID == ledger.id && $0.valid && $0.amount.currencyCode == ledger.currencyCode }
        for wish in self.wishes {
            for entry in wish.entries where entry.date <= now && entry.change.minorUnits > 0 {
                dates[.deposit, default: []].append(entry.date)
            }
            if wish.saved == wish.amount, let date = wish.entries.last?.date, date <= now {
                dates[.wish, default: []].append(date)
            }
        }
        // Retain only the earliest dates needed by the published thresholds.
        for key in Array(dates.keys) {
            let limit = GrowthBadge.all.lazy.filter { $0.metric == key }.map(\.target).max() ?? 1
            dates[key] = Array((dates[key] ?? []).sorted().prefix(limit))
        }
    }
}
