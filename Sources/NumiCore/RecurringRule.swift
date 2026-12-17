import Foundation

/// A monthly cash flow has an unadjusted anchor. Moving a payday to Friday must
/// never change the following month's day or consume an extra occurrence.
public struct RecurringRule: Codable, Hashable, Identifiable, Sendable {
    public enum Weekend: String, CaseIterable, Codable, Sendable { case unchanged, earlier, later, lastWeekday }
    public let id: UUID
    public let ledgerID: UUID
    public let accountID: UUID
    public let categoryID: UUID
    public let name: String
    public let income: Bool
    public let amount: Money?
    public let first: Date
    public let weekend: Weekend
    public let count: Int?
    public let end: Date?
    public let automatic: Bool
    public private(set) var index: Int = 0

    public init(id: UUID = UUID(), ledgerID: UUID, accountID: UUID, categoryID: UUID,
                name: String, income: Bool, amount: Money?, first: Date, weekend: Weekend,
                count: Int? = nil, end: Date? = nil, automatic: Bool = false) {
        self.id = id
        self.ledgerID = ledgerID
        self.accountID = accountID
        self.categoryID = categoryID
        self.name = name
        self.income = income
        self.amount = amount
        self.first = first
        self.weekend = weekend
        self.count = count
        self.end = end
        self.automatic = automatic && amount != nil
    }

    public var valid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && index >= 0 && index <= 12000 &&
        (count.map { (1...1200).contains($0) && index <= $0 } ?? true) &&
        (amount.map { $0.minorUnits > 0 } ?? !automatic)
    }

    public func due(calendar: Calendar = .current) -> Date? {
        guard valid, index < (count ?? 12000),
              let day = calendar.date(byAdding: .month, value: index, to: calendar.startOfDay(for: first)) else { return nil }
        var result = weekend == .lastWeekday ? Subscription.monthEndDate(containing: day, calendar: calendar) : day
        if weekend != .unchanged {
            for _ in 0..<7 where calendar.isDateInWeekend(result) {
                guard let adjusted = calendar.date(byAdding: .day, value: weekend == .later ? 1 : -1, to: result) else { return nil }
                result = adjusted
            }
        }
        if let end, result > calendar.startOfDay(for: end) { return nil }
        return result
    }

    public func advanced() -> Self {
        var copy = self
        if valid { copy.index += 1 }
        return copy
    }
}

public struct AccountProjection: Sendable {
    public struct Event: Sendable {
        public let day: Date
        public let amount: Money?
        public let income: Bool
        public init(day: Date, amount: Money?, income: Bool) {
            self.day = day
            self.amount = amount
            self.income = income
        }
    }
    public let balance: Money?
    public let firstShortfall: Date?
    public let incomplete: Bool

    public init(balance: Money, events: [Event], calendar: Calendar = .current) {
        var total = balance
        var first: Date?
        var missing = false
        let groups = Dictionary(grouping: events) { calendar.startOfDay(for: $0.day) }
        do {
            for day in groups.keys.sorted() {
                for event in groups[day] ?? [] {
                    guard let amount = event.amount else { missing = true; continue }
                    total = event.income ? try total.adding(amount) : try total.subtracting(amount)
                }
                if first == nil && total.minorUnits < 0 { first = day }
            }
            self.balance = total
            firstShortfall = first
            incomplete = missing
        } catch {
            self.balance = nil
            firstShortfall = nil
            incomplete = true
        }
    }
}
