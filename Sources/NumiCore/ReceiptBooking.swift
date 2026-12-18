import Foundation
import CryptoKit

public enum ReceiptSaveMode: String, CaseIterable, Sendable {
    case confirm, draft, smart
    public static func key(_ ledger: UUID) -> String { "receipt.mode." + ledger.uuidString }
}

/// Only the background action can opt into automatic posting. Ordinary scans remain drafts.
public struct ReceiptScan: Sendable {
    public let capture: ReceiptCapture?
    public let refund: Bool
    public let reliable: Bool
    private let fingerprint: Data
    public let source: PaymentSource?
    public let lastFour: String?

    /// A message has no reliable transaction ID. Two equal purchases must remain
    /// distinguishable. The booking service checks similar items against the ledger.
    public init(message: PaymentMessage) {
        source = message.source
        lastFour = message.lastFour
        capture = ReceiptCapture(message: message)
        reliable = !message.merchant.isEmpty && message.canMatchAccount
        refund = false
        fingerprint = Data(UUID().uuidString.utf8)
    }

    public init(lines: [String], confident: Bool, fingerprint: Data) {
        source = nil
        lastFour = nil
        self.fingerprint = fingerprint
        let rows = lines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let content = rows.joined(separator: "\n")
        refund = content.contains(#/退款|退回|退货|冲正|撤销|[Rr]efund/#)
        let capture = refund ? nil : ReceiptCapture(lines: rows)
        self.capture = capture

        // Require positive evidence for every field. Never trust a receipt header, inferred
        // merchant, guessed date, gross total or a wallet logo as a payment method.
        let success = rows.filter { $0.contains(#/^(?:微信|支付宝)?(?:支付成功|付款成功|交易成功)$/#) }
        let amounts = rows.filter { $0.contains(#/^(?:实付|订单实付|实际支付|实际付款)/#) }
        let merchants = rows.filter { $0.contains(#/^(?:商户|收款方|交易对方|商家|店铺名称)/#) }
        let dates = rows.filter { $0.contains(#/20[0-9]{2}[-/年.][0-9]{1,2}[-/月.][0-9]{1,2}/#) }
        let methods = rows.filter { $0.contains(#/^(?:付款方式|支付方式|扣款方式)/#) }
        let supported = content.contains("微信") != content.contains("支付宝")
        reliable = confident && supported && !refund && lines.count <= 300 &&
            !rows.contains(where: { $0.count > 180 }) &&
            success.count == 1 && amounts.count == 1 && merchants.count == 1 &&
            methods.count == 1 && dates.count == 1 &&
            dates[0].contains(#/[0-9]{1,2}:[0-9]{2}/#) &&
            !content.contains(#/[$€]|美元|欧元|日元|港币|外币|花呗|组合支付|转账|收款成功|收入|待支付|失败|取消|还款|预授权/#) &&
            capture?.merchant.isEmpty == false && merchants.first.map { row in
                guard let name = capture?.merchant else { return false }
                return row.hasSuffix(name) || rows.firstIndex(of: row).map {
                    $0 + 1 < rows.count && rows[$0 + 1] == name
                } == true
            } == true
    }

    /// Reprocessing the exact image uses the same primary key, even after a crash or undo.
    /// No image, OCR transcript or payment identifier is stored.
    public func id(in ledger: UUID) -> UUID {
        let bytes = Array(SHA256.hash(data: Data(("numi.receipt." + ledger.uuidString).utf8) + fingerprint))
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5],
                           (bytes[6] & 15) | 80, bytes[7], (bytes[8] & 63) | 128, bytes[9],
                           bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}

public struct ReceiptEntry: Codable, Identifiable, Equatable, Sendable {
    public enum Reason: String, Codable, Sendable { case draft, uncertain, duplicate, refund, unreadable, saved }
    public let id: UUID
    public let ledgerID: UUID
    public let created: Date
    public var capture: ReceiptCapture?
    public var reason: Reason
    public let source: PaymentSource?

    public init(scan: ReceiptScan, ledgerID: UUID, created: Date, reason: Reason) {
        id = scan.id(in: ledgerID)
        self.ledgerID = ledgerID
        self.created = created
        self.reason = reason
        source = scan.source
        capture = scan.capture
    }
}

/// Reuse the wallet importer's matching rules for plan names and merchant aliases. An
/// ambiguous match only requests review. Only identical source identifiers block replays.
public enum PaymentOverlap {
    public static func possible(_ incoming: Transaction, records: [Transaction],
                                subscriptions: [Subscription] = [], merchants: [MerchantRule] = []) -> Bool {
        guard incoming.type == .expense else { return false }
        let same = records.filter {
            $0.type == .expense && $0.ledgerID == incoming.ledgerID && $0.loanID == nil &&
            $0.amount == incoming.amount && abs($0.occurredAt.timeIntervalSince(incoming.occurredAt)) <= 86400
        }
        guard !same.isEmpty else { return false }
        if same.contains(where: { row in
            let delta = abs(row.occurredAt.timeIntervalSince(incoming.occurredAt))
            let name = MerchantRule.key(incoming.note)
            // Near-simultaneous bank and wallet records can disagree on the funding account.
            return row.id == incoming.id || delta <= 300 ||
                (!name.isEmpty && name == MerchantRule.key(row.note)) ||
                (row.accountID == incoming.accountID && (name.isEmpty || row.note.isEmpty || row.matchedPlan != nil))
        }) { return true }
        return !WalletReconciliation(ledgerID: incoming.ledgerID, records: same, subscriptions: subscriptions,
                                     merchants: merchants).matches(incoming, kind: .payment).isEmpty
    }
}

public extension Notification.Name {
    static let receiptActivityChanged = Notification.Name("numi.receiptActivityChanged")
}
