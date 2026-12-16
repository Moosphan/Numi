import Foundation

/// A reservation, not a transfer. Only the confirmed purchase affects an account.
public struct Wish: Codable, Identifiable, Equatable, Sendable {
    public struct Entry: Codable, Identifiable, Equatable, Sendable {
        public let id: UUID
        public let date: Date
        public let change: Money
    }

    public let id: UUID
    public let ledgerID: UUID
    public var name: String
    public var logo: PlanLogo?
    public var amount: Money
    public var deadline: Date
    public private(set) var entries: [Entry] = []
    public private(set) var purchased = false

    public init(ledgerID: UUID, name: String, logo: PlanLogo?, amount: Money, deadline: Date) {
        self.id = UUID()
        self.ledgerID = ledgerID
        self.name = name
        self.logo = logo
        self.amount = amount
        self.deadline = deadline
    }

    public var saved: Money? {
        var sum = Money.zero(currencyCode: amount.currencyCode)
        for entry in entries {
            guard entry.change.minorUnits != 0, let next = try? sum.adding(entry.change),
                  next.minorUnits >= 0 else { return nil }
            sum = next
        }
        return sum
    }

    public var valid: Bool {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              amount.minorUnits > 0, let saved, saved.minorUnits <= amount.minorUnits,
              !purchased || saved == amount, Set(entries.map(\.id)).count == entries.count else { return false }
        if case .image(let data) = logo { return !data.isEmpty && data.count <= 192 * 1024 }
        return true
    }

    public func applying(_ change: Money, at date: Date = Date()) -> Wish? {
        guard !purchased else { return nil }
        var copy = self
        copy.entries.append(Entry(id: UUID(), date: date, change: change))
        return copy.valid ? copy : nil
    }

    public func completed() -> Wish? {
        guard !purchased, valid, saved == amount else { return nil }
        var copy = self
        copy.purchased = true
        return copy
    }

    public func progress(today: Date, calendar: Calendar) -> (monthly: Money, estimate: Date?)? {
        guard let saved, let status = SavingsTarget(amount: amount, deadline: deadline, accountID: nil, manual: saved)
            .progress(accounts: [], today: today, calendar: calendar) else { return nil }
        guard saved.minorUnits > 0, amount.minorUnits > saved.minorUnits,
              let first = entries.first?.date,
              let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: first),
                                                 to: calendar.startOfDay(for: today)).day, days >= 7
        else { return (status.monthly, nil) }
        let remaining = ceil(Double(amount.minorUnits - saved.minorUnits) * Double(days) / Double(saved.minorUnits))
        guard remaining <= 36525 else { return (status.monthly, nil) }
        return (status.monthly, calendar.date(byAdding: .day, value: Int(remaining), to: today))
    }
}
