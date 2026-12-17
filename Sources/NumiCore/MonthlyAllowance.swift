import Foundation

public struct MonthlyAllowance: Equatable {
    public let items: [UpcomingPlanCashflowItem]
    public let available: Money?
    public let daily: Money?
    public let reserved: Money?

    public init(outlook: BudgetOutlook, subscriptions: [Subscription], plans: [InstallmentPlan],
                periods: [InstallmentPeriod], unresolved: Bool, today: Date, calendar: Calendar, rates: ExchangeRateHistory? = nil) {
        let remaining = outlook.status.remaining
        let range = outlook.interval
        let forecast = UpcomingPlanCashflowForecast.make(subscriptions: subscriptions, installmentPlans: plans,
            installmentPeriods: periods, from: range.start, through: range.end.addingTimeInterval(-0.001),
            currencyCode: remaining.currencyCode, calendar: calendar, rates: rates, asOf: today,
            isSettled: { outlook.settled.contains(.init(source: $0, date: calendar.startOfDay(for: $1))) })
        items = forecast.items
        reserved = unresolved || forecast.excludedCurrencyItemCount != 0 ? nil : forecast.total
        guard !unresolved, forecast.excludedCurrencyItemCount == 0, let total = forecast.total,
              let left = try? remaining.subtracting(total) else {
            available = nil
            daily = nil
            return
        }
        available = left
        daily = outlook.daysRemaining > 0
            ? Money(minorUnits: max(0, left.minorUnits) / Int64(outlook.daysRemaining), currencyCode: left.currencyCode) : nil
    }
}
