import Foundation
import NumiCore

/// Freeze the scope on entry. Even after clearing the selection, "all" only
/// includes records of the original type in the visible period and ledger.
struct BatchEditDraft: Identifiable {
    struct Day: Identifiable {
        let id: String
        let title: String
        let rows: [TransactionHomeRow]
    }

    let id: UUID
    let ledger: Ledger
    let period: String
    let kind: CategoryKind
    let days: [Day]
    private let records: [UUID: NumiCore.Transaction]
    private let history: ExchangeRateHistory
    private(set) var selected: Set<UUID>

    init?(source: NumiCore.Transaction, ledger: Ledger, period: String,
          sections: [TransactionHomeSection], history: ExchangeRateHistory = .init()) {
        guard source.type != .transfer, source.ledgerID == ledger.id else { return nil }
        let days: [Day] = sections.compactMap { section in
            let rows = section.rows.filter {
                $0.transaction.loanID == nil && $0.transaction.ledgerID == ledger.id && $0.transaction.type == source.type
            }
            return rows.isEmpty ? nil : Day(id: section.id, title: section.title, rows: rows)
        }
        let records = Dictionary(uniqueKeysWithValues: days.flatMap { $0.rows.map { ($0.id, $0.transaction) } })
        guard records[source.id] != nil else { return nil }
        self.id = source.id
        self.ledger = ledger
        self.period = period
        self.kind = source.type == .expense ? .expense : .income
        self.days = days
        self.records = records
        self.history = history
        self.selected = [source.id]
    }

    var count: Int { records.count }
    var allSelected: Bool { selected.count == count }

    func allSelected(in day: Day) -> Bool {
        day.rows.allSatisfy { selected.contains($0.id) }
    }

    mutating func toggle(_ id: UUID) {
        guard records[id] != nil else { return }
        if !selected.insert(id).inserted { selected.remove(id) }
    }

    mutating func toggleDay(_ day: Day) {
        if allSelected(in: day) { selected.subtract(day.rows.lazy.map(\.id)) }
        else { selected.formUnion(day.rows.lazy.map(\.id)) }
    }

    mutating func toggleAll() {
        selected = allSelected ? [] : Set(records.keys)
    }

    /// Sum the actual selected values, including reimbursements. Never display
    /// a partial total or add amounts denominated in different currencies.
    var total: Money? {
        var sum = Money.zero(currencyCode: ledger.currencyCode)
        for id in selected {
            guard let record = records[id],
                  let value = try? TransactionSummary.normalizedAmount(
                    record, currencyCode: ledger.currencyCode, exchangeRateHistory: history
                  ), let next = try? sum.adding(value) else { return nil }
            sum = next
        }
        return sum
    }

    func changes(to category: NumiCore.Category) -> Set<UUID> {
        guard category.kind == kind, !category.isHidden else { return [] }
        return selected.filter { records[$0]?.categoryID != category.id }
    }

    /// Resolve only the changed rows from the original snapshot, even if the
    /// home list has reloaded while the category picker was open.
    func snapshot(for ids: Set<UUID>) -> [UUID: NumiCore.Transaction]? {
        let original = ids.compactMap { records[$0] }
        guard BatchTransactionSelectionPolicy.canApply(ids: ids, visible: original, ledgerID: ledger.id)
        else { return nil }
        return Dictionary(uniqueKeysWithValues: original.map { ($0.id, $0) })
    }
}
