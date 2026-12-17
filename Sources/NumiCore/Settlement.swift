import Foundation

/// Loan principal and repayments are cash movements, linked independently of refunds and reimbursements.
public enum LoanAction {
    case start(borrowed: Bool, name: String, due: Date?, remind: Bool)
    case repay(UUID)
}

public struct Settlement: Identifiable, Sendable {
    public enum Kind: String, Sendable { case refund, reimbursement, advance, borrowed, lent }
    public enum Status: String, CaseIterable, Sendable { case pending, partial, settled }
    public let original: Transaction
    public let kind: Kind
    public let payments: [Transaction]
    public let remaining: Money
    public var id: UUID { original.id }
    public var status: Status {
        if remaining.minorUnits == 0 { return .settled }
        return payments.isEmpty ? .pending : .partial
    }

    private init(original: Transaction, kind: Kind, payments: [Transaction]) {
        self.original = original
        self.kind = kind
        self.payments = payments.sorted { $0.occurredAt > $1.occurredAt }
        remaining = Money(minorUnits: payments.reduce(original.amount.minorUnits) {
            max(0, $0 - max(0, $1.amount.minorUnits))
        }, currencyCode: original.amount.currencyCode)
    }

    /// Index receipts once, without scanning the entire ledger per expense.
    public static func entries(_ records: [Transaction], ledger: UUID) -> [Settlement] {
        let rows = records.filter { $0.ledgerID == ledger }
        var receipts = [UUID: [Transaction]]()
        var loans = [UUID: [Transaction]]()
        for row in rows {
            if let id = row.loanID {
                loans[id, default: []].append(row)
            } else if row.type == .income, let id = row.refundOfTransactionID ?? row.reimbursementID {
                receipts[id, default: []].append(row)
            }
        }
        var result = loans.values.compactMap { loan($0) }
        for row in rows where row.type == .expense && row.loanID == nil {
            let linked = (receipts[row.reimbursementID ?? row.id] ?? []).filter {
                $0.amount.currencyCode == row.amount.currencyCode &&
                ($0.refundOfTransactionID == row.id || (row.reimbursementID != nil && $0.reimbursementID == row.reimbursementID))
            }
            guard row.reimbursementID != nil || row.pendingRefund == true || !linked.isEmpty else { continue }
            let kind: Kind = row.reimbursementID == nil ? .refund : (row.splitID == nil ? .reimbursement : .advance)
            result.append(Settlement(original: row, kind: kind, payments: linked))
        }
        return result.sorted { a, b in
            if (a.status == .settled) != (b.status == .settled) { return b.status == .settled }
            let left = a.original.loanDue ?? .distantFuture, right = b.original.loanDue ?? .distantFuture
            return left == right ? a.original.occurredAt > b.original.occurredAt : left < right
        }
    }

    /// A group must be complete. Reject orphan, duplicate, wrong-direction and excessive repayments.
    public static func loan(_ rows: [Transaction]) -> Settlement? {
        guard let head = rows.first(where: { $0.id == $0.loanID }), head.type != .transfer,
              !head.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              head.loanReminder != true || head.loanDue != nil,
              head.loanDue.map({ $0 >= head.occurredAt }) ?? true else { return nil }
        var left = head.amount.minorUnits
        var ids = Set<UUID>()
        for row in rows {
            guard ids.insert(row.id).inserted, row.loanID == head.id, row.ledgerID == head.ledgerID,
                  row.amount.currencyCode == head.amount.currencyCode, row.amount.minorUnits > 0,
                  row.accountID != nil, row.targetAccountID == nil, row.categoryID == nil,
                  row.splitID == nil, row.reimbursementID == nil, row.refundOfTransactionID == nil,
                  row.pendingRefund != true, row.matchedPlan == nil else { return nil }
            if row.id == head.id { continue }
            guard row.type == (head.type == .income ? .expense : .income), row.occurredAt >= head.occurredAt,
                  row.loanDue == nil, row.loanReminder != true, row.amount.minorUnits <= left else { return nil }
            left -= row.amount.minorUnits
        }
        return Settlement(original: head, kind: head.type == .income ? .borrowed : .lent,
                          payments: rows.filter { $0.id != head.id })
    }

    public func reminder(after now: Date, calendar: Calendar = .current) -> Date? {
        guard status != .settled, original.loanReminder == true, let due = original.loanDue,
              let fire = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: due), fire > now else { return nil }
        return fire
    }
}
