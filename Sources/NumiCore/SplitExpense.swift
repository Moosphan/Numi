import Foundation

/// Every part owns exactly one debit and category. The last part receives the exact remainder.
public struct SplitExpense: Sendable {
    public struct Part: Sendable {
        public let accountID: UUID
        public let categoryID: UUID
        public let amount: Money?
        public let collect: Bool
        public init(accountID: UUID, categoryID: UUID, amount: Money?, collect: Bool = false) {
            self.accountID = accountID
            self.categoryID = categoryID
            self.amount = amount
            self.collect = collect
        }
    }

    public let total: Money
    public let rows: [Transaction]
    public let personal: Money

    public init?(ledgerID: UUID, total: Money, date: Date, note: String, parts: [Part]) {
        guard parts.count >= 2, parts.last?.amount == nil, total.minorUnits > 0 else { return nil }
        var remaining = total
        var own = Money.zero(currencyCode: total.currencyCode)
        var entries = [Transaction]()
        let group = UUID()
        for (index, part) in parts.enumerated() {
            guard let amount = part.amount ?? (index == parts.count - 1 ? remaining : nil),
                  amount.minorUnits > 0, amount.minorUnits <= remaining.minorUnits,
                  let left = try? remaining.subtracting(amount) else { return nil }
            if !part.collect {
                guard let sum = try? own.adding(amount) else { return nil }
                own = sum
            }
            remaining = left
            let id = UUID()
            var row = Transaction(id: id, type: .expense, amount: amount, occurredAt: date,
                                  categoryID: part.categoryID, accountID: part.accountID, ledgerID: ledgerID,
                                  note: note, reimbursementID: part.collect ? id : nil)
            row.splitID = group
            entries.append(row)
        }
        guard own.minorUnits > 0 else { return nil }
        self.total = total
        personal = own
        rows = entries
    }
}
