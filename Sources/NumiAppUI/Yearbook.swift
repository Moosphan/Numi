import Foundation
import NumiCore

/// Immutable, ledger-scoped input. No raw rows, notes or private images travel to the poster.
public struct YearbookInput: Sendable {
    private let rows: [NumiCore.Transaction]
    private let categories: [UUID: String]
    private let plans: [UUID: Subscription]
    let ledgerID: UUID
    private let currency: String
    private let history: ExchangeRateHistory
    private var allocations: [Wish.Entry]
    let calendar: Calendar
    let now: Date

    public init(ledger: Ledger, rows: [NumiCore.Transaction], categories: [NumiCore.Category],
                subscriptions: [Subscription], history: ExchangeRateHistory, calendar: Calendar,
                now: Date = Date()) {
        allocations = []
        self.rows = rows.filter { $0.ledgerID == ledger.id && $0.occurredAt <= now }
        self.categories = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0.builtInKey ?? "") })
        plans = Dictionary(uniqueKeysWithValues: subscriptions.filter {
            $0.ledgerID == ledger.id || $0.ledgerID == nil
        }.map { ($0.id, $0) })
        ledgerID = ledger.id
        currency = ledger.currencyCode
        self.history = history
        self.calendar = calendar
        self.now = now
    }

    func including(_ wishes: [Wish]) -> YearbookInput {
        var copy = self
        copy.allocations = wishes.filter { $0.ledgerID == ledgerID && $0.amount.currencyCode == currency && $0.valid }
            .flatMap(\.entries).filter { $0.date <= now }
        return copy
    }

    var years: [Int] {
        var result: Set<Int> = [calendar.component(.year, from: now)]
        for row in rows where row.reportingType == .income || row.reportingType == .expense {
            result.insert(calendar.component(.year, from: row.occurredAt))
        }
        for entry in allocations { result.insert(calendar.component(.year, from: entry.date)) }
        return result.sorted(by: >)
    }

    private static let names: [String: String] = {
        var index = [String: String]()
        for brand in PlanLogoCatalog.brands {
            for key in [brand.name, brand.english, brand.traditional].compactMap({ $0 }) {
                index[key.lowercased()] = brand.id
            }
        }
        for brand in PlanLogoCatalog.brands {
            for alias in brand.aliases.lowercased().split(separator: " ") where alias.count >= 2 {
                if index[String(alias)] == nil { index[String(alias)] = brand.id }
            }
        }
        return index
    }()

    private func brand(for row: NumiCore.Transaction, plan: Subscription?) -> PlanBrand? {
        if case .brand(let id) = plan?.logo, let brand = PlanLogoCatalog.byID[id] { return brand }
        let name = (plan?.name ?? row.note).lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if let id = Self.names[name] { return PlanLogoCatalog.byID[id] }
        let first = name.prefix { !" ·|｜/：:".contains($0) }
        return Self.names[String(first)].flatMap { PlanLogoCatalog.byID[$0] }
    }

    func report(year: Int) throws -> Yearbook? {
        guard let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1)),
              let end = calendar.date(byAdding: .year, value: 1, to: start) else { return nil }
        let current = rows.filter {
            $0.occurredAt >= start && $0.occurredAt < end && ($0.reportingType == .income || $0.reportingType == .expense)
        }
        let deposits = allocations.filter { $0.date >= start && $0.date < end }
        guard !current.isEmpty || !deposits.isEmpty else { return nil }
        let zero = Money.zero(currencyCode: currency)
        let summary = try TransactionSummary.monthly(transactions: current, currencyCode: currency, exchangeRateHistory: history)
        let days = Set(current.map { calendar.startOfDay(for: $0.occurredAt) })
        var run = 0, longest = 0
        var previous: Date?
        for date in days.sorted() {
            run = previous.flatMap { calendar.date(byAdding: .day, value: 1, to: $0) } == date ? run + 1 : 1
            longest = max(longest, run)
            previous = date
        }
        var result = Yearbook(year: year, days: days.count, longest: longest, totals: summary, subscriptions: zero)
        if !deposits.isEmpty {
            result.allocated = try deposits.reduce(zero) { try $0.adding($1.change) }
        }
        let refundedIDs = Set(current.compactMap(\.refundOfTransactionID))
        let originals = Dictionary(uniqueKeysWithValues: rows.filter { refundedIDs.contains($0.id) }.map { ($0.id, $0) })
        var merchants = [String: Money]()
        var months = [Int: Money]()
        var completedMonths = Set<Int>()
        var billed = Set<UUID>()
        for row in current where row.reportingType == .expense {
            try Task.checkCancellation()
            let original = row.refundOfTransactionID.flatMap { originals[$0] } ?? row
            let plan = original.matchedPlan.flatMap { plans[$0] }
            let brand = brand(for: original, plan: plan)
            let raw = try TransactionSummary.normalizedAmount(row, currencyCode: currency, exchangeRateHistory: history)
            let net = row.isRefundReceipt ? try zero.subtracting(raw) : raw
            let month = calendar.component(.month, from: row.occurredAt)
            months[month] = try (months[month] ?? zero).adding(net)
            if !row.isRefundReceipt {
                if let period = calendar.dateInterval(of: .month, for: row.occurredAt), period.end <= now {
                    completedMonths.insert(month)
                }
                if raw.minorUnits > (result.largest?.amount.minorUnits ?? 0) {
                    result.largest = (raw, row.occurredAt, brand)
                }
            }
            if let plan {
                if !row.isRefundReceipt { billed.insert(plan.id) }
                result.subscriptions = try result.subscriptions.adding(net)
            }
            if let brand { merchants[brand.id] = try (merchants[brand.id] ?? zero).adding(net) }
            let category = (row.reportingCategory ?? original.categoryID).flatMap { categories[$0] }
            let topic: Yearbook.Topic?
            switch (brand?.category, category) {
            case ("games", _), (_, "category.default.expense.gaming"): topic = .games
            case ("media", _), ("live", _), ("music", _): topic = .media
            case (_, "category.default.expense.transport"), (_, "category.default.expense.travel"),
                 (_, "category.default.expense.vehicle"): topic = .travel
            default: topic = nil
            }
            if let topic { result.topics[topic] = try (result.topics[topic] ?? zero).adding(net) }
        }
        result.planCount = billed.count
        if let id = merchants.keys.sorted().max(by: {
            merchants[$0, default: zero].minorUnits < merchants[$1, default: zero].minorUnits
        }),
           let amount = merchants[id], amount.minorUnits > 0, let brand = PlanLogoCatalog.byID[id] {
            result.merchant = (brand, amount)
        }
        if completedMonths.count >= 2,
           let month = completedMonths.sorted().min(by: {
               months[$0, default: zero].minorUnits < months[$1, default: zero].minorUnits
           }),
           let amount = months[month] {
            result.lightest = (month, amount)
        }
        return result
    }
}

struct Yearbook: Sendable {
    enum Topic: String, CaseIterable, Sendable {
        case games, media, travel
        var icon: String {
            switch self {
            case .games: "sticker6"
            case .media: "movie"
            case .travel: "bus"
            }
        }
    }

    let year: Int
    let days: Int
    let longest: Int
    let totals: TransactionSummary
    var subscriptions: Money
    var allocated: Money?
    var planCount = 0
    var topics = [Topic: Money]()
    var merchant: (brand: PlanBrand, amount: Money)?
    var largest: (amount: Money, date: Date, brand: PlanBrand?)?
    var lightest: (month: Int, amount: Money)?

    var keyword: String {
        if longest >= 7 { return "year.steady" }
        if totals.balance.minorUnits > 0 { return "year.saver" }
        if let topic = Topic.allCases.max(by: { (topics[$0]?.minorUnits ?? 0) < (topics[$1]?.minorUnits ?? 0) }),
           let net = topics[topic], net.minorUnits > 0 { return "year.key." + topic.rawValue }
        return "year.diary"
    }
}
