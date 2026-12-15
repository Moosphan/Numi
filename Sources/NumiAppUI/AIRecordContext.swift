import Foundation
import NumiCore

/// Keep the visible choices stable from disclosure through review. Balance
/// changes are unrelated to the meaning of a selected account.
public struct AIRecordContext: Equatable {
    public let ledger: Ledger
    public let categories: [NumiCore.Category]
    public let accounts: [Account]

    public init(ledger: Ledger, categories: [NumiCore.Category], accounts: [Account]) {
        self.ledger = ledger
        self.categories = categories.filter { !$0.isHidden }
        self.accounts = accounts.filter { !$0.isHidden }.map {
            Account(id: $0.id, name: $0.name, builtInKey: $0.builtInKey, type: $0.type,
                    balance: .zero(currencyCode: $0.balance.currencyCode))
        }
    }

    public enum Failure: Error {
        case account, transfer, category, amount, currency, changed

        public var message: String {
            switch self {
            case .account: NumiLocalized.string("ai.review.account")
            case .transfer: NumiLocalized.string("ai.review.transfer")
            case .category: NumiLocalized.string("ai.review.category")
            case .amount: NumiLocalized.string("ai.review.amount")
            case .currency: NumiLocalized.string("ai.review.currency")
            case .changed: NumiLocalized.string("ai.review.changed")
            }
        }
    }

    public func draft(for parsed: ParsedTransaction) throws -> TransactionDraft {
        func resolve(_ name: String) throws -> Account {
            let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let matches = accounts.filter { $0.runtimeSearchNames.contains { $0.caseInsensitiveCompare(value) == .orderedSame } }
            guard matches.count == 1, let account = matches.first else { throw Failure.account }
            return account
        }

        let source = try parsed.accountName.map(resolve)
        let code = parsed.currencyCode ?? source?.balance.currencyCode ?? ledger.currencyCode
        let compatible = TransactionAccountCurrencyPolicy.compatibleAccounts(accounts, currencyCode: code)
        guard !compatible.isEmpty, source == nil || source?.balance.currencyCode == code else { throw Failure.currency }
        guard let money = try? Money(decimalString: "\(parsed.amount)", currencyCode: code),
              money.minorUnits > 0 else { throw Failure.amount }

        let categoryID: UUID?
        let targetID: UUID?
        if parsed.type == .transfer {
            guard let source, let name = parsed.targetAccountName else { throw Failure.transfer }
            let target = try resolve(name)
            guard target.id != source.id else { throw Failure.transfer }
            guard target.balance.currencyCode == code else { throw Failure.currency }
            categoryID = nil
            targetID = target.id
        } else {
            guard parsed.targetAccountName == nil else { throw Failure.transfer }
            let kind: CategoryKind = parsed.type == .income ? .income : .expense
            let value = parsed.categoryName.trimmingCharacters(in: .whitespacesAndNewlines)
            let matches = categories.filter {
                $0.kind == kind && $0.runtimeSearchNames.contains { $0.caseInsensitiveCompare(value) == .orderedSame }
            }
            guard matches.count == 1 else { throw Failure.category }
            categoryID = matches.first?.id
            targetID = nil
        }
        let account = source ?? (compatible.count == 1 ? compatible.first : nil)
        return TransactionDraft(type: parsed.type, categoryID: categoryID, amount: money, accountID: account?.id,
                                targetAccountID: targetID, occurredAt: parsed.occurredAt, note: parsed.note)
    }
}
