import Foundation

/// The settings UI, backups and App Intents use the same local records.
public extension MerchantRule {
    static let storageKey = "merchant.profiles.v1"
    static func learningKey(_ ledger: UUID) -> String { "shortcut.learn." + ledger.uuidString }

    static func decode(_ data: Data?) throws -> [MerchantRule] {
        guard let data, !data.isEmpty else { return [] }
        return try JSONDecoder().decode([MerchantRule].self, from: data)
    }
}

public extension QuickTemplate {
    static let storageKey = "record.templates.v2"

    static func decode(_ raw: String) -> [QuickTemplate] {
        (try? JSONDecoder().decode([QuickTemplate].self, from: Data(raw.utf8))) ?? []
    }

    struct Availability: Sendable {
        private let kinds: [UUID: CategoryKind]
        private let currencies: [UUID: String]

        public init(categories: [Category], accounts: [Account]) {
            kinds = Dictionary(categories.filter { !$0.isHidden }.map { ($0.id, $0.kind) },
                               uniquingKeysWith: { first, _ in first })
            currencies = Dictionary(accounts.filter { !$0.isHidden }.map { ($0.id, $0.balance.currencyCode) },
                                    uniquingKeysWith: { first, _ in first })
        }

        public func canUse(_ template: QuickTemplate, in ledger: Ledger) -> Bool {
            !ledger.isArchived && template.record.ledgerID == ledger.id && template.record.amount.currencyCode == ledger.currencyCode &&
                !template.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && canReuse(template.record)
        }

        public func canReuse(_ record: Transaction) -> Bool {
            guard record.amount.minorUnits > 0, let source = record.accountID,
                  currencies[source] == record.amount.currencyCode else { return false }
            if record.type == .transfer {
                guard let target = record.targetAccountID, target != source else { return false }
                return record.categoryID == nil && currencies[target] == record.amount.currencyCode
            }
            guard record.targetAccountID == nil, let id = record.categoryID else { return false }
            return kinds[id] == (record.type == .expense ? .expense : .income)
        }
    }
}
