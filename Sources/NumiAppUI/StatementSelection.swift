import Foundation
import NumiCore

/// Use the original file line, even if a remapping generated fresh transaction IDs.
struct StatementSelection {
    private var useDefaults = true
    private enum Choice {
        case excluded, included, confirmedSimilar(UUID?)
    }
    private(set) var links: [Int: WalletResolution] = [:]

    mutating func link(_ match: WalletResolution, line: Int) {
        overrides[line] = .excluded
        if links[line] == match {
            links.removeValue(forKey: line)
            return
        }
        if match.kind != .refund {
            links = links.filter { $0.value.kind == .refund || $0.value.credit != match.credit ||
                $0.value.existing.id != match.existing.id }
        }
        links[line] = match
    }

    mutating func clearLinks() { links.removeAll() }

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
        links.removeValue(forKey: row.line)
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
        clearLinks()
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
        var resolutions: [WalletResolution] = []
        var refundTotal: Money?
        var excessiveRefund = false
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
        let resolved = candidates.compactMap { row -> WalletResolution? in
            guard let choice = links[row.line], choice.incoming == row.transaction else { return nil }
            return choice
        }
        var remaining: [UUID: Int64] = [:]
        var total: Money?
        for match in resolved where match.kind == .refund {
            let left = remaining[match.existing.id] ?? match.refundable ?? 0
            let amount = match.incoming.amount
            guard left >= amount.minorUnits else {
                return Summary(transactions: transactions, totals: totals, overflow: false, canImport: false,
                               resolutions: resolved, excessiveRefund: true)
            }
            remaining[match.existing.id] = left - amount.minorUnits
            guard let sum = try? (total ?? Money.zero(currencyCode: amount.currencyCode)).adding(amount) else {
                return Summary(transactions: [], totals: [], overflow: true, canImport: false)
            }
            total = sum
        }
        return Summary(transactions: transactions, totals: totals, overflow: false,
                       canImport: !missingAccount && (!transactions.isEmpty || !resolved.isEmpty),
                       resolutions: resolved, refundTotal: total)
    }
}
