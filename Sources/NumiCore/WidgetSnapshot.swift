import Foundation

/// This file also builds in the extension. Never pass transaction notes or entire ledgers to WidgetKit.
public struct WidgetSnapshot: Codable, Equatable, Sendable {
    public static let group = "group.com.numi.shared"
    public static var file: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent("WidgetSummary.json")
    }

    /// A widget process can read defaults before they have propagated. Publish the file before reloading.
    public func publish(to url: URL) throws -> Bool {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        var payload = self
        if protected {
            payload = WidgetSnapshot(day: day, locale: locale, metrics: nil)
            payload.protected = true
        }
        let data = try encoder.encode(payload)
        guard data != (try? Data(contentsOf: url)) else { return false }
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return true
    }

    public let day: Date
    public let locale: String
    public let metrics: Metrics?
    public let capturedAt: Date?
    public var protected = false
    public var growth: Growth?

    /// Opt-in, day-scoped, no ledger identifiers or financial values.
    public struct Growth: Codable, Equatable, Sendable {
        public let days: Int
        public let active: Bool
        public let badges: Int
        public let stage: Int
        public init(days: Int, active: Bool, badges: Int, stage: Int) {
            self.days = days
            self.active = active
            self.badges = badges
            self.stage = stage
        }
    }

    public func companion(at date: Date, calendar: Calendar) -> Growth? {
        guard !protected, day == calendar.startOfDay(for: date) else { return nil }
        return growth
    }

    public enum Direction: String, Codable, Sendable { case up, down, flat }

    public struct Metrics: Codable, Equatable, Sendable {
        public var today: String?
        public var available: String?
        public var dailyAllowance: String?
        public var monthly: String?
        public var weekly: String?
        public var changeDirection: Direction?
        public var changeAmount: String?
        public var leadingCategory: String?
        public var leadingAmount: String?
        public var dailyAmounts: [Int64] = []
        public var nextName: String?
        public var nextDate: Date?
        public var nextAmount: String?
    }

    public init(day: Date, locale: String, metrics: Metrics?, capturedAt: Date? = nil) {
        self.day = day
        self.locale = locale
        self.metrics = metrics
        self.capturedAt = capturedAt
    }

    public enum Display: Equatable, Sendable {
        case current(Metrics)
        case yesterday(asOf: Date, spending: Metrics)
        case stale, hidden, protected
    }

    public func display(at now: Date, calendar: Calendar) -> Display {
        guard !protected else { return .protected }
        guard let metrics else { return .hidden }
        if let capturedAt, capturedAt > now || calendar.startOfDay(for: capturedAt) != day { return .stale }
        let today = calendar.startOfDay(for: now)
        if day == today { return .current(metrics) }
        // Legacy files have no reliable cutoff. Never infer a full day's spending from them.
        guard let capturedAt, calendar.dateInterval(of: .day, for: day)?.end == today else { return .stale }
        let spending = Metrics(today: metrics.today, weekly: metrics.weekly,
                               changeDirection: metrics.changeDirection, changeAmount: metrics.changeAmount,
                               dailyAmounts: metrics.dailyAmounts)
        return .yesterday(asOf: capturedAt, spending: spending)
    }

    public func validMetrics(at now: Date, calendar: Calendar) -> Metrics? {
        guard case .current(let metrics) = display(at: now, calendar: calendar) else { return nil }
        return metrics
    }

    /// Include the expiry entry up front in case WidgetKit delays its next provider call.
    public func timelineDates(from now: Date, calendar: Calendar) -> [Date] {
        guard let midnight = calendar.dateInterval(of: .day, for: now)?.end else { return [now] }
        var dates = [now, midnight]
        if case .yesterday = display(at: midnight, calendar: calendar),
           let expiry = calendar.dateInterval(of: .day, for: midnight)?.end {
            dates.append(expiry)
        }
        return dates
    }
}

/// Links carry no account identifiers, amounts or user-entered names.
public enum WidgetDestination: String, CaseIterable, Sendable {
    case quick, templates, today, week, month, budget, upcoming, category, yesterday, refresh, growth
    case throughYesterday = "previousweek"

    public var url: URL { URL(string: "numi://" + rawValue)! }

    public init?(url: URL) {
        guard url.scheme == "numi", let host = url.host else { return nil }
        self.init(rawValue: host)
    }
}
