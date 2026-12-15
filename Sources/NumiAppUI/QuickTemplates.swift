import Foundation
import NumiCore

struct QuickTemplate: Codable, Identifiable, Equatable {
    var id: UUID { record.id }
    let record: NumiCore.Transaction
    var name: String
    var fixed = true

    func draft(categories: [NumiCore.Category], accounts: [Account]) -> TransactionDraft? {
        guard RecordShortcut.Availability(categories: categories, accounts: accounts).canReuse(record) else { return nil }
        return TransactionDraft(type: record.type, categoryID: record.categoryID,
            amount: fixed ? record.amount : .zero(currencyCode: record.amount.currencyCode),
            accountID: record.accountID, targetAccountID: record.targetAccountID, occurredAt: Date(), note: record.note)
    }
}

struct QuickTemplates: RawRepresentable, Equatable {
    var values: [QuickTemplate]
    init(rawValue: String = "") {
        values = (try? JSONDecoder().decode([QuickTemplate].self, from: Data(rawValue.utf8))) ?? []
    }
    var rawValue: String {
        guard let data = try? JSONEncoder().encode(values) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }

    mutating func save(_ tx: NumiCore.Transaction, name: String) {
        guard !values.contains(where: { $0.id == tx.id }) else { return }
        values.insert(QuickTemplate(record: tx, name: name), at: 0)
    }
}
