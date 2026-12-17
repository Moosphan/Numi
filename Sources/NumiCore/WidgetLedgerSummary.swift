import Foundation

extension WidgetSnapshot {
    public static func make(
        ledger: Ledger, ledgerIDs: Set<UUID>, records: [Transaction], categories: [Category] = [],
        budget: BudgetSetting?, subscriptions: [Subscription], plans: [InstallmentPlan], periods: [InstallmentPeriod],
        rates: ExchangeRateHistory, now: Date, calendar: Calendar, locale: Locale
    ) -> Self {
        let start = calendar.startOfDay(for: now)
        let code = ledger.currencyCode
        let formatter = Money.DisplayFormatter(locale: locale)
        func display(_ money: Money) -> String { formatter.string(for: money) }
        var metrics = Metrics()
        let expenses = records.filter { $0.ledgerID == ledger.id && $0.occurredAt <= now && $0.reportingType == .expense }
        func total(_ rows: [Transaction]) -> Money? {
            try? TransactionSummary.monthly(transactions: rows, currencyCode: code, exchangeRateHistory: rates).expense
        }
        metrics.today = total(expenses.filter { $0.occurredAt >= start }).map(display)
        if let first = calendar.date(byAdding: .day, value: -6, to: start),
           let end = calendar.date(byAdding: .day, value: 1, to: start),
           let days = try? CashflowTrend.daily(transactions: expenses, interval: DateInterval(start: first, end: end),
                                              currencyCode: code, exchangeRateHistory: rates, calendar: calendar) {
            metrics.dailyAmounts = days.map { $0.expense.minorUnits }
            let week = expenses.filter { $0.occurredAt >= first }
            if let current = total(week) {
                metrics.weekly = display(current)
                if let previousStart = calendar.date(byAdding: .day, value: -7, to: first) {
                    let previous = expenses.filter { $0.occurredAt >= previousStart && $0.occurredAt < first }
                    if !previous.isEmpty, let prior = total(previous),
                       let difference = try? current.minorUnits >= prior.minorUnits
                        ? current.subtracting(prior) : prior.subtracting(current) {
                        metrics.changeDirection = current == prior ? .flat : (current.minorUnits > prior.minorUnits ? .up : .down)
                        metrics.changeAmount = display(difference)
                    }
                }
            }
        }
        func owner(_ id: UUID?) -> UUID? { id ?? (ledgerIDs.count == 1 ? ledger.id : nil) }
        let active = subscriptions.filter(\.isEnabled)
        let mine = active.filter { owner($0.ledgerID) == ledger.id }
        let installments = plans.filter { owner($0.ledgerID) == ledger.id }
        let unresolved = (active.map(\.ledgerID) + plans.map(\.ledgerID)).contains { owner($0).map(ledgerIDs.contains) != true }
        if let month = calendar.dateInterval(of: .month, for: now) {
            metrics.monthly = total(expenses.filter { $0.occurredAt >= month.start }).map(display)
            if let budget, budget.ledgerID == ledger.id, budget.isEnabled, budget.isGeneral, budget.amount.currencyCode == code,
               let outlook = try? BudgetOutlook(period: budget.period, amount: budget.amount, records: expenses,
                                               setting: budget, rates: rates, today: now, calendar: calendar) {
                let allowance = MonthlyAllowance(outlook: outlook, subscriptions: mine, plans: installments, periods: periods,
                                                 unresolved: unresolved, today: now, calendar: calendar, rates: rates)
                metrics.dailyAllowance = allowance.daily.map(display)
                metrics.available = allowance.available.map(display)
            }
        }
        if let next = UpcomingPlanCashflowForecast.nextPayment(subscriptions: mine, plans: installments,
            periods: periods, currencyCode: code, now: now, calendar: calendar) {
            metrics.nextName = next.title
            metrics.nextDate = next.dueDate
            metrics.nextAmount = display(next.amount)
        } else if metrics.weekly != nil,
                  let first = calendar.date(byAdding: .day, value: -6, to: start),
                  let item = leadingExpense(in: expenses.filter { $0.occurredAt >= first }, currency: code, rates: rates),
                  let category = categories.first(where: { $0.id == item.categoryID && !$0.isHidden }) {
            metrics.leadingCategory = category.localizedDisplayName
            metrics.leadingAmount = display(item.amount)
        }
        return Self(day: start, locale: locale.identifier, metrics: metrics,
                    capturedAt: calendar.dateInterval(of: .minute, for: now)?.start ?? now)
    }

    /// Input is limited to the active ledger and the selected seven calendar days.
    public static func leadingExpense(in records: [Transaction], currency: String,
                                      rates: ExchangeRateHistory) -> CategoryDistributionItem? {
        try? CategoryDistribution.expense(transactions: records, currencyCode: currency, exchangeRateHistory: rates).first
    }
}
