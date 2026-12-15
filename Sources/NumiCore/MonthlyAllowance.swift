import Foundation

public struct MonthlyAllowance: Equatable {
    public let items: [UpcomingPlanCashflowItem]
    public let available: Money?
    public let daily: Money?
    public let reserved: Money?

    public init(outlook: BudgetOutlook, subscriptions: [Subscription], plans: [InstallmentPlan],
                periods: [InstallmentPeriod], unresolved: Bool, today: Date, calendar: Calendar) {
        let remaining = outlook.status.remaining
        guard let range = calendar.dateInterval(of: .month, for: today) else {
            items = []
            available = nil
            daily = nil
            reserved = nil
            return
        }
        let forecast = UpcomingPlanCashflowForecast.make(subscriptions: subscriptions, installmentPlans: plans,
            installmentPeriods: periods, from: range.start, through: range.end.addingTimeInterval(-0.001),
            currencyCode: remaining.currencyCode, calendar: calendar)
        items = forecast.items
        reserved = forecast.total
        guard !unresolved, forecast.excludedCurrencyItemCount == 0, let total = forecast.total,
              let left = try? remaining.subtracting(total) else {
            available = nil
            daily = nil
            return
        }
        available = left
        daily = left.minorUnits >= 0 ? Money(minorUnits: left.minorUnits / Int64(outlook.daysRemaining),
                                             currencyCode: left.currencyCode) : nil
    }
}
