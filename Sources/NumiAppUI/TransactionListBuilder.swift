import Foundation
import NumiCore

public struct TransactionListBuilder: Sendable {
    private let categories: [NumiCore.Category]
    private let accounts: [Account]

    public init(categories: [NumiCore.Category], accounts: [Account]) {
        self.categories = categories
        self.accounts = accounts
    }

    private typealias RowLabel = (name: String, icon: String, subtitle: String?)

    // Localize once per list, so a reused builder follows language changes without doing lookups per row.
    private func makeLabels() -> (NumiCore.Transaction) -> RowLabel {
        let categoryLabels = Dictionary(categories.map { ($0.id, ($0.localizedDisplayName, $0.icon)) },
                                        uniquingKeysWith: { first, _ in first })
        let accountNames = Dictionary(accounts.map { ($0.id, $0.localizedDisplayName) },
                                      uniquingKeysWith: { first, _ in first })
        let transfer = NumiLocalized.string("other.transfer")
        let fallback = NumiLocalized.string("other.fallback")
        let noSelection = NumiLocalized.string("empty.no.selection")
        return { record in
            if record.loanID != nil {
                return (RuntimeLocalizedDisplay.categoryName(for: record, categories: []), "arrow.left.arrow.right.circle", nil)
            }
            if record.type == .transfer {
                let source = record.accountID.flatMap { accountNames[$0] } ?? noSelection
                let target = record.targetAccountID.flatMap { accountNames[$0] } ?? noSelection
                return (transfer, "arrow.left.arrow.right.circle", "\(source) -> \(target)")
            }
            let category = record.categoryID.flatMap { categoryLabels[$0] }
            return (category?.0 ?? fallback, category?.1 ?? "ellipsis.circle", nil)
        }
    }

    private func makeSearchRow() -> (NumiCore.Transaction) -> TransactionSearchRow {
        let labels = makeLabels()
        return { record in
            let label = labels(record)
            return TransactionSearchRow(transaction: record, fallbackCategoryName: label.name,
                                        fallbackIconName: label.icon, fallbackSubtitle: label.subtitle)
        }
    }

    /// SwiftData provides a single ledger, newest first. Skip sorting and stop promptly on dismissal.
    public func prepareSearchRows(_ records: [NumiCore.Transaction]) async throws -> [TransactionSearchRow] {
        let makeRow = makeSearchRow()
        var rows = [TransactionSearchRow]()
        rows.reserveCapacity(records.count)
        for record in records {
            if rows.count.isMultiple(of: 128) { try Task.checkCancellation() }
            rows.append(makeRow(record))
        }
        return rows
    }

    /// Replace a committed edit without fetching or rebuilding the rest of the ledger.
    /// A missing row or a different ledger requires a fresh snapshot.
    public func applyingEdit(
        _ record: NumiCore.Transaction, to rows: [TransactionSearchRow]
    ) async throws -> [TransactionSearchRow]? {
        try Task.checkCancellation()
        guard let index = rows.firstIndex(where: { $0.id == record.id }),
              rows[index].transaction.ledgerID == record.ledgerID else { return nil }
        let row = makeSearchRow()(record)
        var result = rows
        try Task.checkCancellation()
        if rows[index].transaction.occurredAt == record.occurredAt {
            result[index] = row
        } else {
            result.remove(at: index)
            let position = result.firstIndex { $0.transaction.occurredAt < record.occurredAt } ?? result.endIndex
            result.insert(row, at: position)
        }
        return result
    }

    public func searchRows(_ transactions: [NumiCore.Transaction], ledgerID: UUID?) -> [TransactionSearchRow] {
        // Stable sort lightweight offsets for imports and other unordered collections.
        var indices = transactions.indices.filter { ledgerID == nil || transactions[$0].ledgerID == ledgerID }
        indices.sort { transactions[$0].occurredAt > transactions[$1].occurredAt }
        let makeRow = makeSearchRow()
        return indices.map { makeRow(transactions[$0]) }
    }

    public func summaryAndSections(
        _ transactions: [NumiCore.Transaction], currencyCode: String, history: ExchangeRateHistory,
        calendar: Calendar
    ) -> (summary: TransactionSummary, hasUnavailableHistoricalRate: Bool, sections: [TransactionHomeSection]) {
        func currencySummary(for records: [NumiCore.Transaction]) -> (summary: TransactionSummary, missing: Bool) {
            do {
                return (try TransactionSummary.monthly(transactions: records, currencyCode: currencyCode,
                                                       exchangeRateHistory: history), false)
            } catch {
                let zero = Money.zero(currencyCode: currencyCode)
                return (TransactionSummary(expense: zero, income: zero, balance: zero, recordCount: records.count), true)
            }
        }

        func formatter(_ template: String) -> DateFormatter {
            let formatter = DateFormatter()
            formatter.locale = calendar.locale ?? NumiLocalized.currentLocale
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.setLocalizedDateFormatFromTemplate(template)
            return formatter
        }
        let dayKey = DateFormatter()
        dayKey.locale = Locale(identifier: "en_US_POSIX")
        dayKey.calendar = calendar
        dayKey.timeZone = calendar.timeZone
        dayKey.dateFormat = "yyyy-MM-dd"
        let weekday = formatter("MMMMdEEEE")
        let fullDate = formatter("yyyyMMdd")
        let today = calendar.startOfDay(for: Date())
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)

        func header(for day: Date) -> (id: String, title: String) {
            if day == today { return ("today", NumiLocalized.string("date.today")) }
            if day == yesterday { return ("yesterday", NumiLocalized.string("date.yesterday")) }
            let title = calendar.isDate(day, equalTo: today, toGranularity: .year) ? weekday : fullDate
            return (dayKey.string(from: day), title.string(from: day))
        }

        let labels = makeLabels()
        let total = currencySummary(for: transactions)
        let grouped = Dictionary(grouping: transactions) { calendar.startOfDay(for: $0.occurredAt) }
        let sections = grouped.sorted { $0.key > $1.key }.map { day, records in
            let daily = currencySummary(for: records)
            let heading = header(for: day)
            let rows = records.sorted { $0.occurredAt > $1.occurredAt }.map { record in
                let label = labels(record)
                return TransactionHomeRow(transaction: record, fallbackCategoryName: label.name,
                                          fallbackIconName: label.icon, fallbackSubtitle: label.subtitle)
            }
            return TransactionHomeSection(
                id: heading.id, title: heading.title, rows: rows,
                dailyExpense: daily.summary.expense.minorUnits > 0 ? daily.summary.expense : nil,
                dailyIncome: daily.summary.income.minorUnits > 0 ? daily.summary.income : nil,
                hasUnavailableHistoricalRate: daily.missing
            )
        }
        return (total.summary, total.missing, sections)
    }
}
