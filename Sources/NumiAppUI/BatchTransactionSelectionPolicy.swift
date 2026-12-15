import Foundation
import NumiCore

public enum BatchTransactionSelectionPolicy {
    static func canApply(ids: Set<UUID>, visible: [Transaction], ledgerID: UUID?) -> Bool {
        guard let first = visible.first, first.type != .transfer,
              let ledgerID, ids.count == visible.count else { return false }
        return visible.allSatisfy { $0.ledgerID == ledgerID && $0.type == first.type && ids.contains($0.id) }
    }

    public static func canAdd(_ candidate: Transaction, to selection: [Transaction]) -> Bool {
        guard candidate.type != .transfer else { return false }
        return selection.isEmpty || selection.allSatisfy { $0.type == candidate.type }
    }
}
