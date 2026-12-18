import Foundation

/// Only stable identifiers and the fields shown at confirmation participate in equality.
public struct ShortcutDraft: Equatable, Sendable {
    public let parsed: ParsedTransaction
    public let amount: Money
    public let ledgerID: UUID
    public let ledgerName: String
    public let accountID: UUID
    public let accountName: String
    public let targetID: UUID?
    public let targetName: String?
    public let categoryID: UUID?
    public let categoryName: String?

    public enum ValidationError: Error {
        case account, category, amount
    }

    public init(parsed: ParsedTransaction, ledger: Ledger, categories: [Category], accounts: [Account]) throws {
        guard parsed.currencyCode == nil || parsed.currencyCode == ledger.currencyCode,
              let amount = try? Money(decimalString: "\(parsed.amount)", currencyCode: ledger.currencyCode),
              amount.minorUnits > 0 else { throw ValidationError.amount }
        self.parsed = parsed
        self.amount = amount
        ledgerID = ledger.id
        ledgerName = ledger.localizedDisplayName

        func resolve(_ name: String?) throws -> Account {
            let matches: [Account]
            if let name {
                let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                let exact = accounts.filter { $0.runtimeSearchNames.contains { $0.caseInsensitiveCompare(trimmed) == .orderedSame } }
                if exact.isEmpty, let type = ShortcutPhrase.accountType(trimmed) {
                    matches = accounts.filter { $0.type == type }
                } else {
                    matches = exact
                }
            } else if parsed.type != .transfer {
                let eligible = accounts.filter { !$0.isHidden && $0.balance.currencyCode == amount.currencyCode }
                matches = eligible.count == 1 ? eligible : eligible.filter { $0.builtInKey == "account.default.cash" }
            } else {
                throw ValidationError.account
            }
            guard matches.count == 1, let match = matches.first, !match.isHidden,
                  match.balance.currencyCode == amount.currencyCode else { throw ValidationError.account }
            return match
        }

        let source = try resolve(parsed.accountName)
        accountID = source.id
        accountName = source.localizedDisplayName
        if parsed.type == .transfer {
            let target = try resolve(parsed.targetAccountName)
            guard target.id != source.id else { throw ValidationError.account }
            targetID = target.id
            targetName = target.localizedDisplayName
            categoryID = nil
            categoryName = nil
        } else {
            guard parsed.targetAccountName == nil else { throw ValidationError.account }
            targetID = nil
            targetName = nil
            let kind: CategoryKind = parsed.type == .income ? .income : .expense
            let name = parsed.categoryName.trimmingCharacters(in: .whitespacesAndNewlines)
            let matches = categories.filter {
                $0.kind == kind && !$0.isHidden && $0.runtimeSearchNames.contains { $0.caseInsensitiveCompare(name) == .orderedSame }
            }
            guard matches.count == 1, let category = matches.first else { throw ValidationError.category }
            categoryID = category.id
            categoryName = category.localizedDisplayName
        }
    }
}
