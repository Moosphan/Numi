import Foundation

/// A read-only report. Build the groups once per reporting currency, then combine
/// their checked totals as the user selects books. No account belongs to a book.
public struct LedgerOverview: Sendable {
    public struct Input: Sendable {
        public let ledgers: [Ledger]
        public let records: [Transaction]
        public let accounts: [Account]
        public let rates: ExchangeRateHistory
        public let interval: DateInterval
        public let accountID: UUID?
        public let currency: String
        public let asOf: Date
        public let revision: Int

        public init(ledgers: [Ledger], records: [Transaction], accounts: [Account],
                    rates: ExchangeRateHistory, interval: DateInterval, accountID: UUID?,
                    currency: String, asOf: Date, revision: Int) {
            self.ledgers = ledgers
            self.records = records
            self.accounts = accounts
            self.rates = rates
            self.interval = interval
            self.accountID = accountID
            self.currency = currency.uppercased()
            self.asOf = asOf
            self.revision = revision
        }
    }

    public struct Book: Identifiable, Sendable {
        public var id: UUID { ledger.id }
        public let ledger: Ledger
        public let records: [Transaction]
        public let summary: TransactionSummary?
    }

    public let books: [Book]
    public let currency: String
    public let availableCurrencies: [String]
    public let assets: AccountAssetSummary
    public let defaultSelection: Set<UUID>

    public init(_ input: Input, currency: String? = nil) {
        let code = currency?.uppercased() ?? input.currency
        self.currency = code
        var ids = Set<UUID>()
        let ordered = input.ledgers.filter { ids.insert($0.id).inserted }.sortedForLocalizedDisplay()
        defaultSelection = Set(ordered.lazy.filter { !$0.isArchived }.map(\.id))

        // Resolve explicit links before filtering dates or books. A wallet leg can
        // arrive later than its transfer. Equal prices or timestamps aren't links.
        var legs = Set<TransferLeg>()
        for row in input.records where row.type == .transfer {
            if let id = row.walletDebit, let account = row.accountID {
                legs.insert(TransferLeg(id: id, credit: false, account: account, amount: row.amount))
            }
            if let id = row.walletCredit, let account = row.targetAccountID {
                legs.insert(TransferLeg(id: id, credit: true, account: account, amount: row.amount))
            }
        }

        var seen = Set<UUID>()
        var groups = [UUID: [Transaction]]()
        var currencies = Set(ordered.map(\.currencyCode))
        for row in input.records {
            guard ids.contains(row.ledgerID), row.occurredAt >= input.interval.start, row.occurredAt < input.interval.end,
                  input.accountID == nil || row.accountID == input.accountID,
                  let type = row.reportingType, type != .transfer, seen.insert(row.id).inserted else { continue }
            if !legs.isEmpty, let account = row.accountID {
                let credit = row.type == .income
                let reference = credit ? row.walletCredit : row.walletDebit
                func linked(_ id: UUID) -> Bool {
                    legs.contains(TransferLeg(id: id, credit: credit, account: account, amount: row.amount))
                }
                if linked(row.id) || reference.map(linked) == true { continue }
            }
            currencies.insert(row.amount.currencyCode)
            groups[row.ledgerID, default: []].append(row)
        }
        availableCurrencies = currencies.sorted()
        books = ordered.map { ledger in
            let rows = (groups[ledger.id] ?? []).sorted { $0.occurredAt > $1.occurredAt }
            let summary = try? TransactionSummary.monthly(transactions: rows, currencyCode: code, exchangeRateHistory: input.rates)
            return Book(ledger: ledger, records: rows, summary: summary)
        }
        var accounts = Set<UUID>()
        assets = AccountAssetSummary.calculate(accounts: input.accounts.filter { accounts.insert($0.id).inserted },
            targetCurrencyCode: code, exchangeRateHistory: input.rates, at: input.asOf)
    }

    /// Never display a partial total as the full result when any selected book
    /// lacks a historical quote, or when a checked Money operation overflows.
    public func combined(_ selection: Set<UUID>) -> TransactionSummary? {
        var expense = Money.zero(currencyCode: currency)
        var income = expense
        var count = 0
        guard !selection.isEmpty else { return nil }
        var matched = 0
        for book in books where selection.contains(book.id) {
            matched += 1
            guard let summary = book.summary,
                  let nextExpense = try? expense.adding(summary.expense),
                  let nextIncome = try? income.adding(summary.income) else { return nil }
            expense = nextExpense
            income = nextIncome
            count += summary.recordCount
        }
        guard matched == selection.count, let balance = try? income.subtracting(expense) else { return nil }
        return TransactionSummary(expense: expense, income: income, balance: balance, recordCount: count)
    }

    private struct TransferLeg: Hashable {
        let id: UUID
        let credit: Bool
        let account: UUID
        let amount: Money
    }
}
