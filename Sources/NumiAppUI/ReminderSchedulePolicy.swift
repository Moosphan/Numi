import Foundation
import NumiCore

enum ReminderSchedulePolicy {
    static func canSchedule(reminderDate: Date?, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard let reminderDate, let minute = calendar.dateInterval(of: .minute, for: reminderDate) else { return false }
        return minute.start > now
    }

    static func fireDate(due: Date, days: Int, minute: Int, calendar: Calendar, now: Date) -> Date? {
        guard ReminderLeadTime.supportedDays.contains(days), (0..<1440).contains(minute),
              let day = calendar.date(byAdding: .day, value: -days, to: calendar.startOfDay(for: due)),
              let fire = calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day,
                                       matchingPolicy: .nextTime, repeatedTimePolicy: .first),
              calendar.isDate(fire, inSameDayAs: day),
              canSchedule(reminderDate: fire, now: now, calendar: calendar) else { return nil }
        return fire
    }
}

public enum PlanReminderID: Hashable, Sendable {
    case subscription(UUID)
    case installment(UUID)

    var identifier: String {
        switch self {
        case .subscription(let id): "subscription-reminder-" + id.uuidString
        case .installment(let id): "installment-reminder-" + id.uuidString
        }
    }

    public init?(_ identifier: String) {
        let parts = identifier.split(separator: "-", maxSplits: 2)
        guard parts.count == 3, parts[1] == "reminder", let id = UUID(uuidString: String(parts[2])) else { return nil }
        switch parts[0] {
        case "subscription": self = .subscription(id)
        case "installment": self = .installment(id)
        default: return nil
        }
        guard self.identifier == identifier else { return nil }
    }
}

struct PlanReminder: Equatable {
    let id: PlanReminderID
    let fire: Date
    let title: String
    let body: String
    let anonymous: Bool
}

struct PlanReminderOptions: Equatable {
    var subscriptionDays = 1
    var installmentDays = 1
    var minute = 9 * 60
    var showDetails = false
    var locked = false
    var hideAmounts = false

    var detailsAllowed: Bool { showDetails && !locked && !hideAmounts }
}

/// Each plan owns at most one notification. Keep paused and settled plans in
/// the inventory so that pausing and resuming does not erase a user's choice.
struct PlanReminderSchedule: Equatable {
    private(set) var inventory: Set<PlanReminderID> = []
    private(set) var active: Set<PlanReminderID> = []
    private(set) var requests: [PlanReminderID: PlanReminder] = [:]
    let detailsAllowed: Bool

    init(subscriptions: [Subscription], plans: [InstallmentPlan], periods: [InstallmentPeriod],
         options: PlanReminderOptions, now: Date = Date(), calendar: Calendar = .current) {
        detailsAllowed = options.detailsAllowed
        let formatter = DateFormatter()
        formatter.locale = NumiLocalized.currentLocale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate("yMMMd")

        func make(_ id: PlanReminderID, due: Date, lead: Int, name: String, amount: @autoclosure () -> Money,
                  period: Int? = nil) -> PlanReminder? {
            guard let fire = ReminderSchedulePolicy.fireDate(due: due, days: lead, minute: options.minute,
                                                             calendar: calendar, now: now) else { return nil }
            let title = NumiLocalized.string(period == nil ? "subscription.reminder.title" : "installment.reminder.title")
            let day = formatter.string(from: due)
            let text: String
            if options.detailsAllowed {
                let label = period.map { name + " · " + NumiLocalized.string("installment.period.n", $0 + 1) } ?? name
                text = NumiLocalized.string("plan.notice.details", label, amount().formatted(), day)
            } else {
                text = NumiLocalized.string("plan.notice.private", day)
            }
            return PlanReminder(id: id, fire: fire, title: title, body: text, anonymous: !options.detailsAllowed)
        }

        for sub in subscriptions {
            let id = PlanReminderID.subscription(sub.id)
            inventory.insert(id)
            guard sub.scheduled(sub.nextBillingDate, calendar: calendar) else { continue }
            active.insert(id)
            let title = sub.terms?.trial == true ? NumiLocalized.string("renew.trialNotice") :
                sub.terms?.nextPrice != nil && sub.nextPrice.minorUnits > sub.amount.minorUnits ? NumiLocalized.string("renew.increase") : nil
            if let request = make(id, due: sub.nextBillingDate, lead: options.subscriptionDays,
                                name: sub.name, amount: sub.nextPrice) {
                requests[id] = PlanReminder(id: id, fire: request.fire, title: request.anonymous ? request.title : title ?? request.title,
                                            body: request.body, anonymous: request.anonymous)
            }
        }
        let byPlan = Dictionary(grouping: periods.filter { !$0.isPaid && !$0.isSkipped }, by: \.planID)
        for plan in plans {
            let id = PlanReminderID.installment(plan.id)
            inventory.insert(id)
            guard let unpaid = byPlan[plan.id] else { continue }
            active.insert(id)
            for period in unpaid.sorted(by: { $0.dueDate < $1.dueDate }) {
                guard let request = make(id, due: period.dueDate, lead: options.installmentDays, name: plan.name,
                                         amount: plan.amount(for: period.periodIndex), period: period.periodIndex) else { continue }
                requests[id] = request
                break
            }
        }
    }
}
