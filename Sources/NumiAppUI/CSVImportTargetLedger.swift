import Foundation
import NumiCore

public enum CSVImportTargetLedger {
    public static func resolve(currentLedgerID: UUID?, from ledgers: [Ledger]) -> Ledger? {
        // A preview for an archived ledger must never redirect a statement into a different one.
        if ledgers.contains(where: { $0.id == currentLedgerID && $0.isArchived }) { return nil }
        return CurrentLedgerSelectionPolicy.resolve(currentLedgerID: currentLedgerID, from: ledgers)
    }
}
