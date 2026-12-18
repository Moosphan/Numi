import Foundation

/// Pure ledger projection. All mutations go through apply, including replays.
public struct GrowthDiary: Sendable {
    public static let stages = [0, 7, 30, 90, 180, 365]
    public private(set) var journal: GrowthJournal
    public private(set) var days = Set<Date>()
    public private(set) var current = 0
    public private(set) var longest = 0
    public private(set) var week = 0
    public private(set) var progress: [String: Int] = [:]
    public private(set) var memories: [GrowthMemory] = []
    private(set) var reunion = false
    public let facts: GrowthFacts
    public var stage: Int { Self.stages.lastIndex { $0 <= journal.highWater } ?? 0 }
    public var quiet: Bool { journal.quietDays.contains(facts.todayKey) }
    public var spent: Bool { facts.expenses.contains(facts.todayKey) }
    public var active: Bool { days.contains(facts.today) }
    public var unread: Int { journal.letters.lazy.filter { !$0.read }.count }

    /// Follow the visible newest-first order, wrapping once if a reader started mid-list.
    public func nextUnread(after id: String) -> GrowthLetter? {
        let letters = journal.letters
        guard let index = letters.firstIndex(where: { $0.id == id }) else { return nil }
        return letters.suffix(from: index + 1).first(where: { !$0.read })
            ?? letters.prefix(upTo: index).first(where: { !$0.read })
    }

    public init(facts: GrowthFacts, journal: GrowthJournal) {
        self.facts = facts
        self.journal = journal.id == facts.ledgerID ? journal : GrowthJournal(ledgerID: facts.ledgerID)
        self.journal.quietDays.subtract(facts.expenses)
        for wish in facts.wishes where wish.purchased {
            self.journal.keepsakes[wish.id] = Self.plant(for: wish)
        }
        update()
    }

    public static func plant(for wish: Wish) -> Int {
        let name = wish.name.lowercased()
        if ["旅行", "机票", "旅遊", "trip", "flight", "旅"].contains(where: name.contains) { return 1 }
        if ["学", "學", "书", "読", "book", "course"].contains(where: name.contains) { return 2 }
        if ["家", "沙发", "home", "sofa", "家具"].contains(where: name.contains) { return 3 }
        if ["手机", "电脑", "相机", "phone", "mac", "ipad", "camera", "カメラ"].contains(where: name.contains) { return 0 }
        return 4
    }

    public mutating func apply(_ action: GrowthAction) {
        var event: String?
        switch action {
        case .quiet(let on):
            guard !spent else { return }
            if on { journal.quietDays.insert(facts.todayKey) } else { journal.quietDays.remove(facts.todayKey) }
        case .goal(let value):
            guard [3, 5, 7].contains(value) else { return }
            journal.weeklyGoal = value
            return
        case .pin(let id):
            guard journal.awards[id] != nil else { return }
            if journal.pins.contains(id) { journal.pins.removeAll { $0 == id } }
            else if journal.pins.count < GrowthJournal.pinLimit { journal.pins.append(id) }
            return
        case .replacePin(let old, let new):
            guard let slot = journal.pins.firstIndex(of: old), journal.awards[new] != nil,
                  !journal.pins.contains(new) else { return }
            journal.pins[slot] = new
            return
        case .read(let id):
            if let index = journal.letters.firstIndex(where: { $0.id == id }) { journal.letters[index].read = true }
            return
        case .outfit(let id):
            if (0...stage).contains(id) { journal.outfit = id }
            return
        case .stamp(let id):
            if (0...stage).contains(id) { journal.stamp = id }
            return
        case .decorate(let item):
            guard item.days <= journal.highWater else { return }
            var selection = decorations
            if !selection.insert(item).inserted { selection.remove(item) }
            journal.decorations = Set(selection.map(\.rawValue))
            return
        case .reviewed:
            journal.lastReview = facts.today
            event = "review"
        case .backdated: event = "backdated"
        case .revisited: event = "revisited"
        case .stopped: event = "stopped"
        case .theme(let id): event = "theme." + id
        }
        if let event {
            guard journal.events[event] == nil else { return }
            journal.events[event] = facts.today
        }
        update()
    }

    private mutating func update() {
        let timeline = GrowthTimeline(facts: facts, journal: journal)
        days = timeline.days
        reunion = timeline.dates[.comeback]?.last == facts.today
        // Rebuild from visible records rather than permanent awards. Corrections
        // and deletions must also correct the dates on the postcards.
        memories = []
        func remember(_ kind: GrowthMemory.Kind, _ date: Date?) {
            if let date { memories.append(.init(id: kind, date: date)) }
        }
        if let lastYear = GrowthDay.date(facts.todayKey - 10000, calendar: facts.calendar),
           facts.entries.contains(lastYear) { remember(.lastYear, lastYear) }
        remember(.travel, facts.companion.firstTravel)
        remember(.hundred, timeline.dates[.days]?.dropFirst(99).first)
        remember(.thousand, facts.dates[.entries]?.dropFirst(999).first)
        remember(.first, facts.dates[.entries]?.first)
        week = timeline.week
        current = timeline.current
        longest = timeline.longest
        journal.highWater = max(days.count, journal.highWater)
        for badge in GrowthBadge.all {
            let earned = timeline.dates[badge.metric] ?? []
            if earned.count >= badge.target && journal.awards[badge.id] == nil {
                journal.awards[badge.id] = earned[badge.target - 1]
            }
            progress[badge.id] = journal.awards[badge.id] == nil ? earned.count : badge.target
        }
        journal.deliver(for: timeline, todayKey: facts.todayKey, calendar: facts.calendar)
    }
}
