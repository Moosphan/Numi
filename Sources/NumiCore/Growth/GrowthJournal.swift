import Foundation

/// Persist facts that transactions alone cannot reconstruct. Stable string IDs keep
/// older archives readable when new collectible types are added.
public struct GrowthJournal: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public internal(set) var weeklyGoal = 7
    public internal(set) var quietDays: Set<Int> = []
    public internal(set) var awards: [String: Date] = [:]
    public static let pinLimit = 3
    public internal(set) var pins: [String] = []
    public internal(set) var letters: [GrowthLetter] = []
    public internal(set) var events: [String: Date] = [:]
    public internal(set) var keepsakes: [UUID: Int] = [:]
    public internal(set) var outfit = 0
    public internal(set) var stamp = 0
    public internal(set) var highWater = 0

    // Nil means automatic furnishing, including journals from earlier versions.
    public internal(set) var decorations: Set<String>?
    public internal(set) var lastReview: Date?

    public init(ledgerID: UUID) { id = ledgerID }

    public var valid: Bool {
        [3, 5, 7].contains(weeklyGoal) && pins.count <= Self.pinLimit && Set(pins).count == pins.count
            && pins.allSatisfy { awards[$0] != nil } && Set(letters.map(\.id)).count == letters.count
            && letters.allSatisfy { $0.days >= 0 } && highWater >= 0
            && quietDays.allSatisfy { GrowthDay.date($0, calendar: Calendar(identifier: .gregorian)) != nil }
            && keepsakes.values.allSatisfy { (0...4).contains($0) }
            && (decorations?.allSatisfy { id in
                guard let item = RoomDecoration(rawValue: id) else { return false }
                return item.days <= highWater
            } ?? true)
            && (0...5).contains(outfit) && (0...5).contains(stamp)
    }
}

public struct GrowthLetter: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let kind: String
    public let date: Date
    public let days: Int
    public internal(set) var read = false
}

public enum GrowthDay {
    public static func key(_ date: Date, calendar: Calendar) -> Int {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return (parts.year ?? 0) * 10000 + (parts.month ?? 0) * 100 + (parts.day ?? 0)
    }

    public static func date(_ key: Int, calendar: Calendar) -> Date? {
        guard (10101...99991231).contains(key),
              let value = calendar.date(from: DateComponents(year: key / 10000, month: key / 100 % 100, day: key % 100)),
              Self.key(value, calendar: calendar) == key else { return nil }
        return calendar.startOfDay(for: value)
    }
}

public enum GrowthAction: Sendable {
    case quiet(Bool), goal(Int), pin(String), read(String), outfit(Int), stamp(Int)
    case decorate(RoomDecoration)
    case replacePin(old: String, new: String)
    case reviewed, backdated, revisited, stopped, theme(String)
}

public struct GrowthBadge: Identifiable, Sendable {
    public let id: String
    public let target: Int
    public let secret: Bool
    let metric: Metric

    enum Metric: String, Sendable {
        case entries, days, streak, quiet, months, weeks, comeback, return30, anniversary, festival
        case deposit, wish, positive, budget, paid, currencies, subscription, refund
        case review, backdated, revisited, stopped, theme
    }

    private init(_ id: String, _ metric: Metric, _ target: Int = 1, secret: Bool = false) {
        self.id = id
        self.metric = metric
        self.target = target
        self.secret = secret
    }

    public static let all: [Self] = [
        .init("hello", .entries), .init("three", .streak, 3), .init("seven", .streak, 7),
        .init("month", .streak, 30), .init("hundred", .days, 100), .init("seasons", .days, 365),
        .init("return", .comeback), .init("pause", .quiet), .init("picnic", .quiet, 7),
        .init("pages", .entries, 10), .init("journal", .entries, 100), .init("library", .entries, 1000),
        .init("sprout", .days, 14), .init("maple", .days, 60), .init("forest", .days, 180),
        .init("weekend", .weeks, 4), .init("quarter", .months, 3), .init("calendar", .months, 12),
        .init("bean", .deposit), .init("jar", .deposit, 10), .init("dream", .wish),
        .init("garden", .wish, 5), .init("balance", .positive), .init("shield", .budget, 3),
        .init("light", .stopped), .init("graduate", .paid), .init("review", .review),
        .init("cycle", .subscription), .init("refund", .refund), .init("anniversary", .anniversary, secret: true),
        .init("spring", .festival, secret: true), .init("time", .backdated, secret: true),
        .init("world", .currencies, 3, secret: true), .init("paint", .theme, 3, secret: true),
        .init("reunion", .return30, secret: true), .init("post", .revisited, secret: true)
    ]
}
