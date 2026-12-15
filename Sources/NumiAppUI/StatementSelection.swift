import Foundation
import NumiCore

/// Use the original file line, even if a remapping generated fresh transaction IDs.
struct StatementSelection {
    private var useDefaults = true
    private enum Choice {
        case excluded, included, confirmedSimilar(UUID?)
    }
    private var overrides: [Int: Choice] = [:]

    func includes(_ row: CSVImportCandidate) -> Bool {
        switch overrides[row.line] {
        case .excluded: false
        case .included: !row.similar
        case .confirmedSimilar(let account): row.transaction.accountID == account
        case nil: useDefaults && !row.similar
        }
    }

    mutating func toggle(_ row: CSVImportCandidate) {
        if includes(row) {
            overrides[row.line] = .excluded
        } else {
            // A fresh match after changing accounts requires its own confirmation.
            overrides[row.line] = row.similar ? .confirmedSimilar(row.transaction.accountID) : .included
        }
    }

    mutating func clear() {
        useDefaults = false
        overrides.removeAll()
    }

    mutating func reset() { self = Self() }

    struct Total: Equatable {
        let type: TransactionType
        let amount: Money
    }

    struct Summary {
        let transactions: [NumiCore.Transaction]
        let totals: [Total]
        let overflow: Bool
        let canImport: Bool
    }

    func summary(for candidates: [CSVImportCandidate]) -> Summary {
        var transactions: [NumiCore.Transaction] = []
        var amounts: [String: [TransactionType: Money]] = [:]
        var missingAccount = false
        do {
            for row in candidates where includes(row) {
                let tx = row.transaction
                if tx.accountID == nil { missingAccount = true }
                transactions.append(tx)
                let code = tx.amount.currencyCode
                let current = amounts[code]?[tx.type] ?? .zero(currencyCode: code)
                amounts[code, default: [:]][tx.type] = try current.adding(tx.amount)
            }
        } catch {
            // Do not offer a partial batch when the selected sum is not representable.
            return Summary(transactions: [], totals: [], overflow: true, canImport: false)
        }
        let totals = amounts.keys.sorted().flatMap { code in
            [TransactionType.expense, .income, .transfer].compactMap { type in
                amounts[code]?[type].map { Total(type: type, amount: $0) }
            }
        }
        return Summary(transactions: transactions, totals: totals, overflow: false,
                       canImport: !missingAccount && !transactions.isEmpty)
    }
}
