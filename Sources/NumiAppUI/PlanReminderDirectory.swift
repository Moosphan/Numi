import Foundation
import NumiCore

/// Resolve against the current ledger data. The notification contains only a typed plan ID.
public struct PlanReminderDirectory: Equatable {
    public enum Destination: Equatable {
        case unavailable
        case archived
        case confirm(Ledger)
        case open(UUID)
    }

    struct Entry: Identifiable, Equatable {
        let id: PlanReminderID
        let name: String
        let logo: PlanLogo?
        let ledger: Ledger?
        let active: Bool
    }

    private(set) var entries: [PlanReminderID: Entry] = [:]

    public init(ledgers: [Ledger], subscriptions: [Subscription], plans: [InstallmentPlan], periods: [InstallmentPeriod]) {
        let byID = Dictionary(grouping: ledgers, by: \.id)
        var seen = Set<PlanReminderID>()
        func insert(_ id: PlanReminderID, name: String, logo: PlanLogo?, owner: UUID?, active: Bool) {
            guard seen.insert(id).inserted else {
                entries.removeValue(forKey: id)
                return
            }
            let matches = owner.map { byID[$0] ?? [] } ?? ledgers
            entries[id] = Entry(id: id, name: name, logo: logo, ledger: matches.count == 1 ? matches.first : nil, active: active)
        }
        for sub in subscriptions {
            insert(.subscription(sub.id), name: sub.name, logo: sub.logo, owner: sub.ledgerID, active: sub.scheduled(sub.nextBillingDate))
        }
        let pending = Set(periods.lazy.filter { !$0.isPaid && !$0.isSkipped }.map(\.planID))
        for plan in plans {
            insert(.installment(plan.id), name: plan.name, logo: plan.logo, owner: plan.ledgerID, active: pending.contains(plan.id))
        }
    }

    /// Only show times confirmed by the notification queue, with unscheduled choices last.
    func sortedEntries(enabled: Set<PlanReminderID>, scheduled: [PlanReminderID: Date], now: Date) -> [Entry] {
        func next(_ id: PlanReminderID) -> Date {
            guard let date = scheduled[id], date > now else { return .distantFuture }
            return date
        }
        return enabled.compactMap { entries[$0] }.sorted { a, b in
            let left = next(a.id), right = next(b.id)
            if left != right { return left < right }
            let order = a.name.localizedStandardCompare(b.name)
            if order != .orderedSame { return order == .orderedAscending }
            return a.id.identifier < b.id.identifier
        }
    }

    /// A confirmed destination must still belong to the same ledger when the prompt closes.
    public func destination(for id: PlanReminderID, currentLedgerID: UUID?, confirmedLedgerID: UUID? = nil) -> Destination {
        guard let entry = entries[id], entry.active, let ledger = entry.ledger else { return .unavailable }
        if ledger.isArchived { return .archived }
        if let confirmedLedgerID, confirmedLedgerID != ledger.id { return .unavailable }
        if ledger.id != currentLedgerID && confirmedLedgerID == nil { return .confirm(ledger) }
        return .open(ledger.id)
    }
}
