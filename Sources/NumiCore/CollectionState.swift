import Foundation

public enum CollectionKind: Sendable { case reimbursement, refund }
public enum CollectionAction: Sendable {
    case start(CollectionKind)
    case clear
    case receive(account: UUID, amount: Money)
    case link(UUID)
    case unlink(UUID)
}

public struct CollectionState {
    public let kind: CollectionKind?
    public let linked: [Transaction]
    public let candidates: [Transaction]
    public let remaining: Money

    public init(expense: Transaction, records: [Transaction]) {
        let incoming = records.filter {
            $0.loanID == nil && $0.type == .income && $0.ledgerID == expense.ledgerID && $0.amount.currencyCode == expense.amount.currencyCode
        }
        let payments = incoming.filter {
            $0.refundOfTransactionID == expense.id ||
            (expense.reimbursementID != nil && $0.reimbursementID == expense.reimbursementID)
        }
        kind = expense.reimbursementID != nil ? .reimbursement :
            (expense.pendingRefund == true || !payments.isEmpty ? .refund : nil)
        linked = payments
        let left = payments.reduce(expense.amount.minorUnits) { max(0, $0 - max(0, $1.amount.minorUnits)) }
        remaining = Money(minorUnits: left, currencyCode: expense.amount.currencyCode)
        candidates = incoming.filter {
            $0.reimbursementID == nil && $0.refundOfTransactionID == nil && $0.amount.minorUnits > 0 &&
            $0.amount.minorUnits <= left && $0.occurredAt >= expense.occurredAt
        }
    }
}

public extension Transaction {
    /// Account balances still follow the actual cash flow. Spending reports net refunds on receipt.
    var reportingType: TransactionType? {
        if loanID != nil || reimbursementID != nil { return nil }
        return isRefundReceipt ? .expense : type
    }
    var isRefundReceipt: Bool { type == .income && refundOfTransactionID != nil }
    var reportingCategory: UUID? { isRefundReceipt ? refundCategoryID : categoryID }
}
