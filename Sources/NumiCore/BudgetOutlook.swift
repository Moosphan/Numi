import Foundation

/// Records are scoped to one ledger. Both remaining and elapsed days include today.
public struct BudgetOutlook: Equatable, Sendable {
    struct Payment: Hashable, Sendable {
        let source: UUID
        let date: Date
    }
    let settled: Set<Payment>
    public let interval: DateInterval
    public let spent: Money
    public let carryover: Money
    public let status: BudgetStatus
    public let daysRemaining: Int
    public let timeProgress: Double
    public let projectedBalance: Money?

    public init(period: BudgetPeriod, amount: Money, records: [Transaction], setting: BudgetSetting? = nil,
                rates: ExchangeRateHistory? = nil, today: Date, calendar: Calendar = .current) throws {
        let cycle = setting?.cycle ?? BudgetCycle()
        let window = try cycle.window(for: period, at: today, calendar: calendar)
        let range = window.current
        interval = range
        guard let lastDay = calendar.date(byAdding: .day, value: -1, to: range.end) else {
            throw CocoaError(.coderInvalidValue)
        }
        let ledgerRows = setting.map { budget in records.filter { $0.ledgerID == budget.ledgerID } } ?? records
        settled = Set(ledgerRows.compactMap { row in
            guard row.occurredAt <= today, row.reportingType == .expense, let id = row.matchedPlan,
                  let due = row.planDueDate else { return nil }
            return Payment(source: id, date: calendar.startOfDay(for: due))
        })
        func spending(_ interval: DateInterval) throws -> Money {
            try BudgetSpendingCalculator.spending(from: ledgerRows,
                categoryID: setting?.categoryID, accountID: setting?.accountID,
                currencyCode: amount.currencyCode, exchangeRateHistory: rates,
                tag: cycle.tag, interval: interval, through: today)
        }
        spent = try spending(range)
        if let setting, setting.isEnabled, setting.isRolloverEnabled, let previous = window.previous {
            let balance = try amount.subtracting(spending(previous))
            carryover = cycle.includeOverspend || balance.minorUnits > 0 ? balance : .zero(currencyCode: amount.currencyCode)
        } else {
            carryover = .zero(currencyCode: amount.currencyCode)
        }
        let available = try amount.adding(carryover)
        let limit = BudgetLimit(amount: available, period: period, startsOn: range.start, endsOn: lastDay)
        status = try BudgetCalculator.status(for: limit, spent: spent, today: max(range.start, today), calendar: calendar)
        let length = max(1, calendar.dateComponents([.day], from: range.start, to: range.end).day ?? 1)
        daysRemaining = max(0, calendar.dateComponents([.day], from: max(range.start, calendar.startOfDay(for: today)), to: range.end).day ?? 1)
        let elapsed = min(length, max(1, length - daysRemaining + 1))
        timeProgress = today < range.start ? 0 : Double(elapsed) / Double(length)
        var estimate = Decimal(available.minorUnits) - Decimal(spent.minorUnits) * Decimal(length) / Decimal(elapsed)
        var rounded: Decimal = 0
        NSDecimalRound(&rounded, &estimate, 0, .plain)
        projectedBalance = Int64(NSDecimalNumber(decimal: rounded).stringValue).map {
            Money(minorUnits: $0, currencyCode: amount.currencyCode)
        }
    }
}
