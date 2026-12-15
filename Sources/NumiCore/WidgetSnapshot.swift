import Foundation

/// This file also builds in the extension. Never pass transaction notes or entire ledgers to WidgetKit.
public struct WidgetSnapshot: Codable, Equatable, Sendable {
    public static let key = "widget.snapshot.v2"
    public static let group = "group.com.numi.shared"
    public let day: Date
    public let locale: String
    public let metrics: Metrics?
    public var protected = false

    public struct Metrics: Codable, Equatable, Sendable {
        public var today: String?
        public var available: String?
        public var monthly: String?
        public var weekly: String?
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
        day == calendar.startOfDay(for: now) ? metrics : nil
    }
}
