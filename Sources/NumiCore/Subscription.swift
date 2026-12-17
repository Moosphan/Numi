import Foundation

// MARK: - Subscription Cycle

public enum SubscriptionCycle: String, Codable, CaseIterable, Sendable {
    case daily = "daily"
    case weekdays = "weekdays"
    case weekly = "weekly"
    case monthly = "monthly"
    case monthlyFirstWeekday = "monthlyFirstWeekday"
    case monthEnd = "monthEnd"
    case quarterly = "quarterly"
    case yearly = "yearly"
    case custom = "custom"

    public var displayName: String {
        switch self {
        case .daily: return NumiLocalized.string( "subscription.cycle.daily")
        case .weekdays: return NumiLocalized.string("subscription.cycle.weekdays")
        case .weekly: return NumiLocalized.string( "subscription.cycle.weekly")
        case .monthly: return NumiLocalized.string( "subscription.cycle.monthly")
        case .monthlyFirstWeekday: return NumiLocalized.string("subscription.cycle.monthly.first.weekday")
        case .monthEnd: return NumiLocalized.string("subscription.cycle.month.end")
        case .quarterly: return NumiLocalized.string("subscription.cycle.quarterly")
        case .yearly: return NumiLocalized.string( "subscription.cycle.yearly")
        case .custom: return NumiLocalized.string("subscription.cycle.custom")
        }
    }
}

public enum SubscriptionIntervalUnit: String, Codable, CaseIterable, Sendable {
    case day
    case week
    case month
    case year

    public var displayName: String {
        switch self {
        case .day: return NumiLocalized.string("subscription.interval.unit.day")
        case .week: return NumiLocalized.string("subscription.interval.unit.week")
        case .month: return NumiLocalized.string("subscription.interval.unit.month")
        case .year: return NumiLocalized.string("subscription.interval.unit.year")
        }
    }
}

public struct SubscriptionInterval: Codable, Equatable, Hashable, Sendable {
    public let value: Int
    public let unit: SubscriptionIntervalUnit

    public init?(value: Int, unit: SubscriptionIntervalUnit) {
        guard value > 0 else { return nil }
        self.value = value
        self.unit = unit
    }
}

// MARK: - Subscription Model

public struct Subscription: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public var ledgerID: UUID?
    public var logo: PlanLogo?
    public var name: String
    public var amount: Money
    public var cycle: SubscriptionCycle
    public var customInterval: SubscriptionInterval?
    public var categoryID: UUID?
    public var accountID: UUID?
    public var nextBillingDate: Date
    /// Only needed while the next occurrence is clipped by a short month.
    /// A missing value (including older backups) uses the known next date.
    public var originalBillingDay: Int?
    /// Nil inherits the app preference, including subscriptions from older backups.
    public var terms: SubscriptionTerms?
    public var confirmationOverride: Bool?

    public func requiresConfirmation(global: Bool) -> Bool {
        terms?.manual == true || (confirmationOverride ?? global)
    }
    public var isEnabled: Bool
    public var note: String

    public init(
        id: UUID = UUID(),
        ledgerID: UUID? = nil,
        name: String,
        amount: Money,
        cycle: SubscriptionCycle,
        customInterval: SubscriptionInterval? = nil,
        categoryID: UUID? = nil,
        accountID: UUID? = nil,
        nextBillingDate: Date,
        isEnabled: Bool = true,
        note: String = ""
    ) {
        self.id = id
        self.ledgerID = ledgerID
        self.name = name
        self.amount = amount
        self.cycle = cycle
        self.customInterval = customInterval
        self.categoryID = categoryID
        self.accountID = accountID
        self.nextBillingDate = nextBillingDate
        self.isEnabled = isEnabled
        self.note = note
    }

    public func billingDay(in calendar: Calendar = .current) -> Int? {
        switch cycle {
        case .monthly, .quarterly, .yearly: break
        case .custom where customInterval?.unit == .month || customInterval?.unit == .year: break
        default: return nil
        }
        let day = calendar.component(.day, from: nextBillingDate)
        guard let originalBillingDay, originalBillingDay > day, originalBillingDay <= 31,
              calendar.range(of: .day, in: .month, for: nextBillingDate)?.last == day else { return day }
        return originalBillingDay
    }

    private func advance(_ date: Date, by component: Calendar.Component, value: Int, calendar: Calendar) -> Date {
        guard let target = calendar.date(byAdding: component, value: value, to: date),
              let last = calendar.range(of: .day, in: .month, for: target)?.last,
              let preferred = billingDay(in: calendar) else { return date }
        let delta = min(preferred, last) - calendar.component(.day, from: target)
        return calendar.date(byAdding: .day, value: delta, to: target) ?? date
    }

    /// Move both fields together, including when a payment is skipped or linked.
    public func advanced(calendar: Calendar = .current) -> Subscription? {
        let next = nextBillingDateAfter(nextBillingDate, calendar: calendar)
        guard next > nextBillingDate else { return nil }
        var updated = self
        updated.terms?.nextPrice = nil
        updated.terms?.trial = false
        updated.terms?.resumeOn = nil
        updated.nextBillingDate = next
        updated.originalBillingDay = billingDay(in: calendar).flatMap {
            $0 > calendar.component(.day, from: next) ? $0 : nil
        }
        return updated
    }

    /// 计算下次扣费日期
    public func nextBillingDateAfter(_ date: Date, calendar: Calendar = .current) -> Date {
        switch cycle {
        case .daily: return calendar.date(byAdding: .day, value: 1, to: date) ?? date
        case .weekdays:
            guard let followingDay = calendar.date(byAdding: .day, value: 1, to: date) else { return date }
            return Self.weekdayDate(onOrAfter: followingDay, calendar: calendar)
        case .weekly: return calendar.date(byAdding: .weekOfYear, value: 1, to: date) ?? date
        case .monthly: return advance(date, by: .month, value: 1, calendar: calendar)
        case .monthlyFirstWeekday:
            guard let followingMonth = calendar.date(byAdding: .month, value: 1, to: date) else { return date }
            return Self.firstWeekdayDate(containing: followingMonth, calendar: calendar)
        case .monthEnd:
            guard let followingMonth = calendar.date(byAdding: .month, value: 1, to: date) else { return date }
            return Self.monthEndDate(containing: followingMonth, calendar: calendar)
        case .quarterly: return advance(date, by: .month, value: 3, calendar: calendar)
        case .yearly: return advance(date, by: .year, value: 1, calendar: calendar)
        case .custom:
            guard let customInterval, customInterval.value > 0 else { return date }
            switch customInterval.unit {
            case .day: return calendar.date(byAdding: .day, value: customInterval.value, to: date) ?? date
            case .week: return calendar.date(byAdding: .weekOfYear, value: customInterval.value, to: date) ?? date
            case .month: return advance(date, by: .month, value: customInterval.value, calendar: calendar)
            case .year: return advance(date, by: .year, value: customInterval.value, calendar: calendar)
            }
        }
    }

    /// Only align new selections. Opening an existing subscription must not move its due date.
    public static func firstBillingDate(onOrAfter selection: Date, cycle: SubscriptionCycle,
                                        calendar: Calendar = .current) -> Date {
        switch cycle {
        case .monthlyFirstWeekday:
            let first = firstWeekdayDate(containing: selection, calendar: calendar)
            if first >= calendar.startOfDay(for: selection) { return first }
            guard let next = calendar.date(byAdding: .month, value: 1, to: first) else { return selection }
            return firstWeekdayDate(containing: next, calendar: calendar)
        case .weekdays: return weekdayDate(onOrAfter: selection, calendar: calendar)
        case .monthEnd: return monthEndDate(containing: selection, calendar: calendar)
        default: return selection
        }
    }

    public static func monthEndDate(containing date: Date, calendar: Calendar = .current) -> Date {
        guard let dayCount = calendar.range(of: .day, in: .month, for: date)?.count,
              let monthEnd = calendar.date(bySetting: .day, value: dayCount, of: date) else {
            return date
        }
        return monthEnd
    }

    public static func weekdayDate(onOrAfter date: Date, calendar: Calendar = .current) -> Date {
        var candidate = date
        for _ in 0..<7 {
            guard calendar.isDateInWeekend(candidate) else { return candidate }
            guard let followingDay = calendar.date(byAdding: .day, value: 1, to: candidate) else { return candidate }
            candidate = followingDay
        }
        return candidate
    }

    public static func firstWeekdayDate(containing date: Date, calendar: Calendar = .current) -> Date {
        let monthComponents = calendar.dateComponents([.year, .month], from: date)
        guard let firstDay = calendar.date(from: monthComponents) else { return date }
        return weekdayDate(onOrAfter: firstDay, calendar: calendar)
    }

    public func dueDates(through date: Date, calendar: Calendar = .current) -> [Date] {
        guard isEnabled else { return [] }
        var dates: [Date] = []
        var nextDate = nextBillingDate
        while nextDate <= date && scheduled(nextDate, calendar: calendar) {
            dates.append(nextDate)
            let advanced = nextBillingDateAfter(nextDate, calendar: calendar)
            guard advanced > nextDate else { break }
            nextDate = advanced
        }
        return dates
    }

    public func reminderDate(daysBefore: Int = 1, calendar: Calendar = .current) -> Date? {
        guard scheduled(nextBillingDate, calendar: calendar), daysBefore >= 0 else { return nil }
        return calendar.date(byAdding: .day, value: -daysBefore, to: nextBillingDate)
    }
}
