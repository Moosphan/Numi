import Foundation

/// One ledger and one currency. The caller resolves legacy unassigned plans before review.
public struct SubscriptionReview: Sendable {
    public let annual: Money?
    public let actual: Money?
    public let suggestions: [Subscription]
    public let overlaps: [[Subscription]]
    public var monthly: Money? {
        annual.map { Money(minorUnits: $0.minorUnits / 12 + ($0.minorUnits % 12 >= 6 ? 1 : 0), currencyCode: $0.currencyCode) }
    }

    public init(ledger: Ledger, subscriptions: [Subscription], records: [Transaction],
                now: Date = Date(), calendar: Calendar = .current) {
        let code = ledger.currencyCode
        let plans = subscriptions.filter { ($0.ledgerID ?? ledger.id) == ledger.id && $0.amount.currencyCode == code }
        let start = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .year, value: 1, to: start) ?? start
        let active = plans.filter { $0.scheduled($0.nextBillingDate, calendar: calendar) }
        annual = try? active.reduce(Money.zero(currencyCode: code)) { sum, plan in
            var total = sum
            for day in plan.dueDates(through: end, calendar: calendar) where start <= day && day < end {
                total = try total.adding(day == plan.nextBillingDate ? plan.nextPrice : plan.amount)
            }
            return total
        }
        let ids = Set(plans.map(\.id))
        let local = records.filter { $0.ledgerID == ledger.id && $0.occurredAt <= now && $0.amount.currencyCode == code }
        let paid = local.filter { $0.type == .expense && $0.matchedPlan.map(ids.contains) == true }
        let charges = Set(paid.map(\.id))
        actual = try? local.reduce(Money.zero(currencyCode: code)) { sum, row in
            if charges.contains(row.id) { return try sum.adding(row.amount) }
            if row.type == .income, row.refundOfTransactionID.map(charges.contains) == true {
                return try sum.subtracting(row.amount)
            }
            return sum
        }
        overlaps = Dictionary(grouping: active.filter { $0.categoryID != nil }, by: \.categoryID)
            .values.filter { $0.count > 1 }.sorted { $0[0].name < $1[0].name }
        let known = Set(plans.map { Self.key($0.name) })
        let candidates = local.filter {
            $0.type == .expense && $0.matchedPlan == nil && $0.reportingType == .expense &&
            $0.amount.minorUnits > 0 && $0.accountID != nil && $0.categoryID != nil && !Self.key($0.note).isEmpty
        }
        let groups = Dictionary(grouping: candidates) { Key(name: Self.key($0.note), account: $0.accountID, amount: $0.amount) }
        suggestions = groups.compactMap { key, rows -> Subscription? in
            guard rows.count >= 3, !known.contains(key.name) else { return nil }
            let sample = rows.sorted { $0.occurredAt > $1.occurredAt }.prefix(3)
            let days = sample.map { calendar.startOfDay(for: $0.occurredAt) }
            let gaps = zip(days, days.dropFirst()).compactMap { calendar.dateComponents([.day], from: $1, to: $0).day }
            guard gaps.count == 2, let row = sample.first else { return nil }
            let cycle: SubscriptionCycle
            if gaps.allSatisfy({ (27...32).contains($0) }) { cycle = .monthly }
            else if gaps.allSatisfy({ $0 == 7 }) { cycle = .weekly }
            else if gaps.allSatisfy({ (89...93).contains($0) }) { cycle = .quarterly }
            else if gaps.allSatisfy({ (365...366).contains($0) }) { cycle = .yearly }
            else { return nil }
            var draft = Subscription(id: row.id, ledgerID: ledger.id, name: row.note, amount: row.amount,
                                     cycle: cycle, categoryID: row.categoryID, accountID: row.accountID,
                                     nextBillingDate: row.occurredAt)
            draft.confirmationOverride = true
            guard let next = draft.advanced(calendar: calendar), next.nextBillingDate >= start else { return nil }
            return next
        }.sorted { $0.nextBillingDate < $1.nextBillingDate }
    }

    private struct Key: Hashable { let name: String; let account: UUID?; let amount: Money }
    private static func key(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
