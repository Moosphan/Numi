import Foundation

/// Walk backwards from the known balance, preserving the UI ordering of equal timestamps.
public struct AccountHistory {
    public let initial: Money
    public let after: [UUID: Money]

    public init(accountID: UUID, current: Money, newestFirst: [Transaction], checks: [BalanceCheck] = []) throws {
        var adjustments = checks.sorted { $0.date > $1.date }[...]
        var running = current
        var results: [UUID: Money] = [:]
        for tx in newestFirst where tx.accountID == accountID || tx.targetAccountID == accountID {
            while let check = adjustments.first, check.date > tx.occurredAt {
                running = try running.subtracting(check.after.subtracting(check.before))
                adjustments.removeFirst()
            }
            results[tx.id] = running
            let incoming = tx.type == .income || (tx.type == .transfer && tx.targetAccountID == accountID)
            running = try incoming ? running.subtracting(tx.amount) : running.adding(tx.amount)
        }
        for check in adjustments {
            running = try running.subtracting(check.after.subtracting(check.before))
        }
        initial = running
        after = results
    }
}
