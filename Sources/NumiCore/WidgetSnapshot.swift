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
        let data = try encoder.encode(self)
        guard data != (try? Data(contentsOf: url)) else { return false }
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return true
    }

    public let day: Date
    public let locale: String
    public let metrics: Metrics?
    public var protected = false

    public enum Direction: String, Codable, Sendable { case up, down, flat }

    public struct Metrics: Codable, Equatable, Sendable {
        public var today: String?
        public var available: String?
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

    public init(day: Date, locale: String, metrics: Metrics?) {
        self.day = day
        self.locale = locale
        self.metrics = metrics
    }

    public func validMetrics(at now: Date, calendar: Calendar) -> Metrics? {
        !protected && day == calendar.startOfDay(for: now) ? metrics : nil
    }
}

/// Links carry no account identifiers, amounts or user-entered names.
public enum WidgetDestination: String, CaseIterable, Sendable {
    case quick, templates, today, week, month, budget, upcoming, category

    public var url: URL { URL(string: "numi://" + rawValue)! }

    public init?(url: URL) {
        guard url.scheme == "numi", let host = url.host else { return nil }
        self.init(rawValue: host)
    }
}
