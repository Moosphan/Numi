import Foundation
import NumiCore

public enum RecordShortcut {
    public static func latestExpenseDraft(
        in records: [NumiCore.Transaction],
        ledgerID: UUID,
        categories: [NumiCore.Category],
        accounts: [Account]
    ) -> TransactionDraft? {
        var latest: NumiCore.Transaction?
        for record in records where record.ledgerID == ledgerID && record.type == .expense {
            if let latest, record.occurredAt <= latest.occurredAt { continue }
            if canReuse(record, categories: categories, accounts: accounts) {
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
        func isAvailable(_ id: UUID?) -> Bool {
            accounts.contains {
                $0.id == id && !$0.isHidden &&
                $0.balance.currencyCode.caseInsensitiveCompare(transaction.amount.currencyCode) == .orderedSame
            }
        }

        guard transaction.amount.minorUnits > 0, isAvailable(transaction.accountID) else { return false }
        if transaction.type == .transfer {
            return transaction.categoryID == nil && transaction.accountID != transaction.targetAccountID
                && isAvailable(transaction.targetAccountID)
        }
        return transaction.targetAccountID == nil && categories.contains {
            $0.id == transaction.categoryID && !$0.isHidden &&
            $0.kind == (transaction.type == .expense ? .expense : .income)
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

enum RecordCategoryOrder: String, CaseIterable {
    case standard, frequent, recent

    func categories(
        _ categories: [NumiCore.Category],
        type: TransactionType,
        history: [NumiCore.Transaction],
        pins: RecordPins,
        query: String
    ) -> [NumiCore.Category] {
        guard type != .transfer else { return [] }
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let positions = Dictionary(uniqueKeysWithValues: pins.ids.enumerated().map { ($1, $0) })
        var counts = [UUID: Int]()
        var latest = [UUID: Date]()
        if self != .standard {
            for record in history where record.type == type {
                guard let id = record.categoryID else { continue }
                counts[id, default: 0] += 1
                latest[id] = max(latest[id] ?? .distantPast, record.occurredAt)
            }
        }
        return categories.filter {
            !$0.isHidden && $0.kind == (type == .income ? .income : .expense)
                && (search.isEmpty || $0.localizedDisplayName.localizedStandardContains(search))
        }.sorted { lhs, rhs in
            let a = lhs.id, b = rhs.id
            if positions[a] != positions[b] {
                return (positions[a] ?? .max) < (positions[b] ?? .max)
            }
            if self == .frequent, counts[a] != counts[b] {
                return (counts[a] ?? 0) > (counts[b] ?? 0)
            }
            if self == .recent, latest[a] != latest[b] {
                return (latest[a] ?? .distantPast) > (latest[b] ?? .distantPast)
            }
            return lhs.sortOrder < rhs.sortOrder
        }
    }
}
