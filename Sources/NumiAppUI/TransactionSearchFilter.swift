import Foundation
import NumiCore

public struct TransactionSearchRow: Identifiable, Equatable, Sendable {
    public let transaction: NumiCore.Transaction
    public let fallbackCategoryName: String
    public let fallbackIconName: String
    public let fallbackSubtitle: String?

    public var id: UUID { transaction.id }

    public init(transaction: NumiCore.Transaction, fallbackCategoryName: String, fallbackIconName: String, fallbackSubtitle: String?) {
        self.transaction = transaction
        self.fallbackCategoryName = fallbackCategoryName
        self.fallbackIconName = fallbackIconName
        self.fallbackSubtitle = fallbackSubtitle
    }
}

public struct TransactionSearchFilter: Codable, Equatable, Sendable {
    var tags: [String] = []
    var needsProof = false
    var shortcut: Period?

    public var query: String
    public var type: TransactionType?
    // Widget totals count refund receipts against expenses and exclude future entries.
    var netSpendingThrough: Date?
    public var categoryID: UUID?
    public var accountID: UUID?
    public var dateInterval: DateInterval?
    public var minimumAmount: Money?
    public var maximumAmount: Money?

    public init(
        query: String = "",
        type: TransactionType? = nil,
        categoryID: UUID? = nil,
        accountID: UUID? = nil,
        dateInterval: DateInterval? = nil,
        minimumAmount: Money? = nil,
        maximumAmount: Money? = nil
    ) {
        self.query = query
        self.type = type
        self.categoryID = categoryID
        self.accountID = accountID
        self.dateInterval = dateInterval
        self.minimumAmount = minimumAmount
        self.maximumAmount = maximumAmount
    }

    public var hasActiveCriteria: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !tags.isEmpty || needsProof
            || type != nil
            || categoryID != nil
            || accountID != nil
            || dateInterval != nil
            || minimumAmount != nil
            || maximumAmount != nil
    }

    static func days(from first: Date, through last: Date, calendar: Calendar = .current) -> DateInterval? {
        let start = calendar.startOfDay(for: min(first, last))
        guard let end = calendar.dateInterval(of: .day, for: max(first, last))?.end else { return nil }
        return DateInterval(start: start, end: end)
    }

    func accepts(_ transaction: NumiCore.Transaction, hideAmounts: Bool, inherited: [String] = [], selectedTags: Set<String>? = nil) -> Bool {
        if needsProof && (transaction.proofCount ?? 0) == 0 { return false }
        if !tags.isEmpty {
            let selected = selectedTags ?? Set(tags.map { $0.lowercased() })
            guard ((transaction.tags ?? []) + inherited).contains(where: { selected.contains($0.lowercased()) })
            else { return false }
        }
        if let cutoff = netSpendingThrough {
            guard transaction.reportingType == .expense, transaction.occurredAt <= cutoff else { return false }
            if let categoryID, transaction.reportingCategory != categoryID { return false }
        } else {
            if let type, transaction.type != type { return false }
            if let categoryID, transaction.categoryID != categoryID { return false }
        }
        if let accountID, transaction.accountID != accountID,
           !(transaction.type == .transfer && transaction.targetAccountID == accountID) { return false }
        if let dateInterval, transaction.occurredAt < dateInterval.start || transaction.occurredAt >= dateInterval.end { return false }
        if hideAmounts { return true }
        if let minimumAmount {
            guard transaction.amount.currencyCode == minimumAmount.currencyCode,
                  transaction.amount.minorUnits >= minimumAmount.minorUnits else { return false }
        }
        if let maximumAmount {
            guard transaction.amount.currencyCode == maximumAmount.currencyCode,
                  transaction.amount.minorUnits <= maximumAmount.minorUnits else { return false }
        }
        return true
    }

    public func matches(row: TransactionSearchRow, categoryName: String, subtitle: String?, hideAmounts: Bool = false) -> Bool {
        guard accepts(row.transaction, hideAmounts: hideAmounts) else { return false }
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return true }
        return SearchKeyword(keyword, hideAmounts: hideAmounts).matches(row, category: categoryName, subtitle: subtitle)
    }

    enum AmountError: Error, Equatable { case invalid, reversed }

    static func bounds(minimum: String, maximum: String, currency: String) throws -> (min: Money?, max: Money?) {
        func parse(_ raw: String) throws -> Money? {
            let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { return nil }
            guard text.contains(where: { $0.isNumber }), text.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
                  let money = try? Money(decimalString: text, currencyCode: currency) else { throw AmountError.invalid }
            return money
        }
        let lower = try parse(minimum)
        let upper = try parse(maximum)
        if let lower, let upper, lower.minorUnits > upper.minorUnits { throw AmountError.reversed }
        return (lower, upper)
    }

    enum Period: String, Codable, Sendable, CaseIterable {
        case today, week, month

        func interval(now: Date, calendar: Calendar = .current) -> DateInterval? {
            let today = calendar.startOfDay(for: now)
            let start: Date?
            switch self {
            case .today: start = today
            case .week: start = calendar.date(byAdding: .day, value: -6, to: today)
            case .month: start = calendar.dateInterval(of: .month, for: today)?.start
            }
            return start.flatMap { TransactionSearchFilter.days(from: $0, through: today, calendar: calendar) }
        }
    }
}

public extension WidgetDestination {
    func spendingFilter(now: Date = Date(), calendar: Calendar = .current) -> TransactionSearchFilter? {
        let period: TransactionSearchFilter.Period
        let reference: Date
        switch self {
        case .yesterday, .throughYesterday:
            guard let previous = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now)) else { return nil }
            reference = previous
            period = self == .yesterday ? .today : .week
        case .today: period = .today; reference = now
        case .week, .category: period = .week; reference = now
        case .month: period = .month; reference = now
        default: return nil
        }
        guard let interval = period.interval(now: reference, calendar: calendar) else { return nil }
        var filter = TransactionSearchFilter(type: .expense, dateInterval: interval)
        filter.netSpendingThrough = now
        return filter
    }
}

/// A pass owns its formatters and dictionaries. SwiftUI cancels the pass as soon as a newer request arrives.
struct TransactionSearchRequest: Equatable, Sendable {
    let rows: [TransactionSearchRow]
    var filter: TransactionSearchFilter
    let accounts: [Account]
    let categories: [NumiCore.Category]
    var hideAmounts: Bool
    let locale: Locale
    var currency: String? = nil
    var history: ExchangeRateHistory = .init()

    enum Summary: Equatable, Sendable {
        case hidden, excluded, unavailable
        case totals(TransactionSummary)
        case spending(net: Money, highest: Money?, refunded: Money?)
    }

    /// Aggregate all matches off the main actor, before the list is paginated.
    func resultsWithSummary() async throws -> (matches: [TransactionSearchRow], summary: Summary) {
        let matches = try await results()
        guard !hideAmounts, filter.hasActiveCriteria, let currency, !matches.isEmpty else { return (matches, .hidden) }
        guard matches.contains(where: { [.expense, .income].contains($0.transaction.reportingType) }) else {
            return (matches, .excluded)
        }
        try Task.checkCancellation()
        if filter.netSpendingThrough != nil {
            do {
                var highest: Money?
                var purchases = 0
                var refunded = Money.zero(currencyCode: currency)
                var net = Money.zero(currencyCode: currency)
                for (index, row) in matches.enumerated() {
                    if index.isMultiple(of: 64) { try Task.checkCancellation() }
                    let amount = try TransactionSummary.normalizedAmount(row.transaction, currencyCode: currency,
                                                                        exchangeRateHistory: history)
                    if row.transaction.isRefundReceipt {
                        refunded = try refunded.adding(amount)
                        net = try net.subtracting(amount)
                    } else {
                        purchases += 1
                        if amount.minorUnits > (highest?.minorUnits ?? 0) { highest = amount }
                        net = try net.adding(amount)
                    }
                }
                return (matches, .spending(net: net, highest: purchases > 1 ? highest : nil,
                                           refunded: refunded.minorUnits > 0 ? refunded : nil))
            } catch {
                try Task.checkCancellation()
                return (matches, .unavailable)
            }
        }
        let total = try? TransactionSummary.monthly(transactions: matches.map(\.transaction),
                                                   currencyCode: currency, exchangeRateHistory: history)
        return (matches, total.map(Summary.totals) ?? .unavailable)
    }

    func results() async throws -> [TransactionSearchRow] {
        try Task.checkCancellation()
        guard filter.hasActiveCriteria else { return rows }
        let text = filter.query.trimmingCharacters(in: .whitespacesAndNewlines)
        let keyword = text.isEmpty ? nil : SearchKeyword(text, hideAmounts: hideAmounts, locale: locale)
        let names = Dictionary(categories.map { ($0.id, $0.localizedDisplayName) }, uniquingKeysWith: { first, _ in first })
        let matchingAccounts = Set(accounts.filter { !text.isEmpty && $0.localizedDisplayName.localizedCaseInsensitiveContains(text) }.map(\.id))
        // A refund follows its original's tags, including after a later edit. A row is counted once.
        var byID: [UUID: [String]] = [:]
        let selectedTags = Set(filter.tags.map { $0.lowercased() })
        if !selectedTags.isEmpty || keyword != nil {
            for (index, row) in rows.enumerated() {
                if index.isMultiple(of: 512) { try Task.checkCancellation() }
                if let tags = row.transaction.tags, row.transaction.type == .expense { byID[row.id] = tags }
            }
        }
        var result = [TransactionSearchRow]()
        for (index, row) in rows.enumerated() {
            if index.isMultiple(of: 64) { try Task.checkCancellation() }
            let tx = row.transaction
            let inherited = tx.refundOfTransactionID.flatMap { byID[$0] } ?? []
            guard filter.accepts(tx, hideAmounts: hideAmounts, inherited: inherited, selectedTags: selectedTags) else { continue }
            if let keyword, tx.accountID.map(matchingAccounts.contains) != true,
               tx.targetAccountID.map(matchingAccounts.contains) != true,
               !keyword.matches(row, category: tx.categoryID.flatMap { names[$0] }, subtitle: row.fallbackSubtitle, inherited: inherited) { continue }
            result.append(row)
        }
        return result
    }
}

private final class SearchKeyword {
    private var amountMatches: [Money: Bool] = [:]
    let text: String
    let money: Money.DisplayFormatter?
    let groupingSeparator: String?
    let date: DateFormatter
    let today: Date
    let yesterday: Date
    let earlier: Date
    let tomorrow: Date
    let relative: [String]

    init(_ text: String, hideAmounts: Bool, locale: Locale = NumiLocalized.currentLocale) {
        self.text = text
        money = hideAmounts ? nil : Money.DisplayFormatter(locale: locale)
        groupingSeparator = text.first?.isNumber == true ? locale.groupingSeparator : nil
        date = DateFormatter()
        date.locale = locale
        date.setLocalizedDateFormatFromTemplate("yMMMdjm")
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        today = start
        yesterday = cal.date(byAdding: .day, value: -1, to: start) ?? start
        earlier = cal.date(byAdding: .day, value: -2, to: start) ?? start
        tomorrow = cal.date(byAdding: .day, value: 1, to: start) ?? start
        relative = ["date.today", "date.yesterday", "date.dayBeforeYesterday"].map { NumiLocalized.string($0) }
    }

    func matches(_ row: TransactionSearchRow, category: String?, subtitle: String?, inherited: [String] = []) -> Bool {
        let tx = row.transaction
        if ((tx.tags ?? []) + inherited).contains(where: { ("#" + $0).localizedCaseInsensitiveContains(text) }) { return true }
        if row.fallbackCategoryName.localizedCaseInsensitiveContains(text)
            || tx.note.localizedCaseInsensitiveContains(text)
            || (category != row.fallbackCategoryName && category?.localizedCaseInsensitiveContains(text) == true)
            || subtitle?.localizedCaseInsensitiveContains(text) == true
            || (subtitle != row.fallbackSubtitle && row.fallbackSubtitle?.localizedCaseInsensitiveContains(text) == true) { return true }
        let time = tx.occurredAt
        if time >= earlier && time < tomorrow,
           relative[time >= today ? 0 : time >= yesterday ? 1 : 2].localizedCaseInsensitiveContains(text) { return true }
        if date.string(from: time).localizedCaseInsensitiveContains(text) { return true }
        guard let money else { return false }
        if let matched = amountMatches[tx.amount] { return matched }
        let display = money.string(for: tx.amount)
        let matched = display.localizedCaseInsensitiveContains(text) || groupingSeparator.map {
            display.replacingOccurrences(of: $0, with: "").localizedCaseInsensitiveContains(text)
        } == true
        if amountMatches.count < 512 { amountMatches[tx.amount] = matched }
        return matched
    }
}
