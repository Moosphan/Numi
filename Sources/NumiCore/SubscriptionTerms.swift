import Foundation

public struct SubscriptionTerms: Codable, Hashable, Sendable {
    public struct PriceChange: Codable, Hashable, Sendable {
        public let date: Date
        public let previous: Money
        public let current: Money
    }

    public var manual = false
    public var trial = false
    public var nextPrice: Money?
    public var cancelled = false
    public var resumeOn: Date?
    /// Service stops before the first charge on this local calendar day.
    public var endsOn: Date?
    public var managementURL: URL?
    public private(set) var changes: [PriceChange] = []

    public init() {}

    public mutating func recordPrice(from previous: Money, to current: Money, at date: Date = Date()) {
        guard previous != current, previous.currencyCode == current.currencyCode else { return }
        changes.append(.init(date: date, previous: previous, current: current))
    }

    public static func checkedLink(_ text: String) -> URL? {
        guard let url = URL(string: text), url.scheme?.lowercased() == "https",
              let host = url.host, host.contains("."), url.user == nil, url.password == nil else { return nil }
        return url
    }
}

public extension Subscription {
    enum Status: String, CaseIterable, Sendable { case active, trial, paused, cancelled, expired }

    func status(at now: Date = Date(), calendar: Calendar = .current) -> Status {
        if terms?.cancelled == true { return .cancelled }
        if let end = terms?.endsOn, calendar.startOfDay(for: end) <= now { return .expired }
        if !isEnabled || (terms?.resumeOn.map { calendar.startOfDay(for: $0) > now } ?? false) { return .paused }
        return terms?.trial == true && now < nextBillingDate ? .trial : .active
    }

    var nextPrice: Money { terms?.nextPrice ?? amount }

    func scheduled(_ date: Date, calendar: Calendar = .current) -> Bool {
        guard isEnabled, terms?.cancelled != true, nextPrice.minorUnits > 0,
              nextPrice.currencyCode == amount.currencyCode else { return false }
        if let end = terms?.endsOn, date >= calendar.startOfDay(for: end) { return false }
        if let resume = terms?.resumeOn, date < calendar.startOfDay(for: resume) { return false }
        return true
    }

    /// Pause skips complete occurrences, retaining the original day and the next paid price.
    mutating func resume(on day: Date, calendar: Calendar = .current) {
        let start = calendar.startOfDay(for: day)
        isEnabled = true
        while nextBillingDate < start {
            guard let following = advanced(calendar: calendar) else { isEnabled = false; return }
            nextBillingDate = following.nextBillingDate
            originalBillingDay = following.originalBillingDay
        }
    }
}
