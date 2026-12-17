import Foundation
import NumiCore

public struct FinancialActions {
    public let rules: [RecurringRule]
    let create: (RecurringRule) throws -> Void
    let settle: (RecurringRule, Money?) throws -> Void
    let stop: (RecurringRule) throws -> Void

    public init(rules: [RecurringRule], create: @escaping (RecurringRule) throws -> Void,
                settle: @escaping (RecurringRule, Money?) throws -> Void,
                stop: @escaping (RecurringRule) throws -> Void) {
        self.rules = rules
        self.create = create
        self.settle = settle
        self.stop = stop
    }
}

struct FinancialCalendar {
    enum Target {
        case record(UUID), subscription(UUID), installment(UUID), recurring(RecurringRule)
    }

    struct Entry: Identifiable {
        let id: String
        let day: Date
        let name: String
        let logo: PlanLogo?
        let amount: Money?
        let account: UUID?
        let type: TransactionType
        let state: String
        let target: Target
    }

    let days: [Date: [Entry]]
    let projections: [UUID: AccountProjection]
    let overdue: [Entry]
    let unassigned: Bool

    init(ledger: Ledger, rules: [RecurringRule], subscriptions: [Subscription], plans: [InstallmentPlan],
         periods: [InstallmentPeriod], records: [NumiCore.Transaction], accounts: [Account],
         month: Date, now: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        let range = calendar.dateInterval(of: .month, for: month) ?? DateInterval(start: today, duration: 86400)
        let horizon = calendar.date(byAdding: .day, value: 30, to: today) ?? today
        let stop = max(range.end, horizon)
        let subs = subscriptions.filter { ($0.ledgerID ?? ledger.id) == ledger.id }
        let installments = plans.filter { ($0.ledgerID ?? ledger.id) == ledger.id }
        let byPlan = Dictionary(uniqueKeysWithValues: installments.map { ($0.id, $0) })
        let bySub = Dictionary(uniqueKeysWithValues: subs.map { ($0.id, $0) })
        let byPeriod = Dictionary(uniqueKeysWithValues: periods.map { ($0.id, $0.planID) })
        var entries: [Entry] = []
        var pending: [Entry] = []
        var events: [UUID: [AccountProjection.Event]] = [:]
        var unknown = false
        let visible = Set(accounts.filter { !$0.isHidden }.map(\.id))
        func add(_ entry: Entry) {
            if entry.day >= range.start && entry.day < range.end { entries.append(entry) }
            if entry.state == "flow.late" { pending.append(entry) }
            guard entry.state != "flow.done", entry.day < horizon else { return }
            guard let id = entry.account, visible.contains(id) else { unknown = true; return }
            events[id, default: []].append(.init(day: max(today, entry.day), amount: entry.amount, income: entry.type == .income))
        }
        func status(_ day: Date, first: Bool) -> String {
            if day < today { return "flow.late" }
            return first && day <= now ? "flow.wait" : "flow.upcoming"
        }
        for row in records where row.ledgerID == ledger.id && row.occurredAt >= range.start && row.occurredAt < range.end {
            let logo = row.matchedPlan.flatMap { bySub[$0]?.logo ?? byPeriod[$0].flatMap { byPlan[$0]?.logo } }
            add(Entry(id: row.id.uuidString, day: row.occurredAt, name: row.note, logo: logo,
                      amount: row.amount, account: row.accountID, type: row.type,
                      state: "flow.done", target: .record(row.id)))
        }
        for sub in subs {
            for day in sub.dueDates(through: stop, calendar: calendar) {
                let first = day == sub.nextBillingDate
                add(Entry(id: "\(sub.id)-\(day.timeIntervalSince1970)", day: day, name: sub.name, logo: sub.logo,
                          amount: first ? sub.nextPrice : sub.amount, account: sub.accountID, type: .expense,
                          state: status(day, first: first), target: .subscription(sub.id)))
            }
        }
        for item in periods where !item.isPaid && !item.isSkipped && item.dueDate < stop {
            guard let plan = byPlan[item.planID] else { continue }
            add(Entry(id: item.id.uuidString, day: item.dueDate, name: plan.name, logo: plan.logo,
                      amount: plan.amount(for: item.periodIndex), account: plan.accountID, type: .expense,
                      state: status(item.dueDate, first: true), target: .installment(plan.id)))
        }
        for rule in rules where rule.ledgerID == ledger.id {
            var cursor = rule
            while let day = cursor.due(calendar: calendar), day < stop {
                add(Entry(id: "\(rule.id)-\(cursor.index)", day: day, name: rule.name, logo: nil,
                          amount: rule.amount, account: rule.accountID, type: rule.income ? .income : .expense,
                          state: status(day, first: cursor.index == rule.index), target: .recurring(rule)))
                cursor = cursor.advanced()
            }
        }
        days = Dictionary(grouping: entries.sorted { $0.day < $1.day }) { calendar.startOfDay(for: $0.day) }
        overdue = pending.sorted { $0.day < $1.day }
        unassigned = unknown
        projections = Dictionary(uniqueKeysWithValues: accounts.filter { visible.contains($0.id) }.map {
            ($0.id, AccountProjection(balance: $0.balance, events: events[$0.id] ?? [], calendar: calendar))
        })
    }
}
