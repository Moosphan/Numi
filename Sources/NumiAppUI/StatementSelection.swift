import Foundation
import NumiCore

/// Use the original file line, even if a remapping generated fresh transaction IDs.
struct StatementSelection {
    private var useDefaults = true
    private var overrides: [Int: Bool] = [:]

    func includes(_ row: CSVImportCandidate) -> Bool {
        overrides[row.line] ?? (useDefaults && !row.similar)
    }

    mutating func toggle(_ row: CSVImportCandidate) {
        overrides[row.line] = !includes(row)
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
    }

    func summary(for candidates: [CSVImportCandidate]) -> Summary {
        var transactions: [NumiCore.Transaction] = []
        var amounts: [String: [TransactionType: Money]] = [:]
        do {
            for row in candidates where includes(row) {
                let tx = row.transaction
                transactions.append(tx)
                let code = tx.amount.currencyCode
                let current = amounts[code]?[tx.type] ?? .zero(currencyCode: code)
                amounts[code, default: [:]][tx.type] = try current.adding(tx.amount)
            }
        } catch {
            // Do not offer a partial batch when the selected sum is not representable.
            return Summary(transactions: [], totals: [], overflow: true)
        }
        let totals = amounts.keys.sorted().flatMap { code in
            [TransactionType.expense, .income, .transfer].compactMap { type in
                amounts[code]?[type].map { Total(type: type, amount: $0) }
            }
        }
        return Summary(transactions: transactions, totals: totals, overflow: false)
    }
}
