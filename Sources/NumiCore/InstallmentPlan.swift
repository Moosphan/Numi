import Foundation

// MARK: - Installment Plan

public struct InstallmentPlan: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public var ledgerID: UUID?
    public var logo: PlanLogo?
    public var name: String
    public var totalAmount: Money
    public var feePerPeriod: Money
    public var periodCount: Int
    public var firstPaymentDate: Date
    public var accountID: UUID?
    public var categoryID: UUID?
    public var note: String

    public init(
        id: UUID = UUID(),
        ledgerID: UUID? = nil,
        name: String,
        totalAmount: Money,
        feePerPeriod: Money,
        periodCount: Int,
        firstPaymentDate: Date,
        accountID: UUID? = nil,
        categoryID: UUID? = nil,
        note: String = ""
    ) {
        self.id = id
        self.ledgerID = ledgerID
        self.name = name
        self.totalAmount = totalAmount
        self.feePerPeriod = feePerPeriod
        self.periodCount = periodCount
        self.firstPaymentDate = firstPaymentDate
        self.accountID = accountID
        self.categoryID = categoryID
        self.note = note
    }

    /// 每期应付金额（含手续费）
    public var amountPerPeriod: Money { amount(for: 0) }

    /// Zero-based. Keep the regular payment stable and settle any minor units at the end.
    public func amount(for index: Int) -> Money {
        let count = Int64(max(1, periodCount))
        let remainder = index == periodCount - 1 ? totalAmount.minorUnits % count : 0
        return Money(minorUnits: totalAmount.minorUnits / count + remainder + feePerPeriod.minorUnits,
                     currencyCode: totalAmount.currencyCode)
    }

    public func nextAmount(in periods: [InstallmentPeriod]) -> Money {
        amount(for: nextPendingInstallmentPeriod(from: periods)?.periodIndex ?? periodCount - 1)
    }

    /// 根据首期日期生成所有期次的到期日
    public func generateDueDates(calendar: Calendar = .current) -> [Date] {
        (0..<periodCount).compactMap { index in
            calendar.date(byAdding: .month, value: index, to: firstPaymentDate)
        }
    }

    /// Editing the term must preserve every settled, skipped or linked installment.
    public func minimumPeriodCount(in periods: [InstallmentPeriod]) -> Int {
        periods.reduce(1) { count, period in
            guard period.planID == id, period.isPaid || period.isSkipped || period.transactionID != nil else {
                return count
            }
            return max(count, period.periodIndex + 1)
        }
    }

    public func nextPendingInstallmentPeriod(from periods: [InstallmentPeriod]) -> InstallmentPeriod? {
        periods
            .filter { $0.planID == id && !$0.isPaid && !$0.isSkipped }
            .min { $0.periodIndex < $1.periodIndex }
    }
}

// MARK: - Installment Period

public struct InstallmentPeriod: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let planID: UUID
    public var periodIndex: Int
    public var dueDate: Date
    public var isRecorded: Bool
    public var isPaid: Bool
    public var isSkipped: Bool
    public var transactionID: UUID?

    public init(
        id: UUID = UUID(),
        planID: UUID,
        periodIndex: Int,
        dueDate: Date,
        isRecorded: Bool = false,
        isPaid: Bool = false,
        isSkipped: Bool = false,
        transactionID: UUID? = nil
    ) {
        self.id = id
        self.planID = planID
        self.periodIndex = periodIndex
        self.dueDate = dueDate
        self.isRecorded = isRecorded
        self.isPaid = isPaid
        self.isSkipped = isSkipped
        self.transactionID = transactionID
    }

    public func isOverdue(asOf date: Date = Date()) -> Bool {
        !isPaid && !isSkipped && dueDate < date
    }

    public func reminderDate(daysBefore: Int = 1, calendar: Calendar = .current) -> Date? {
        guard !isPaid, !isSkipped, daysBefore >= 0 else { return nil }
        return calendar.date(byAdding: .day, value: -daysBefore, to: dueDate)
    }
}
