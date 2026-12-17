import Foundation
import NumiCore

enum MerchantStorage {
    static let key = "merchant.profiles.v1"
    static func read(_ data: Data?) throws -> [MerchantRule] {
        guard let data, !data.isEmpty else { return [] }
        return try JSONDecoder().decode([MerchantRule].self, from: data)
    }
    static func rules(_ data: Data, ledger: UUID) -> [MerchantRule] {
        (try? read(data).filter { $0.ledgerID == ledger }) ?? []
    }

    /// A ledger rule explicitly overrides an old, global exact-name mapping.
    static func assignments(_ document: CSVImportDocument, _ rules: [MerchantRule], _ legacy: [String: UUID],
                            ledger: UUID) -> [String: UUID] {
        let index = MerchantIndex(rules, ledger: ledger)
        var result = legacy
        for name in Array(legacy.keys) + document.rows.compactMap({ $0.values.count > 5 ? $0.values[5] : nil }) {
            if let rule = index.rule(name) { result[name] = rule.categoryID }
        }
        return result
    }

    private static let catalog: [String: PlanBrand] = {
        var map: [String: PlanBrand] = [:]
        for brand in PlanLogoCatalog.brands {
            for text in [brand.name, brand.english, brand.traditional, brand.id].compactMap({ $0 }) {
                map[MerchantRule.key(text)] = brand
            }
        }
        return map
    }()
    static func brand(_ value: String) -> PlanBrand? { catalog[MerchantRule.key(value)] }
    static func logo(_ name: String, rule: MerchantRule?) -> PlanLogo? {
        if rule?.categoryIcon == true { return nil }
        return rule?.logo ?? brand(rule?.name ?? name).map { .brand($0.id) }
    }
}

struct MerchantReport {
    struct Summary: Identifiable {
        let id: String
        let name: String
        let rule: MerchantRule?
        let currency: String
        var net: Money?
        var expenses: [NumiCore.Transaction] = []
        var receipts: [NumiCore.Transaction] = []
        var purchases: Int { Set(expenses.map { $0.splitID ?? $0.id }).count }
        var average: Money? {
            guard let net, !expenses.isEmpty else { return nil }
            let n = Int64(purchases)
            return Money(minorUnits: net.minorUnits / n + (net.minorUnits % n >= (n + 1) / 2 ? 1 : 0),
                         currencyCode: currency)
        }
    }
    let rows: [Summary]
    init(ledger: UUID, records: [NumiCore.Transaction], rules: [MerchantRule]) {
        let directory = MerchantIndex(rules, ledger: ledger)
        var groups: [String: Summary] = [:]
        var originals: [UUID: String] = [:]
        let local = records.filter { $0.ledgerID == ledger && $0.reimbursementID == nil }
        for tx in local where tx.type == .expense {
            let rule = directory.rule(tx.note, id: tx.id)
            let brand = MerchantStorage.brand(tx.note)
            let name = rule?.name ?? brand?.displayName ?? tx.note.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            let key = tx.amount.currencyCode + "/" + (rule.map { "user/" + $0.id.uuidString } ??
                brand.map { "brand/" + $0.id } ?? "note/" + MerchantRule.key(name))
            if groups[key] == nil {
                groups[key] = Summary(id: key, name: name, rule: rule, currency: tx.amount.currencyCode,
                                      net: .zero(currencyCode: tx.amount.currencyCode))
            }
            let amount = groups[key]?.net
            groups[key]?.net = try? amount?.adding(tx.amount)
            groups[key]?.expenses.append(tx)
            originals[tx.id] = key
        }
        for row in local where row.type == .income {
            guard let id = row.refundOfTransactionID, let key = originals[id],
                  let total = groups[key]?.net, total.currencyCode == row.amount.currencyCode else { continue }
            groups[key]?.net = try? total.subtracting(row.amount)
            groups[key]?.receipts.append(row)
        }
        rows = groups.values.sorted {
            if $0.currency != $1.currency { return $0.currency < $1.currency }
            if $0.net == $1.net { return $0.name < $1.name }
            return ($0.net?.minorUnits ?? .min) > ($1.net?.minorUnits ?? .min)
        }
    }
}
