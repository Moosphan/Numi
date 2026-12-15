import Foundation
import NumiCore

/// Rebuild for each list request so edits and language changes take effect immediately.
public struct TransactionListBuilder {
    private let categories: [UUID: (name: String, icon: String)]
    private let accounts: [UUID: String]
    private let transfer = NumiLocalized.string("other.transfer")
    private let fallback = NumiLocalized.string("other.fallback")
    private let noSelection = NumiLocalized.string("empty.no.selection")

    public init(categories: [NumiCore.Category], accounts: [Account]) {
        self.categories = Dictionary(categories.map { ($0.id, ($0.localizedDisplayName, $0.icon)) },
                                     uniquingKeysWith: { first, _ in first })
        self.accounts = Dictionary(accounts.map { ($0.id, $0.localizedDisplayName) },
                                   uniquingKeysWith: { first, _ in first })
    }

    private func labels(for record: NumiCore.Transaction) -> (name: String, icon: String, subtitle: String?) {
        if record.type == .transfer {
            let source = record.accountID.flatMap { accounts[$0] } ?? noSelection
            let target = record.targetAccountID.flatMap { accounts[$0] } ?? noSelection
            return (transfer, "arrow.left.arrow.right.circle", "\(source) -> \(target)")
        }
        let category = record.categoryID.flatMap { categories[$0] }
        return (category?.name ?? fallback, category?.icon ?? "ellipsis.circle", nil)
    }

    public func searchRows(_ transactions: [NumiCore.Transaction], ledgerID: UUID?) -> [TransactionSearchRow] {
        transactions.filter { ledgerID == nil || $0.ledgerID == ledgerID }
            .sorted { $0.occurredAt > $1.occurredAt }
            .map { record in
                let label = labels(for: record)
                return TransactionSearchRow(transaction: record, fallbackCategoryName: label.name,
                                            fallbackIconName: label.icon, fallbackSubtitle: label.subtitle)
            }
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

        let total = currencySummary(for: transactions)
        let grouped = Dictionary(grouping: transactions) { calendar.startOfDay(for: $0.occurredAt) }
        let sections = grouped.sorted { $0.key > $1.key }.map { day, records in
            let daily = currencySummary(for: records)
            let heading = header(for: day)
            let rows = records.sorted { $0.occurredAt > $1.occurredAt }.map { record in
                let label = labels(for: record)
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
