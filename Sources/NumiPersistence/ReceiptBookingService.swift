import Foundation
import NumiCore

/// The intent is hosted by the app. One main-actor critical section covers the final read,
/// duplicate check and balance update. No database model escapes across Siri's await.
@MainActor
public final class ReceiptBookingService {
    public enum Failure: Error { case locked, changed, invalid }
    public enum Outcome: Equatable { case saved, pending, replay }
    public struct Session: Equatable {
        public let ledger: Ledger
        public let mode: ReceiptSaveMode
    }

    private let store: SwiftDataBookkeepingStore
    private let journal: ReceiptJournal
    private let selection: () -> UUID?
    private let locked: () -> Bool
    private let defaults: UserDefaults

    public init(store: SwiftDataBookkeepingStore, folder: URL? = nil, defaults: UserDefaults = .standard,
                selection: @escaping () -> UUID?, locked: @escaping () -> Bool) {
        self.store = store
        self.defaults = defaults
        self.selection = selection
        self.locked = locked
        journal = ReceiptJournal(folder: folder ?? URL.applicationSupportDirectory.appending(path: "ReceiptActivity"))
    }

    public func session() throws -> Session {
        guard !locked() else { throw Failure.locked }
        guard let id = selection(), let ledger = store.ledgers.first(where: { $0.id == id }) else { throw Failure.changed }
        let mode = defaults.string(forKey: ReceiptSaveMode.key(id)).flatMap(ReceiptSaveMode.init) ?? .confirm
        return Session(ledger: ledger, mode: mode)
    }

    public func process(_ scan: ReceiptScan, session expected: Session, now: Date = Date(),
                        confirm: (Transaction, Account, NumiCore.Category) async throws -> Void) async throws -> Outcome {
        try Task.checkCancellation()
        guard try session() == expected else { throw Failure.changed }
        let ledger = expected.ledger
        let id = scan.id(in: ledger.id)
        if try store.receiptRecord(id) != nil || journal.contains(id) { return .replay }

        func stage(_ reason: ReceiptEntry.Reason) throws -> Outcome {
            try journal.write(ReceiptEntry(scan: scan, ledgerID: ledger.id, created: now, reason: reason))
            return .pending
        }
        guard let capture = scan.capture else { return try stage(scan.refund ? .refund : .unreadable) }
        guard expected.mode != .draft else { return try stage(.draft) }
        guard scan.reliable, capture.currency == ledger.currencyCode, ledger.currencyCode == "CNY",
              let date = capture.date, (-300...86400).contains(now.timeIntervalSince(date)),
              let amount = try? Money(decimalString: capture.price, currencyCode: ledger.currencyCode),
              capture.category != "other", let payment = capture.payment else { return try stage(.uncertain) }

        func resolve() -> (Account, NumiCore.Category)? {
            let accounts = store.accounts.filter { !$0.isHidden && $0.type == payment && $0.balance.currencyCode == ledger.currencyCode }
            let categories = store.categories.filter {
                !$0.isHidden && $0.kind == .expense && $0.builtInKey == "category.default.expense." + capture.category
            }
            guard accounts.count == 1, categories.count == 1 else { return nil }
            return (accounts[0], categories[0])
        }
        guard let (account, category) = resolve() else { return try stage(.uncertain) }
        let tx = Transaction(id: id, type: .expense, amount: amount, occurredAt: date, categoryID: category.id,
                             accountID: account.id, ledgerID: ledger.id, note: capture.merchant)
        if try duplicate(tx) { return try stage(.duplicate) }
        if expected.mode == .confirm {
            try await confirm(tx, account, category)
            try Task.checkCancellation()
            guard try session() == expected else { throw Failure.changed }
            if try store.receiptRecord(id) != nil || journal.contains(id) { return .replay }
            guard let latest = resolve(), latest.0.id == account.id, latest.0.name == account.name,
                  latest.1 == category else { throw Failure.changed }
            if try duplicate(tx) { return try stage(.duplicate) }
        }
        // Stage first. An interrupted write stays reviewable. The transaction ID is
        // authoritative even when a crash prevents cleanup of the staged fields.
        _ = try stage(.draft)
        try post(tx)
        return .saved
    }

    private func duplicate(_ tx: Transaction) throws -> Bool {
        let rows = try store.paymentCandidates(for: tx)
        guard !rows.isEmpty else { return false }
        return PaymentOverlap.possible(tx, records: rows, subscriptions: store.subscriptions)
    }

    private func post(_ tx: Transaction) throws {
        guard let account = tx.accountID else { throw Failure.invalid }
        try store.createTransaction(type: .expense, amount: tx.amount, categoryID: tx.categoryID, accountID: account,
                                    ledgerID: tx.ledgerID, note: tx.note, occurredAt: tx.occurredAt, purchaseID: tx.id)
        try? journal.markSaved(tx.id)
    }

    public func entries(now: Date = Date()) throws -> [ReceiptEntry] {
        let ledger = try session().ledger
        var result: [ReceiptEntry] = []
        for var entry in try journal.read(now: now) where entry.ledgerID == ledger.id {
            if let found = try store.receiptRecord(entry.id) {
                guard !found.deleted, found.row.ledgerID == ledger.id else { continue }
                if entry.reason != .saved { try? journal.markSaved(entry.id) }
                entry.reason = .saved
                entry.capture = nil
            } else if entry.reason == .saved { continue }
            result.append(entry)
        }
        return result.sorted { $0.created > $1.created }
    }

    /// A reviewed expense uses the same protected primary key as automatic posting.
    public func accept(_ entry: ReceiptEntry, transaction tx: Transaction, revision: Int) throws {
        let ledger = try session().ledger
        guard revision == store.changeRevision, entry.ledgerID == ledger.id, entry.capture != nil,
              entry == (try journal.load(entry.id)), tx.id == entry.id, tx.ledgerID == ledger.id,
              tx.amount.minorUnits > 0, tx.amount.currencyCode == ledger.currencyCode, tx.type == .expense,
              store.accounts.contains(where: { !$0.isHidden && $0.id == tx.accountID && $0.balance.currencyCode == ledger.currencyCode }),
              store.categories.contains(where: { !$0.isHidden && $0.id == tx.categoryID && $0.kind == .expense })
        else { throw Failure.changed }
        try post(tx)
    }

    public func remove(_ entry: ReceiptEntry, expected: Transaction?) throws {
        guard try session().ledger.id == entry.ledgerID, journal.contains(entry.id) else { throw Failure.changed }
        if let found = try store.receiptRecord(entry.id) {
            guard !found.deleted, found.row == expected, found.row.ledgerID == entry.ledgerID,
                  entry.reason == .saved, found.row.splitID == nil else { throw Failure.changed }
            try store.softDeleteTransaction(id: entry.id)
            try? journal.remove(entry.id)
        } else {
            guard expected == nil, entry.reason != .saved, entry == (try journal.load(entry.id)) else { throw Failure.changed }
            try journal.remove(entry.id)
        }
    }
}

/// Local, protected sidecar. Never include these drafts in backups or CloudKit.
private struct ReceiptJournal {
    let folder: URL
    func file(_ id: UUID) -> URL { folder.appending(path: id.uuidString) }
    func contains(_ id: UUID) -> Bool { FileManager.default.fileExists(atPath: file(id).path) }
    func remove(_ id: UUID) throws { try FileManager.default.removeItem(at: file(id)) }

    func write(_ item: ReceiptEntry) throws {
        var directory = folder
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        try JSONEncoder().encode(item).write(to: file(item.id), options: [.atomic, .completeFileProtection])
    }

    func load(_ id: UUID) throws -> ReceiptEntry {
        let entry = try JSONDecoder().decode(ReceiptEntry.self, from: Data(contentsOf: file(id)))
        guard entry.id == id else { throw ReceiptBookingService.Failure.invalid }
        return entry
    }

    func markSaved(_ id: UUID) throws {
        var entry = try load(id)
        entry.reason = .saved
        entry.capture = nil
        try write(entry)
    }

    func read(now: Date) throws -> [ReceiptEntry] {
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        var result: [ReceiptEntry] = []
        for file in files {
            guard let id = UUID(uuidString: file.lastPathComponent) else { continue }
            let entry = try load(id)
            if now.timeIntervalSince(entry.created) > 30 * 86400 { try remove(id) }
            else { result.append(entry) }
        }
        return result
    }
}
