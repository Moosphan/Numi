import Foundation
import NumiCore

/// The full backup boundary. Cloud migration and transaction-only exports bypass it.
struct LedgerBackup {
    static let templatesKey = QuickTemplate.storageKey
    static let pinsKey = "record.templatePins"
    static let rulesKey = "wallet.classification"
    static func wishesKey(_ ledger: UUID) -> String { "wishes." + ledger.uuidString }
    static func goalKey(_ ledger: UUID) -> String { "savings." + ledger.uuidString }

    var defaults: UserDefaults = .standard

    func wishes(for ledger: UUID) throws -> [Wish] {
        try Self.decodeWishes(defaults.data(forKey: Self.wishesKey(ledger)), for: ledger)
    }

    static func decodeWishes(_ data: Data?, for ledger: UUID) throws -> [Wish] {
        guard let raw = data, !raw.isEmpty else { return [] }
        let list = try JSONDecoder().decode([Wish].self, from: raw)
        guard list.allSatisfy({ $0.ledgerID == ledger }) else {
            throw SnapshotImportValidationError.invalidBackupPreferences
        }
        return list
    }

    func capture(_ ledger: BookkeepingSnapshot) throws -> BookkeepingSnapshot {
        var snapshot = ledger
        do {
            let decoder = JSONDecoder()
            let ids = Set(ledger.ledgers.map(\.id))
            var preferences = BackupPreferences()
            if let raw = defaults.string(forKey: Self.templatesKey), !raw.isEmpty {
                preferences.templates = try decoder.decode([QuickTemplate].self, from: Data(raw.utf8))
                    .filter { ids.contains($0.record.ledgerID) }
            }
            // Older pins are normally converted when the user first opens the template picker.
            let pins = RecordPins(rawValue: defaults.string(forKey: Self.pinsKey) ?? "")
            if !pins.ids.isEmpty {
                let existing = Set(preferences.templates.map(\.id))
                let byID = Dictionary(ledger.transactions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                let legacy = pins.ids.compactMap { id -> QuickTemplate? in
                    guard !existing.contains(id), let record = byID[id], ids.contains(record.ledgerID) else { return nil }
                    return QuickTemplate(record: record, name: RuntimeLocalizedDisplay.categoryName(for: record, categories: ledger.categories))
                }
                preferences.templates.insert(contentsOf: legacy, at: 0)
            }
            if let raw = defaults.data(forKey: Self.rulesKey), !raw.isEmpty {
                preferences.merchantRules = try decoder.decode([String: UUID].self, from: raw)
            }
            preferences.merchants = try MerchantStorage.read(defaults.data(forKey: MerchantStorage.key))
                .filter { ids.contains($0.ledgerID) }
            preferences.wishes = []
            for book in ledger.ledgers {
                if let diary = try GrowthStorage(defaults: defaults).read(book.id) {
                    preferences.journals?.append(diary)
                }
                preferences.wishes?.append(contentsOf: try wishes(for: book.id))
                guard let raw = defaults.data(forKey: Self.goalKey(book.id)), !raw.isEmpty else { continue }
                preferences.goals.append(.init(ledgerID: book.id, target: try decoder.decode(SavingsTarget.self, from: raw)))
            }
            snapshot.backupPreferences = preferences
        } catch {
            throw SnapshotImportValidationError.invalidBackupPreferences
        }
        try snapshot.validateForRestore()
        return snapshot
    }

    func restore(_ snapshot: BookkeepingSnapshot, writeLedger: (BookkeepingSnapshot) throws -> Void) throws {
        try snapshot.validateForRestore()
        guard let preferences = snapshot.backupPreferences else {
            // A legacy backup has no opinion about settings already stored on this device.
            return try writeLedger(snapshot)
        }
        // Prepare every fallible conversion before the first write.
        let encoder = JSONEncoder()
        let templates = String(decoding: try encoder.encode(preferences.templates), as: UTF8.self)
        let merchants = try preferences.merchants.map { try encoder.encode($0) }
        let rules = try encoder.encode(preferences.merchantRules)
        let goals = try Dictionary(uniqueKeysWithValues: preferences.goals.map { ($0.ledgerID, try encoder.encode($0.target)) })
        let journals = try preferences.journals.map { values in
            try Dictionary(uniqueKeysWithValues: values.map { ($0.id, try encoder.encode($0)) })
        }
        let lists = try preferences.wishes.map { wishes in
            try Dictionary(grouping: wishes, by: \.ledgerID).mapValues { try encoder.encode($0) }
        }
        try writeLedger(snapshot)
        defaults.set(templates, forKey: Self.templatesKey)
        defaults.removeObject(forKey: Self.pinsKey)
        defaults.set(rules, forKey: Self.rulesKey)
        if let merchants { defaults.set(merchants, forKey: MerchantStorage.key) }
        for book in snapshot.ledgers {
            if let journals { defaults.set(journals[book.id], forKey: GrowthStorage.key(book.id)) }
            if let lists { defaults.set(lists[book.id], forKey: Self.wishesKey(book.id)) }
            defaults.set(goals[book.id], forKey: Self.goalKey(book.id))
        }
    }
}
