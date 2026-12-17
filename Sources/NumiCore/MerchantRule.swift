import Foundation

/// Rules are metadata. Editing a name never rewrites an imported order or its fingerprint.
public struct MerchantRule: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let ledgerID: UUID
    public var name: String
    public var aliases: [String]
    public var logo: PlanLogo?
    public var categoryID: UUID?
    public var categoryIcon: Bool
    public var recordIDs: Set<UUID>

    public init(id: UUID = UUID(), ledgerID: UUID, name: String, aliases: [String] = [],
                logo: PlanLogo? = nil, categoryID: UUID? = nil, categoryIcon: Bool = false, recordIDs: Set<UUID> = []) {
        self.id = id
        self.ledgerID = ledgerID
        self.name = name
        self.aliases = aliases
        self.logo = logo
        self.categoryID = categoryID
        self.categoryIcon = categoryIcon
        self.recordIDs = recordIDs
    }

    public static func key(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    public var keys: Set<String> { Set(([name] + aliases).map(Self.key)).subtracting([""]) }
    public var valid: Bool {
        guard !Self.key(name).isEmpty else { return false }
        if case .image(let data) = logo { return !data.isEmpty && data.count <= 192 * 1024 }
        return true
    }
}

public struct MerchantIndex: Sendable {
    public private(set) var byName: [String: MerchantRule] = [:]
    private var byRecord: [UUID: MerchantRule] = [:]
    public private(set) var conflict: String?
    public init(_ rules: [MerchantRule], ledger: UUID) {
        for rule in rules where rule.ledgerID == ledger {
            for key in rule.keys {
                if let old = byName[key] { conflict = old.name; return }
                byName[key] = rule
            }
            for id in rule.recordIDs {
                if let old = byRecord[id] { conflict = old.name; return }
                byRecord[id] = rule
            }
        }
    }
    public func rule(_ name: String, id: UUID? = nil) -> MerchantRule? {
        guard conflict == nil else { return nil }
        return id.flatMap { byRecord[$0] } ?? byName[MerchantRule.key(name)]
    }
}
