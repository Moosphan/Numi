import Foundation

extension WidgetSnapshot {
    public static func make(
        ledger: Ledger, ledgerIDs: Set<UUID>, records: [Transaction],
        budget: BudgetSetting?, subscriptions: [Subscription], plans: [InstallmentPlan], periods: [InstallmentPeriod],
        rates: ExchangeRateHistory, now: Date, calendar: Calendar, locale: Locale
    ) -> Self {
        let start = calendar.startOfDay(for: now)
        let code = ledger.currencyCode
        let formatter = Money.DisplayFormatter(locale: locale)
        func display(_ money: Money) -> String { formatter.string(for: money) }
        var metrics = Metrics()
        let expenses = records.filter { $0.ledgerID == ledger.id && $0.occurredAt <= now && $0.reportingType == .expense }
        func total(since date: Date) -> String? {
            let sum = try? TransactionSummary.monthly(transactions: expenses.filter { $0.occurredAt >= date },
                                                     currencyCode: code, exchangeRateHistory: rates)
            return sum.map { display($0.expense) }
        }
        metrics.today = total(since: start)
        if let first = calendar.date(byAdding: .day, value: -6, to: start),
           let end = calendar.date(byAdding: .day, value: 1, to: start),
           let days = try? CashflowTrend.daily(transactions: expenses, interval: DateInterval(start: first, end: end),
                                              currencyCode: code, exchangeRateHistory: rates, calendar: calendar) {
            metrics.dailyAmounts = days.map { $0.expense.minorUnits }
            metrics.weekly = total(since: first)
        }
        func owner(_ id: UUID?) -> UUID? { id ?? (ledgerIDs.count == 1 ? ledger.id : nil) }
        let active = subscriptions.filter(\.isEnabled)
        let mine = active.filter { owner($0.ledgerID) == ledger.id }
        let installments = plans.filter { owner($0.ledgerID) == ledger.id }
        let unresolved = (active.map(\.ledgerID) + plans.map(\.ledgerID)).contains { owner($0).map(ledgerIDs.contains) != true }
        if let month = calendar.dateInterval(of: .month, for: now) {
            metrics.monthly = total(since: month.start)
            if let budget, budget.ledgerID == ledger.id, budget.isEnabled, budget.period == .month,
               budget.accountID == nil, budget.categoryID == nil, budget.amount.currencyCode == code,
               let outlook = try? BudgetOutlook(period: .month, amount: budget.amount, records: expenses,
                                               setting: budget, rates: rates, today: now, calendar: calendar) {
                let allowance = MonthlyAllowance(outlook: outlook, subscriptions: mine, plans: installments, periods: periods,
                                                 unresolved: unresolved, today: now, calendar: calendar)
                metrics.available = allowance.available.map(display)
            }
        }
        if let horizon = calendar.date(byAdding: .day, value: 30, to: start) {
            let forecast = UpcomingPlanCashflowForecast.make(subscriptions: mine, installmentPlans: installments,
                installmentPeriods: periods, from: start, through: horizon.addingTimeInterval(-0.001),
                currencyCode: code, calendar: calendar)
            if let next = forecast.items.first {
                metrics.nextName = next.title
                metrics.nextDate = next.dueDate
                metrics.nextAmount = display(next.amount)
            }
        }
        return Self(day: start, locale: locale.identifier, metrics: metrics)
    }
}
