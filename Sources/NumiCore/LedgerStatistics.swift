import Foundation

/// All-time activity and spending for one ledger, based on its visible records.
public struct LedgerStatistics: Equatable, Sendable {
    public let recordCount: Int
    /// Distinct local days with any record, including income and transfers.
    public let recordDays: Int
    /// Consecutive recording days ending today, or yesterday if today is still empty.
    public let streakDays: Int
    /// Total expenses divided by record days, rounded to the ledger's minor unit.
    public let averageDailyExpense: Money?
    public let topExpenseCategoryID: UUID?
    public let hasUnavailableHistoricalRate: Bool

    public init(
        ledger: Ledger?,
        transactions: [Transaction],
        exchangeRateHistory: ExchangeRateHistory,
        now: Date = Date(),
        calendar: Calendar = .current
    ) {
        var count = 0
        var days = Set<Date>()
        var expense = Decimal.zero
        var categoryTotals: [UUID: Decimal] = [:]
        var missingRate = false

        if let ledger {
            for transaction in transactions where transaction.ledgerID == ledger.id {
                count += 1
                days.insert(calendar.startOfDay(for: transaction.occurredAt))
                guard transaction.reportingType == .expense, !missingRate else { continue }
                guard let amount = try? TransactionSummary.normalizedAmount(
                    transaction,
                    currencyCode: ledger.currencyCode,
                    exchangeRateHistory: exchangeRateHistory
                ) else {
                    // Continue counting activity, but never show partial amounts or rankings.
                    missingRate = true
                    continue
                }
                let units = Decimal(amount.minorUnits) * (transaction.isRefundReceipt ? -1 : 1)
                expense += units
                if let categoryID = transaction.reportingCategory {
                    categoryTotals[categoryID, default: .zero] += units
                }
            }
        }

        recordCount = count
        recordDays = days.count
        streakDays = Self.streak(in: days, now: now, calendar: calendar)
        hasUnavailableHistoricalRate = missingRate
        guard let ledger, !missingRate else {
            averageDailyExpense = nil
            topExpenseCategoryID = nil
            return
        }

        var average = expense / Decimal(max(recordDays, 1))
        var rounded = Decimal.zero
        NSDecimalRound(&rounded, &average, 0, .plain)
        averageDailyExpense = Int64(exactly: NSDecimalNumber(decimal: rounded)).map {
            Money(minorUnits: $0, currencyCode: ledger.currencyCode)
        }
        topExpenseCategoryID = categoryTotals.max {
            if $0.value == $1.value { return $0.key.uuidString > $1.key.uuidString }
            return $0.value < $1.value
        }?.key
    }

    private static func streak(in days: Set<Date>, now: Date, calendar: Calendar) -> Int {
        var day = calendar.startOfDay(for: now)
        var count = days.contains(day) ? 1 : 0
        while let previous = calendar.date(byAdding: .day, value: -1, to: day) {
            day = calendar.startOfDay(for: previous)
            guard days.contains(day) else { break }
            count += 1
        }
        return count
    }
}
