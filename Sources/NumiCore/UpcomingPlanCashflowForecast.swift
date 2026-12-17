import Foundation

public enum UpcomingPlanCashflowKind: Int, Equatable, Sendable {
    case subscription
    case installment
}

public struct UpcomingPlanCashflowItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let sourceID: UUID?
    public let kind: UpcomingPlanCashflowKind
    public let title: String
    public let dueDate: Date
    public let amount: Money
    public let logo: PlanLogo?

    public init(id: String, sourceID: UUID? = nil, kind: UpcomingPlanCashflowKind, title: String, dueDate: Date, amount: Money, logo: PlanLogo? = nil) {
        self.sourceID = sourceID
        self.id = id
        self.kind = kind
        self.title = title
        self.dueDate = dueDate
        self.amount = amount
        self.logo = logo
    }
}

/// A read-only outlook based on scheduled subscriptions and unpaid installment periods.
/// It never creates transactions and excludes amounts that cannot be safely summed in
/// the requested currency.
public struct UpcomingPlanCashflowForecast: Equatable, Sendable {
    public let items: [UpcomingPlanCashflowItem]
    /// Nil when the sum cannot be represented in minor units.
    public let total: Money?
    public let excludedCurrencyItemCount: Int

    public static func make(
        subscriptions: [Subscription],
        installmentPlans: [InstallmentPlan],
        installmentPeriods: [InstallmentPeriod],
        from startDate: Date,
        through endDate: Date,
        currencyCode: String,
        calendar: Calendar = .current,
        rates: ExchangeRateHistory? = nil,
        asOf: Date? = nil,
        isSettled: (UUID, Date) -> Bool = { _, _ in false }
    ) -> UpcomingPlanCashflowForecast {
        let normalizedCurrency = currencyCode.uppercased()
        let plansByID = Dictionary(uniqueKeysWithValues: installmentPlans.map { ($0.id, $0) })
        var items: [UpcomingPlanCashflowItem] = []
        var excludedCurrencyItemCount = 0
        // Keep the original price for linking a manual payment. Only convert the reserved total.
        func converted(_ amount: Money, due: Date) -> Money? {
            if amount.currencyCode == normalizedCurrency { return amount }
            return rates?.convert(amount, to: normalizedCurrency, on: min(asOf ?? due, due))
        }

        for subscription in subscriptions where subscription.isEnabled {
            for dueDate in subscription.dueDates(through: endDate, calendar: calendar) where dueDate >= startDate {
                if isSettled(subscription.id, dueDate) { continue }
                let price = dueDate == subscription.nextBillingDate ? subscription.nextPrice : subscription.amount
                guard converted(price, due: dueDate) != nil else {
                    excludedCurrencyItemCount += 1
                    continue
                }
                items.append(UpcomingPlanCashflowItem(
                    id: "subscription-\(subscription.id.uuidString)-\(dueDate.timeIntervalSinceReferenceDate)",
                    sourceID: subscription.id, kind: .subscription,
                    title: subscription.name,
                    dueDate: dueDate,
                    amount: price, logo: subscription.logo
                ))
            }
        }

        for period in installmentPeriods where !period.isPaid && !period.isSkipped && period.dueDate >= startDate && period.dueDate <= endDate {
            guard let plan = plansByID[period.planID] else { continue }
            let amount = plan.amount(for: period.periodIndex)
            if isSettled(period.id, period.dueDate) { continue }
            guard converted(amount, due: period.dueDate) != nil else {
                excludedCurrencyItemCount += 1
                continue
            }
            items.append(UpcomingPlanCashflowItem(
                id: "installment-\(period.id.uuidString)",
                sourceID: period.id, kind: .installment,
                title: plan.name,
                dueDate: period.dueDate,
                amount: amount, logo: plan.logo
            ))
        }

        let sortedItems = items.sorted {
            if $0.dueDate != $1.dueDate { return $0.dueDate < $1.dueDate }
            return $0.kind.rawValue < $1.kind.rawValue
        }
        let total = try? sortedItems.reduce(Money.zero(currencyCode: normalizedCurrency)) { partial, item in
            guard let price = converted(item.amount, due: item.dueDate) else { throw CocoaError(.coderInvalidValue) }
            return try partial.adding(price)
        }
        return UpcomingPlanCashflowForecast(
            items: sortedItems,
            total: total,
            excludedCurrencyItemCount: excludedCurrencyItemCount
        )
    }
}

public extension UpcomingPlanCashflowForecast {
    static func nextPayment(subscriptions: [Subscription], plans: [InstallmentPlan], periods: [InstallmentPeriod],
                            currencyCode: String, now: Date, calendar: Calendar) -> UpcomingPlanCashflowItem? {
        let start = calendar.startOfDay(for: now)
        guard let horizon = calendar.date(byAdding: .day, value: 30, to: start) else { return nil }
        return make(subscriptions: subscriptions, installmentPlans: plans, installmentPeriods: periods,
                    from: start, through: Date(timeIntervalSinceReferenceDate: horizon.timeIntervalSinceReferenceDate.nextDown),
                    currencyCode: currencyCode, calendar: calendar).items.first
    }
}
