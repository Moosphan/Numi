import Foundation

/// A wallet order hash, never the raw order number. No balance change is needed
/// when an existing entry already represents the payment or transfer.
public struct WalletResolution: Equatable, Sendable {
    public enum Kind: Sendable { case payment, refund, transfer }
    public let kind: Kind
    public let incoming: Transaction
    public let existing: Transaction
    public let refundable: Int64?

    public init(kind: Kind, incoming: Transaction, existing: Transaction, refundable: Int64? = nil) {
        self.kind = kind
        self.incoming = incoming
        self.existing = existing
        self.refundable = refundable
    }

    public var credit: Bool { incoming.type == .income }

    public var valid: Bool {
        guard incoming.ledgerID == existing.ledgerID, incoming.id != existing.id,
              let account = incoming.accountID, incoming.amount.minorUnits > 0,
              incoming.amount.currencyCode == existing.amount.currencyCode else { return false }
        switch kind {
        case .payment:
            return incoming.type == existing.type && incoming.type != .transfer &&
                existing.accountID == account && existing.amount == incoming.amount &&
                (credit ? existing.walletCredit : existing.walletDebit) == nil
        case .transfer:
            return existing.type == .transfer && existing.amount == incoming.amount && incoming.type != .transfer &&
                (credit ? existing.targetAccountID : existing.accountID) == account &&
                (credit ? existing.walletCredit : existing.walletDebit) == nil
        case .refund:
            return credit && existing.type == .expense && existing.accountID == account &&
                existing.reportingType == .expense && incoming.occurredAt >= existing.occurredAt &&
                incoming.amount.minorUnits <= existing.amount.minorUnits
        }
    }

    public var refund: Transaction? {
        guard kind == .refund, valid else { return nil }
        var result = Transaction(id: incoming.id, type: .income, amount: incoming.amount, occurredAt: incoming.occurredAt,
                                 accountID: incoming.accountID, ledgerID: incoming.ledgerID,
                                 note: incoming.note, refundOfTransactionID: existing.id)
        result.refundCategoryID = existing.categoryID
        return result
    }
}

public struct StatementBatch: Sendable {
    public let transactions: [Transaction]
    public let resolutions: [WalletResolution]

    public init(transactions: [Transaction], resolutions: [WalletResolution] = []) {
        self.transactions = transactions
        self.resolutions = resolutions
    }
    public var count: Int { transactions.count + resolutions.count }
}

/// Index explicit wallet payments by account, amount and currency. Use a
/// separate merchant index for partial refunds. Suggestions require consent.
public struct WalletReconciliation {
    private struct Key: Hashable {
        let account: UUID
        let amount: Money
    }
    private struct Merchant: Hashable {
        let account: UUID
        let merchant: String
    }
    private var byAmount: [Key: [Transaction]] = [:]
    private var byMerchant: [Merchant: [Transaction]] = [:]
    private var refunded: [UUID: Int64] = [:]
    private let names: [UUID: String]
    private let reserved: Set<UUID>
    private let directory: MerchantIndex

    public init(ledgerID: UUID, records: [Transaction], subscriptions: [Subscription] = [],
                excluding: Set<UUID> = [], merchants: [MerchantRule] = []) {
        let directory = MerchantIndex(merchants, ledger: ledgerID)
        self.directory = directory
        reserved = Set(records.flatMap { [$0.id, $0.walletDebit, $0.walletCredit].compactMap { $0 } })
        names = Dictionary(subscriptions.filter { $0.ledgerID == ledgerID }.map { ($0.id, Self.normalize(directory.rule($0.name)?.name ?? $0.name)) },
                           uniquingKeysWith: { first, _ in first })
        for tx in records where tx.ledgerID == ledgerID && !excluding.contains(tx.id) {
            if let original = tx.refundOfTransactionID, tx.type == .income, tx.amount.minorUnits > 0 {
                let old = refunded[original, default: 0]
                refunded[original] = old + min(Int64.max - old, tx.amount.minorUnits)
            }
            guard let account = tx.accountID else { continue }
            byAmount[Key(account: account, amount: tx.amount), default: []].append(tx)
            if tx.type == .transfer, let other = tx.targetAccountID, other != account {
                byAmount[Key(account: other, amount: tx.amount), default: []].append(tx)
            }
            if tx.type == .expense {
                let key = Self.normalize(directory.rule(tx.note, id: tx.id)?.name ?? tx.note)
                if !key.isEmpty { byMerchant[Merchant(account: account, merchant: key), default: []].append(tx) }
            }
        }
    }

    private static func normalize(_ name: String) -> String {
        name.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    public func matches(_ tx: Transaction, kind: WalletResolution.Kind) -> [WalletResolution] {
        guard let account = tx.accountID, !reserved.contains(tx.id) else { return [] }
        let merchant = Self.normalize(directory.rule(tx.note, id: tx.id)?.name ?? tx.note)
        let candidates = kind == .refund ? byMerchant[Merchant(account: account, merchant: merchant)]
                                         : byAmount[Key(account: account, amount: tx.amount)]
        guard let candidates else { return [] }
        var result: [WalletResolution] = []
        for record in candidates {
            let available = max(0, record.amount.minorUnits) - refunded[record.id, default: 0]
            let match = WalletResolution(kind: kind, incoming: tx, existing: record,
                                         refundable: kind == .refund ? max(0, available) : nil)
            guard match.valid else { continue }
            let delta = abs(record.occurredAt.timeIntervalSince(tx.occurredAt))
            switch kind {
            case .refund:
                guard delta <= 180 * 86400,
                      record.amount.minorUnits - tx.amount.minorUnits >= refunded[record.id, default: 0] else { continue }
            case .transfer:
                guard delta <= 3600 else { continue }
            case .payment:
                let plan = record.matchedPlan.flatMap { names[$0] }
                let note = Self.normalize(directory.rule(record.note, id: record.id)?.name ?? record.note)
                let exact = !merchant.isEmpty && (merchant == note || merchant == plan)
                let related = [plan, note].compactMap { $0 }.contains { value in
                    min(merchant.count, value.count) >= 3 && (merchant.contains(value) || value.contains(merchant))
                }
                guard (exact && delta <= 86400) || (related && delta <= 3600) ||
                    (delta <= 120 && (merchant.isEmpty || note.isEmpty)) else { continue }
            }
            result.append(match)
        }
        return result.sorted {
            let left = abs($0.existing.occurredAt.timeIntervalSince(tx.occurredAt))
            let right = abs($1.existing.occurredAt.timeIntervalSince(tx.occurredAt))
            return left == right ? $0.existing.id.uuidString < $1.existing.id.uuidString : left < right
        }
    }
}
