import Foundation

public enum GrowthMood: String, CaseIterable, Sendable {
    case morning, breakfast, writing, saving, wish, picnic, rest, reunion, reset, hello, quiet
}

public enum RoomDecoration: String, CaseIterable, Sendable {
    case blanket, cushion, plant, lamp, oranges, medals, season

    public var days: Int {
        switch self {
        case .blanket: 0
        case .cushion: 1
        case .plant: 3
        case .lamp: 5
        case .oranges: 7
        case .medals: 14
        case .season: 30
        }
    }
}

public struct GrowthChallenge: Identifiable, Sendable {
    public enum Kind: String, CaseIterable, Sendable { case breakfast, review, tag }
    public let id: Kind
    public let progress: Int
    public var target: Int { id == .breakfast ? 3 : 1 }
    public var complete: Bool { progress >= target }
}

public struct GrowthMemory: Identifiable, Equatable, Sendable {
    public enum Kind: String, CaseIterable, Sendable { case lastYear, travel, hundred, thousand, first }
    public let id: Kind
    public let date: Date
}

// Only the day of a matching expense survives projection. Never infer breakfast
// from an early payment or travel from a merchant or transaction note.
struct CompanionFacts: Sendable {
    var breakfasts = Set<Int>()
    var firstTravel: Date?
    var tagged = false
    var overBudget = false
    var saved = false
    var wish = false

    static func hasBreakfastPrefix(_ note: String) -> Bool {
        let label = note.drop(while: { $0.isWhitespace }).prefix { !$0.isWhitespace && !$0.isPunctuation }
        return !label.isEmpty && isBreakfast(String(label))
    }

    static func isBreakfast(_ label: String) -> Bool {
        switch label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "早餐", "早饭", "早飯", "breakfast", "朝食", "朝ごはん", "朝ご飯": true
        default: false
        }
    }
}

extension GrowthDiary {
    public func mood(at date: Date, hidden: Bool) -> GrowthMood {
        let calendar = facts.calendar
        let hour = calendar.component(.hour, from: date)
        if hour < 6 || hour >= 22 { return .rest }
        if !hidden && calendar.isDate(date, inSameDayAs: facts.today) {
            if facts.companion.wish { return .wish }
            if facts.companion.saved { return .saving }
            if reunion { return .reunion }
            if hour < 12 && facts.companion.breakfasts.contains(facts.todayKey) { return .breakfast }
            if facts.companion.overBudget && spent { return .reset }
            if quiet { return .quiet }
            if active { return .writing }
        }
        if hour < 11 { return .morning }
        return calendar.isDateInWeekend(date) ? .picnic : .hello
    }

    public var decorations: Set<RoomDecoration> {
        let available = RoomDecoration.allCases.filter { journal.highWater >= $0.days }
        guard let chosen = journal.decorations else {
            return Set(available.filter { [.blanket, .plant, .lamp, .medals].contains($0) })
        }
        return Set(available.filter { chosen.contains($0.rawValue) })
    }

    public var challenges: [GrowthChallenge] {
        func inWeek(_ date: Date?) -> Int {
            guard let date, date >= facts.weekStart, date <= facts.now else { return 0 }
            return 1
        }
        return [
            .init(id: .breakfast, progress: min(3, facts.companion.breakfasts.count)),
            .init(id: .review, progress: inWeek(journal.lastReview ?? journal.events["review"])),
            .init(id: .tag, progress: facts.companion.tagged ? 1 : 0)
        ]
    }
}
