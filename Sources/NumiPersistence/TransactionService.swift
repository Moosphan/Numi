import Foundation
import NumiCore

/// The App Intent runs in the app target. Use its active store and re-read the
/// selection after every suspension, including Siri's confirmation dialog.
@MainActor
public final class TransactionService {
    let store: SwiftDataBookkeepingStore?
    let defaults: UserDefaults
    private let currentLedgerID: () -> UUID?
    public let storageMode: CloudSyncStoreMode

    public init(store: SwiftDataBookkeepingStore?, storageMode: CloudSyncStoreMode, defaults: UserDefaults = .standard,
                currentLedgerID: @escaping () -> UUID?) {
        self.store = store
        self.defaults = defaults
        self.storageMode = storageMode
        self.currentLedgerID = currentLedgerID
    }

    public convenience init(storeURL: URL, currentLedgerID: UUID? = nil) {
        self.init(store: try? SwiftDataBookkeepingStore(storeURL: storeURL), storageMode: .sharedAppGroup) { currentLedgerID }
    }

    public var isAvailable: Bool { store != nil }
    public var categories: [NumiCore.Category] { store?.categories ?? [] }
    public var currentLedger: Ledger? {
        guard !defaults.bool(forKey: "app.sync.icloudMigrationNeedsRelaunch"), let ledgers = store?.ledgers.activeLedgers else { return nil }
        guard let id = currentLedgerID() else { return ledgers.first }
        return ledgers.first { $0.id == id }
    }

    public func availableCategoryNames() -> [String] {
        categories.localizedCategoryNames()
    }

    public func preview(_ parsed: ParsedTransaction) throws -> ShortcutDraft {
        guard let store else { throw TransactionServiceError.initializationFailed }
        guard let ledger = currentLedger else { throw TransactionServiceError.noLedger }
        do {
            return try ShortcutDraft(parsed: parsed, ledger: ledger, categories: categories, accounts: store.accounts)
        } catch ShortcutDraft.ValidationError.account {
            throw TransactionServiceError.noAccount
        }
    }

    @discardableResult
    public func createTransaction(from parsed: ParsedTransaction) throws -> Money {
        try createTransaction(confirming: preview(parsed))
    }

    @discardableResult
    public func createTransaction(confirming draft: ShortcutDraft) throws -> Money {
        guard let store else { throw TransactionServiceError.initializationFailed }
        guard try preview(draft.parsed) == draft else { throw TransactionServiceError.selectionChanged }
        _ = try store.createTransaction(
            type: draft.parsed.type, amount: draft.amount, categoryID: draft.categoryID,
            accountID: draft.accountID, targetAccountID: draft.targetID, ledgerID: draft.ledgerID,
            note: draft.parsed.note, occurredAt: draft.parsed.occurredAt
        )
        return draft.amount
    }
}

// MARK: - Errors

public enum TransactionServiceError: Error, LocalizedError {
    case noAccount
    case selectionChanged
    case noLedger
    case initializationFailed

    public var errorDescription: String? {
        switch self {
        case .noAccount: return NumiLocalized.string("error.transaction.no.account")
        case .selectionChanged: return NumiLocalized.string("shortcut.changed")
        case .noLedger: return NumiLocalized.string("error.transaction.no.ledger")
        case .initializationFailed: return NumiLocalized.string("error.transaction.initialization.failed")
        }
    }
}
