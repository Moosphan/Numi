import Foundation

public extension BudgetPeriod {
    var isProject: Bool { self == .trip || self == .holiday }
}

/// Date anchors describe a repeating calendar, not a lower bound on transaction history.
/// For projects both endpoint dates are inclusive in the ledger's local calendar.
public struct BudgetCycle: Codable, Equatable, Hashable, Sendable {
    public var startDay: Int
    public var anchor: Date?
    public var end: Date?
    public var name: String
    public var tag: String?
    public var includeOverspend: Bool

    public init(startDay: Int = 1, anchor: Date? = nil, end: Date? = nil,
                name: String = "", tag: String? = nil, includeOverspend: Bool = false) {
        self.startDay = startDay
        self.anchor = anchor
        self.end = end
        self.name = name
        self.tag = tag
        self.includeOverspend = includeOverspend
    }

    public func valid(for period: BudgetPeriod) -> Bool {
        guard (1...31).contains(startDay) else { return false }
        if period.isProject {
            guard let anchor, let end, anchor <= end, !includeOverspend, startDay == 1,
                  !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, name.count <= 40,
                  tag.map({ RecordTags.valid([$0]) }) ?? true else { return false }
            return true
        }
        guard end == nil, tag == nil, name.isEmpty else { return false }
        switch period {
        case .month: return anchor == nil
        case .week: return startDay == 1
        case .fortnight: return startDay == 1 && anchor != nil
        case .trip, .holiday: return false
        }
    }

    public func window(for period: BudgetPeriod, at date: Date, calendar: Calendar) throws -> BudgetWindow {
        let invalid = CocoaError(.coderInvalidValue)
        guard valid(for: period) else { throw invalid }
        func adding(_ count: Int, daysTo day: Date) throws -> Date {
            guard let result = calendar.date(byAdding: .day, value: count, to: day) else { throw invalid }
            return calendar.startOfDay(for: result)
        }
        let today = calendar.startOfDay(for: date)
        switch period {
        case .month:
            guard let month = calendar.dateInterval(of: .month, for: today)?.start else { throw invalid }
            // Always start at the first of the target month. Adding a month to Feb 28 loses a 31st anchor.
            func boundary(_ offset: Int) throws -> Date {
                guard let first = calendar.date(byAdding: .month, value: offset, to: month),
                      let length = calendar.range(of: .day, in: .month, for: first)?.count else { throw invalid }
                return try adding(min(startDay, length) - 1, daysTo: first)
            }
            let offset = try today < boundary(0) ? -1 : 0
            return try BudgetWindow(previous: boundary(offset - 1), start: boundary(offset), end: boundary(offset + 1))
        case .week, .fortnight:
            let length = period == .week ? 7 : 14
            guard let reference = anchor ?? calendar.dateInterval(of: .weekOfYear, for: today)?.start,
                  let distance = calendar.dateComponents([.day], from: calendar.startOfDay(for: reference), to: today).day
            else { throw invalid }
            let offset = (distance % length + length) % length
            let start = try adding(-offset, daysTo: today)
            return try BudgetWindow(previous: adding(-length, daysTo: start), start: start, end: adding(length, daysTo: start))
        case .trip, .holiday:
            guard let anchor, let end else { throw invalid }
            return try BudgetWindow(previous: nil, start: calendar.startOfDay(for: anchor), end: adding(1, daysTo: end))
        }
    }
}

public struct BudgetWindow: Equatable, Sendable {
    public let previous: DateInterval?
    public let current: DateInterval

    fileprivate init(previous: Date?, start: Date, end: Date) throws {
        guard start < end, previous.map({ $0 < start }) ?? true else { throw CocoaError(.coderInvalidValue) }
        self.previous = previous.map { DateInterval(start: $0, end: start) }
        current = DateInterval(start: start, end: end)
    }
}

public extension BudgetSetting {
    var isGeneral: Bool { !period.isProject && categoryID == nil && accountID == nil }

    /// A category or project cap never reduces the general budget a second time.
    static func primary(in settings: [BudgetSetting], ledger: Ledger) -> BudgetSetting? {
        let active = settings.filter { $0.ledgerID == ledger.id && $0.isGeneral && $0.isEnabled &&
            $0.amount.currencyCode == ledger.currencyCode }
        return active.first { $0.period == .month } ?? active.first { $0.period == .fortnight } ?? active.first
    }
}
