import Foundation

/// Walk backwards from the known balance, preserving the UI ordering of equal timestamps.
public struct AccountHistory {
    public let initial: Money
    public let after: [UUID: Money]

    public init(accountID: UUID, current: Money, newestFirst: [Transaction]) throws {
        var running = current
        var results: [UUID: Money] = [:]
        for tx in newestFirst where tx.accountID == accountID || tx.targetAccountID == accountID {
            results[tx.id] = running
            let incoming = tx.type == .income || (tx.type == .transfer && tx.targetAccountID == accountID)
            running = try incoming ? running.subtracting(tx.amount) : running.adding(tx.amount)
        }
        initial = running
        after = results
    }
}
