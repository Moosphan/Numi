import Foundation
import NumiCore

public enum RecordShortcut {
    public static func latestExpenseDraft(
        in records: [NumiCore.Transaction],
        ledgerID: UUID,
        categories: [NumiCore.Category],
        accounts: [Account]
    ) -> TransactionDraft? {
        let available = Availability(categories: categories, accounts: accounts)
        var latest: NumiCore.Transaction?
        for record in records where record.ledgerID == ledgerID && record.type == .expense {
            if let latest, record.occurredAt <= latest.occurredAt { continue }
            if available.canReuse(record) {
                latest = record
            }
        }
        return latest.map { makeDraft(from: $0, copyAmount: false) }
    }

    public static func draft(
        from transaction: NumiCore.Transaction,
        copyAmount: Bool,
        categories: [NumiCore.Category],
        accounts: [Account]
    ) -> TransactionDraft? {
        guard canReuse(transaction, categories: categories, accounts: accounts) else { return nil }
        return makeDraft(from: transaction, copyAmount: copyAmount)
    }

    private static func makeDraft(from transaction: NumiCore.Transaction, copyAmount: Bool) -> TransactionDraft {
        TransactionDraft(
            type: transaction.type,
            categoryID: transaction.categoryID,
            amount: copyAmount ? transaction.amount : .zero(currencyCode: transaction.amount.currencyCode),
            accountID: transaction.accountID,
            targetAccountID: transaction.targetAccountID,
            occurredAt: Date(),
            note: copyAmount ? transaction.note : nil
        )
    }

    static func canReuse(
        _ transaction: NumiCore.Transaction,
        categories: [NumiCore.Category],
        accounts: [Account]
    ) -> Bool {
        Availability(categories: categories, accounts: accounts).canReuse(transaction)
    }

    public struct Availability {
        private let kinds: [UUID: CategoryKind]
        private let currencies: [UUID: String]

        public init(categories: [NumiCore.Category], accounts: [Account]) {
            kinds = Dictionary(categories.filter { !$0.isHidden }.map { ($0.id, $0.kind) },
                               uniquingKeysWith: { first, _ in first })
            currencies = Dictionary(accounts.filter { !$0.isHidden }.map { ($0.id, $0.balance.currencyCode) },
                                    uniquingKeysWith: { first, _ in first })
        }

        func templates(
            in history: [NumiCore.Transaction], type: TransactionType, pins: RecordPins
        ) -> (pinned: [NumiCore.Transaction], recent: [NumiCore.Transaction]) {
            let pinnedIDs = Set(pins.ids)
            var byID: [UUID: NumiCore.Transaction] = [:]
            var recent: [NumiCore.Transaction] = []
            for record in history where record.type == type {
                let pinned = pinnedIDs.contains(record.id)
                if !pinned, recent.count == 20, let oldest = recent.last, record.occurredAt <= oldest.occurredAt { continue }
                guard canReuse(record) else { continue }
                if pinned {
                    byID[record.id] = record
                } else {
                    let position = recent.firstIndex { $0.occurredAt < record.occurredAt } ?? recent.endIndex
                    recent.insert(record, at: position)
                    if recent.count > 20 { recent.removeLast() }
                }
            }
            let pinned = pins.ids.compactMap { byID[$0] }
            return (pinned, recent)
        }

        public func canReuse(_ record: NumiCore.Transaction) -> Bool {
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

struct RecordPins: RawRepresentable {
    private(set) var ids: [UUID] = []

    init(rawValue: String = "") {
        var seen = Set<UUID>()
        ids = rawValue.split(separator: ",").compactMap { UUID(uuidString: String($0)) }
            .filter { seen.insert($0).inserted }
    }

    var rawValue: String { ids.map(\.uuidString).joined(separator: ",") }

    mutating func toggle(_ id: UUID) {
        if let index = ids.firstIndex(of: id) {
            ids.remove(at: index)
        } else {
            ids.insert(id, at: 0)
        }
    }
}

/// Build once per loaded revision. Filtering category names should only visit the categories.
struct RecordCategoryUsage: Sendable {
    struct Summary: Sendable {
        var count = 0
        var latest = Date.distantPast
    }

    private(set) var byType: [TransactionType: [UUID: Summary]] = [:]

    static func build(_ history: [NumiCore.Transaction]) async throws -> Self {
        var usage = Self()
        for (index, record) in history.enumerated() {
            if index.isMultiple(of: 256) { try Task.checkCancellation() }
            guard record.type != .transfer, let id = record.categoryID else { continue }
            var item = usage.byType[record.type]?[id] ?? Summary()
            item.count += 1
            item.latest = max(item.latest, record.occurredAt)
            usage.byType[record.type, default: [:]][id] = item
        }
        return usage
    }
}

enum RecordCategoryOrder: String, CaseIterable {
    case standard, frequent, recent

    func categories(
        _ categories: [NumiCore.Category],
        type: TransactionType,
        usage: RecordCategoryUsage,
        pins: RecordPins,
        query: String
    ) -> [NumiCore.Category] {
        guard type != .transfer else { return [] }
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let positions = Dictionary(uniqueKeysWithValues: pins.ids.enumerated().map { ($1, $0) })
        let summary = usage.byType[type] ?? [:]
        return categories.filter {
            !$0.isHidden && $0.kind == (type == .income ? .income : .expense)
                && (search.isEmpty || $0.localizedDisplayName.localizedStandardContains(search))
        }.sorted { lhs, rhs in
            let a = lhs.id, b = rhs.id
            if positions[a] != positions[b] {
                return (positions[a] ?? .max) < (positions[b] ?? .max)
            }
            if self == .frequent {
                let left = summary[a]?.count ?? 0, right = summary[b]?.count ?? 0
                if left != right { return left > right }
            } else if self == .recent {
                let left = summary[a]?.latest ?? .distantPast, right = summary[b]?.latest ?? .distantPast
                if left != right { return left > right }
            }
            return lhs.sortOrder < rhs.sortOrder
        }
    }
}
