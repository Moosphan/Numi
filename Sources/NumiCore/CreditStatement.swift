import Foundation

public extension AccountType {
    var supportsCredit: Bool { self == .creditCard || self == .liability }
}

public struct CreditTerms: Codable, Equatable, Sendable {
    public let limit: Money
    public let minimum: Money
    public let closingDay: Int
    public let paymentDay: Int
    public let remind: Bool

    public init(limit: Money, minimum: Money, closingDay: Int, paymentDay: Int, remind: Bool) {
        self.limit = limit
        self.minimum = minimum
        self.closingDay = closingDay
        self.paymentDay = paymentDay
        self.remind = remind
    }

    public func valid(for account: Account) -> Bool {
        account.type.supportsCredit && limit.currencyCode == account.balance.currencyCode &&
        minimum.currencyCode == limit.currencyCode && limit.minorUnits > 0 &&
        (0...limit.minorUnits).contains(minimum.minorUnits) &&
        (1...31).contains(closingDay) && (1...31).contains(paymentDay)
    }
}

/// A closing day includes the entire local day. A payment day always follows its close.
public struct CreditStatement: Sendable {
    public let close, due, nextDue, start: Date
    public let used, available, billed, unbilled, minimum: Money
    public let issuedRows, pendingRows: [Transaction]

    public init?(account: Account, records: [Transaction], now: Date = Date(), calendar: Calendar = .current) {
        guard let terms = account.creditTerms, terms.valid(for: account),
              let month = calendar.dateInterval(of: .month, for: now)?.start else { return nil }
        func day(_ given: Int, offset: Int) -> Date? {
            guard let first = calendar.date(byAdding: .month, value: offset, to: month),
                  let count = calendar.range(of: .day, in: .month, for: first)?.count else { return nil }
            return calendar.date(byAdding: .day, value: min(count, given) - 1, to: first)
        }
        func deadline(_ offset: Int) -> Date? {
            guard let date = day(terms.paymentDay, offset: offset),
                  let end = day(terms.closingDay, offset: offset) else { return nil }
            return date > end ? date : day(terms.paymentDay, offset: offset + 1)
        }
        guard let thisClose = day(terms.closingDay, offset: 0) else { return nil }
        let offset = calendar.startOfDay(for: now) > thisClose ? 0 : -1
        guard let end = day(terms.closingDay, offset: offset),
              let prior = day(terms.closingDay, offset: offset - 1),
              let lower = calendar.date(byAdding: .day, value: 1, to: prior),
              let upper = calendar.date(byAdding: .day, value: 1, to: end),
              let payment = deadline(offset), let next = deadline(offset + 1) else { return nil }
        start = lower
        close = end
        due = payment
        nextDue = next
        let rows = records.filter {
            ($0.accountID == account.id || $0.targetAccountID == account.id) &&
            $0.amount.currencyCode == terms.limit.currencyCode && $0.occurredAt >= lower
        }.sorted { $0.occurredAt > $1.occurredAt }
        issuedRows = rows.filter { $0.occurredAt < upper }
        let pending = rows.filter { $0.occurredAt >= upper }
        pendingRows = pending
        let zero = Money.zero(currencyCode: terms.limit.currencyCode)
        guard let debt = try? zero.subtracting(account.balance) else { return nil }
        used = debt.minorUnits > 0 ? debt : zero
        available = used.minorUnits >= terms.limit.minorUnits ? zero :
            Money(minorUnits: terms.limit.minorUnits - used.minorUnits, currencyCode: zero.currencyCode)
        // Carry-in debt belongs to the issued balance. Repayments settle oldest debt first.
        // A linked refund against a fresh purchase only reduces that purchase.
        let newIDs = Set(pending.filter { $0.type == .expense }.map(\.id))
        var fresh = zero, paid = zero
        do {
            for row in pending {
                if row.accountID == account.id && row.type != .income {
                    fresh = try fresh.adding(row.amount)
                } else if let original = row.refundOfTransactionID, newIDs.contains(original) {
                    fresh = try fresh.subtracting(row.amount)
                } else {
                    paid = try paid.adding(row.amount)
                }
            }
        } catch { return nil }
        unbilled = Money(minorUnits: min(used.minorUnits, max(0, fresh.minorUnits)), currencyCode: zero.currencyCode)
        billed = Money(minorUnits: used.minorUnits - unbilled.minorUnits, currencyCode: zero.currencyCode)
        minimum = Money(minorUnits: min(billed.minorUnits, max(0, terms.minimum.minorUnits - max(0, paid.minorUnits))),
                        currencyCode: zero.currencyCode)
    }

    public func reminders(after now: Date, calendar: Calendar = .current) -> [Date] {
        [(due, billed), (nextDue, unbilled)].compactMap { date, balance in
            guard balance.minorUnits > 0, let fire = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: date),
                  fire > now else { return nil }
            return fire
        }
    }
}
