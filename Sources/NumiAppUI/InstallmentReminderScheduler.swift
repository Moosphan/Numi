import Foundation
import NumiCore

#if canImport(UserNotifications)
import UserNotifications
#endif

public enum InstallmentReminderScheduler {
    public enum ReminderAction: Equatable, Sendable {
        case schedule(InstallmentPeriod)
        case cancel
    }

    public static func reminderAction(
        plan: InstallmentPlan,
        periods: [InstallmentPeriod]
    ) -> ReminderAction {
        guard let period = plan.nextPendingInstallmentPeriod(from: periods) else {
            return .cancel
        }
        return .schedule(period)
    }

    public static func schedule(
        plan: InstallmentPlan,
        periods: [InstallmentPeriod],
        daysBefore: Int = 1,
        calendar: Calendar = .current
    ) async -> Bool {
        #if canImport(UserNotifications)
        let identifier = notificationIdentifier(for: plan.id)
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        guard case let .schedule(period) = reminderAction(plan: plan, periods: periods),
              let reminderDate = period.reminderDate(daysBefore: daysBefore, calendar: calendar),
              ReminderSchedulePolicy.canSchedule(reminderDate: reminderDate) else { return false }

        let content = UNMutableNotificationContent()
        content.title = NumiLocalized.string("installment.reminder.title")
        content.body = NumiLocalized.string(
            "installment.reminder.body",
            plan.name,
            NumiLocalized.string("installment.period.n", period.periodIndex + 1),
            plan.amount(for: period.periodIndex).formatted()
        )
        content.sound = .default

        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: reminderDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
        #else
        return false
        #endif
    }

    public static func schedule(
        plans: [InstallmentPlan],
        periods: [InstallmentPeriod],
        daysBefore: Int = 1,
        calendar: Calendar = .current
    ) async {
        for plan in plans {
            await schedule(plan: plan, periods: periods, daysBefore: daysBefore, calendar: calendar)
        }
    }

    public static func cancel(planID: UUID) {
        #if canImport(UserNotifications)
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [notificationIdentifier(for: planID)]
        )
        #endif
    }

    private static func notificationIdentifier(for planID: UUID) -> String {
        "installment-reminder-\(planID.uuidString)"
    }
}
