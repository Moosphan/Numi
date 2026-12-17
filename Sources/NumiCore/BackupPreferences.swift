import Foundation

/// Kept independent of the source transaction, which may have been deleted.
public struct QuickTemplate: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID { record.id }
    public let record: Transaction
    public var name: String
    public var fixed: Bool

    public init(record: Transaction, name: String, fixed: Bool = true) {
        var template = record
        template.proofCount = nil
        self.record = template
        self.name = name
        self.fixed = fixed
    }
}

/// Only user-managed ledger data travels in a manual backup. Device privacy settings never do.
public struct BackupPreferences: Codable, Equatable, Sendable {
    public struct Goal: Codable, Equatable, Identifiable, Sendable {
        public var id: UUID { ledgerID }
        public let ledgerID: UUID
        public let target: SavingsTarget

        public init(ledgerID: UUID, target: SavingsTarget) {
            self.ledgerID = ledgerID
            self.target = target
        }
    }

    public var templates: [QuickTemplate]
    public var merchants: [MerchantRule]? = []
    public var merchantRules: [String: UUID]
    public var goals: [Goal]
    /// Absent in older backups, which leave local wishes untouched.
    public var wishes: [Wish]? = []
    public var journals: [GrowthJournal]? = []

    public init(templates: [QuickTemplate] = [], merchantRules: [String: UUID] = [:], goals: [Goal] = []) {
        self.templates = templates
        self.merchantRules = merchantRules
        self.goals = goals
    }
}
