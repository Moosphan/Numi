import Foundation

/// A review is an immutable local snapshot. Period metrics use the Insights filters;
/// the active budget and shared account balances have their own explicitly dated scope.
public struct FinancialReview: Sendable {
    public struct Spending: Sendable {
        public let rows: [Transaction]
        public let net: Money?
        public let average: Money?
        public let purchases: Int
        public let refunds: Money?

        init(_ rows: [Transaction], currency: String, rates: ExchangeRateHistory) {
            self.rows = rows.sorted { $0.occurredAt > $1.occurredAt }
            let charges = rows.filter { !$0.isRefundReceipt }
            purchases = charges.count
            func total(_ subset: [Transaction]) -> Money? {
                try? subset.reduce(Money.zero(currencyCode: currency)) { sum, row in
                    try sum.adding(TransactionSummary.normalizedAmount(row, currencyCode: currency, exchangeRateHistory: rates))
                }
            }
            let gross = total(charges)
            let refunded = total(rows.filter(\.isRefundReceipt))
            refunds = refunded
            if let gross, let refunded { net = try? gross.subtracting(refunded) } else { net = nil }
            // Refund receipts affect net spend, never purchase frequency or ticket size.
            if let gross, !charges.isEmpty {
                let n = Int64(charges.count)
                average = Money(minorUnits: gross.minorUnits / n + (gross.minorUnits % n * 2 >= n ? 1 : 0), currencyCode: currency)
            } else { average = nil }
        }
    }

    public struct Change: Identifiable, Sendable {
        public enum Kind: Hashable, Sendable { case fixed, subscriptions, category(UUID?) }
        public let id: Kind
        public let current: Spending
        public let previous: Spending
        public let difference: Money?

        public enum Driver: String, Sendable {
            case started, stopped, morePurchases, fewerPurchases, higherTicket, lowerTicket, moreRefunds, fewerRefunds
        }

        /// Decompose Δ(count × price) symmetrically so the interaction term isn't
        /// assigned entirely to either factor. Refunds are an independent cash flow.
        public var driver: Driver? {
            guard let difference, difference.minorUnits != 0,
                  let a = current.net, let b = previous.net, let refunds = current.refunds,
                  let priorRefunds = previous.refunds else { return nil }
            let gross = Decimal(a.minorUnits) + Decimal(refunds.minorUnits)
            let prior = Decimal(b.minorUnits) + Decimal(priorRefunds.minorUnits)
            let count = Decimal(current.purchases), before = Decimal(previous.purchases)
            let increase = difference.minorUnits > 0
            let refundEffect = Decimal(priorRefunds.minorUnits) - Decimal(refunds.minorUnits)
            var effects: [(Driver, Decimal)] = [(increase ? .fewerRefunds : .moreRefunds, refundEffect)]
            if count == 0 || before == 0 {
                effects.append((count == 0 ? .stopped : .started, gross - prior))
            } else {
                let frequency = (count - before) * ((gross / count + prior / before) / 2)
                effects.append((increase ? .morePurchases : .fewerPurchases, frequency))
                effects.append((increase ? .higherTicket : .lowerTicket, gross - prior - frequency))
            }
            return effects.max { increase ? $0.1 < $1.1 : $0.1 > $1.1 }?.0
        }
    }

    public let current: DateInterval
    public let previous: DateInterval
    public let comparable: Bool
    public let summary: TransactionSummary?
    public let changes: [Change]
    public let fixed: Change
    public let subscriptions: Change
    public let overlaps: [[Subscription]]
    public let budget: BudgetOutlook?
    public let hasBudget: Bool
    public let assets: NetWorthHistory?
    public let savingsRate: Double?
    public let budgetUsed: Double?
    public let fixedShare: Double?
    public let subscriptionShare: Double?

    public init(ledger: Ledger, accountID: UUID?, accounts: [Account], records: [Transaction],
                plans: [Subscription], installments: [InstallmentPeriod], settings: [BudgetSetting], rates: ExchangeRateHistory,
                current: DateInterval, previous: DateInterval, now: Date, calendar: Calendar) {
        self.current = current
        self.previous = previous
        assets = try? NetWorthHistory(accounts: accounts, records: records, currency: ledger.currencyCode,
                                      rates: rates, now: now, calendar: calendar)
        let code = ledger.currencyCode
        let rows = records.filter { $0.ledgerID == ledger.id && $0.occurredAt <= now }
        let primary = BudgetSetting.primary(in: settings, ledger: ledger)
        hasBudget = primary != nil
        let outlook = primary.flatMap { setting in
            try? BudgetOutlook(period: setting.period, amount: setting.amount, records: rows,
                               setting: setting, rates: rates, today: now, calendar: calendar)
        }
        budget = outlook
        func ratio(_ part: Money?, _ total: Money?) -> Double? {
            guard let part, let total, total.minorUnits > 0 else { return nil }
            return Double(part.minorUnits) / Double(total.minorUnits)
        }
        budgetUsed = ratio(outlook?.spent, outlook.flatMap { try? $0.spent.adding($0.status.remaining) })
        let scoped = rows.filter { (accountID == nil || $0.accountID == accountID) &&
            ($0.reportingType == .expense || $0.reportingType == .income) }
        func within(_ range: DateInterval) -> [Transaction] {
            scoped.filter { $0.occurredAt >= range.start && $0.occurredAt < range.end }
        }
        let recent = within(current)
        let past = within(previous).filter { $0.reportingType == .expense }
        let expenses = recent.filter { $0.reportingType == .expense }
        let compare = !past.isEmpty && !expenses.isEmpty
        comparable = compare
        let totals = try? TransactionSummary.monthly(transactions: recent, currencyCode: code, exchangeRateHistory: rates)
        summary = totals
        savingsRate = ratio(totals?.balance, totals?.income)
        func change(_ key: Change.Kind, _ after: [Transaction], _ before: [Transaction]) -> Change {
            let a = Spending(after, currency: code, rates: rates)
            let b = Spending(before, currency: code, rates: rates)
            let delta = compare ? b.net.flatMap { prior in a.net.flatMap { try? $0.subtracting(prior) } } : nil
            return Change(id: key, current: a, previous: b, difference: delta)
        }
        let originalIDs = Set((expenses + past).compactMap(\.refundOfTransactionID))
        let originals = Dictionary(rows.filter { originalIDs.contains($0.id) }.map { ($0.id, $0) },
                                   uniquingKeysWith: { first, _ in first })
        func category(_ row: Transaction) -> UUID? {
            row.refundOfTransactionID.flatMap { originals[$0]?.categoryID } ?? row.reportingCategory
        }
        let a = Dictionary(grouping: expenses, by: category)
        let b = Dictionary(grouping: past, by: category)
        changes = Set(a.keys).union(b.keys).map { id in
            change(.category(id), a[id] ?? [], b[id] ?? [])
        }.sorted {
            let left = ($0.difference ?? $0.current.net)?.minorUnits.magnitude ?? 0
            let right = ($1.difference ?? $1.current.net)?.minorUnits.magnitude ?? 0
            if left != right { return left > right }
            return ($0.current.rows.first ?? $0.previous.rows.first)?.id.uuidString ?? "" <
                   ($1.current.rows.first ?? $1.previous.rows.first)?.id.uuidString ?? ""
        }

        // Automatically paid installments store the reference on the period. A manually
        // linked expense has both references, and must still contribute only once.
        let payments = Dictionary(installments.compactMap { period -> (UUID, UUID)? in
            guard period.isPaid, !period.isSkipped, let id = period.transactionID else { return nil }
            return (id, period.id)
        }, uniquingKeysWith: { first, _ in first })
        func linked(_ row: Transaction) -> UUID? {
            let payment = row.refundOfTransactionID.flatMap { originals[$0] } ?? row
            return payment.matchedPlan ?? payments[payment.id]
        }
        let localPlans = plans.filter { ($0.ledgerID ?? ledger.id) == ledger.id }
        let ids = Set(localPlans.map(\.id))
        let fixedNow = expenses.filter { linked($0) != nil }
        let fixedPast = past.filter { linked($0) != nil }
        let paid = change(.fixed, fixedNow, fixedPast)
        let recurring = change(.subscriptions, fixedNow.filter { linked($0).map(ids.contains) == true },
                               fixedPast.filter { linked($0).map(ids.contains) == true })
        fixed = paid
        subscriptions = recurring
        fixedShare = ratio(paid.current.net, totals?.expense)
        subscriptionShare = ratio(recurring.current.net, totals?.expense)

        let active = localPlans.filter {
            (accountID == nil || $0.accountID == accountID) &&
            [.active, .trial].contains($0.status(at: now, calendar: calendar)) &&
            $0.scheduled($0.nextBillingDate, calendar: calendar)
        }
        let groups = Dictionary(grouping: active) { plan in
            plan.name.folding(options: [.caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
                .filter { !$0.isWhitespace }
        }
        overlaps = groups.filter { !$0.key.isEmpty && $0.value.count > 1 }.sorted { $0.key < $1.key }
            .map { $0.value.sorted { $0.nextBillingDate < $1.nextBillingDate } }
    }
}
