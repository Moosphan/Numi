import Foundation

/// Records are scoped to one ledger. Both remaining and elapsed days include today.
public struct BudgetOutlook: Equatable, Sendable {
    public let spent: Money
    public let carryover: Money
    public let status: BudgetStatus
    public let daysRemaining: Int
    public let timeProgress: Double
    public let projectedBalance: Money?

    public init(period: BudgetPeriod, amount: Money, records: [Transaction], setting: BudgetSetting? = nil,
                rates: ExchangeRateHistory? = nil, today: Date, calendar: Calendar = .current) throws {
        let component: Calendar.Component = period == .month ? .month : .weekOfYear
        guard let range = calendar.dateInterval(of: component, for: today),
              let lastDay = calendar.date(byAdding: .day, value: -1, to: range.end) else {
            throw CocoaError(.coderInvalidValue)
        }
        func spending(_ interval: DateInterval) throws -> Money {
            try BudgetSpendingCalculator.spending(
                from: records.filter { $0.occurredAt >= interval.start && $0.occurredAt < interval.end },
                categoryID: setting?.categoryID, accountID: setting?.accountID,
                currencyCode: amount.currencyCode, exchangeRateHistory: rates)
        }
        let throughToday = calendar.dateInterval(of: .day, for: today)?.end ?? today
        spent = try spending(DateInterval(start: range.start, end: min(range.end, throughToday)))
        if let setting, setting.isEnabled, setting.isRolloverEnabled,
           let previous = calendar.date(byAdding: component, value: -1, to: range.start) {
            carryover = try BudgetCalculator.unusedCarryover(
                budgetAmount: amount, previousSpent: spending(DateInterval(start: previous, end: range.start)))
        } else {
            carryover = .zero(currencyCode: amount.currencyCode)
        }
        let available = try amount.adding(carryover)
        let limit = BudgetLimit(amount: available, period: period, startsOn: range.start, endsOn: lastDay)
        status = try BudgetCalculator.status(for: limit, spent: spent, today: today, calendar: calendar)
        let length = max(1, calendar.dateComponents([.day], from: range.start, to: range.end).day ?? 1)
        daysRemaining = max(1, calendar.dateComponents([.day], from: calendar.startOfDay(for: today), to: range.end).day ?? 1)
        let elapsed = max(1, length - daysRemaining + 1)
        timeProgress = Double(elapsed) / Double(length)
        var estimate = Decimal(available.minorUnits) - Decimal(spent.minorUnits) * Decimal(length) / Decimal(elapsed)
        var rounded: Decimal = 0
        NSDecimalRound(&rounded, &estimate, 0, .plain)
        projectedBalance = Int64(NSDecimalNumber(decimal: rounded).stringValue).map {
            Money(minorUnits: $0, currencyCode: amount.currencyCode)
        }
    }
}
