import Foundation

public struct SavingsTarget: Codable, Equatable, Sendable {
    public var amount: Money
    public var deadline: Date
    public var accountID: UUID?
    public var manual: Money

    public init(amount: Money, deadline: Date, accountID: UUID?, manual: Money) {
        self.amount = amount
        self.deadline = deadline
        self.accountID = accountID
        self.manual = manual
    }

    public func progress(accounts: [Account], today: Date, calendar: Calendar) -> (saved: Money, monthly: Money)? {
        var saved = manual
        if let accountID {
            guard let linked = accounts.first(where: { $0.id == accountID && !$0.isHidden }) else { return nil }
            saved = linked.balance
        }
        guard let gap = try? amount.subtracting(saved), amount.minorUnits > 0 else { return nil }
        let start = calendar.dateInterval(of: .month, for: today)?.start ?? today
        let months = Int64(max(1, (calendar.dateComponents([.month], from: start, to: deadline).month ?? 0) + 1))
        let units = max(0, gap.minorUnits)
        return (saved, Money(minorUnits: units / months + (units % months > 0 ? 1 : 0), currencyCode: amount.currencyCode))
    }
}
