import Foundation
import NumiCore

#if canImport(UserNotifications)
import UserNotifications
#endif

public enum BackupReminderSchedulePolicy {
    public static let intervals = [7, 14, 30]

    /// Minute-precision calendar triggers must never round a future deadline into the past.
    static func triggerDate(_ deadline: Date) -> Date {
        Date(timeIntervalSince1970: (deadline.timeIntervalSince1970 / 60).rounded(.up) * 60)
    }

    static func tomorrow(from now: Date, calendar: Calendar = .current) -> Date? {
        calendar.date(byAdding: .day, value: 1, to: now).map(triggerDate)
    }

    public static func nextReminderDate(
        lastBackupAt: Date?,
        intervalDays: Int,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Date? {
        guard intervals.contains(intervalDays) else { return nil }
        let reminderDate = lastBackupAt.flatMap { date -> Date? in
            guard date <= now else { return nil }
            return calendar.date(byAdding: .day, value: intervalDays, to: date)
        } ?? now
        guard reminderDate <= now else { return reminderDate }
        guard let currentMinute = calendar.dateInterval(of: .minute, for: now)?.start else {
            return now.addingTimeInterval(60)
        }
        return calendar.date(byAdding: .minute, value: 1, to: currentMinute)
    }
}

public enum BackupReminderPreferencePolicy {
    public static func enabledValue(
        requestedEnabled: Bool,
        schedulingSucceeded: Bool
    ) -> Bool {
        requestedEnabled && schedulingSucceeded
    }
}

public enum BackupReminderScheduler {
    private static let identifier = "backup-reminder"

    public static func requestAuthorization() async -> Bool {
        #if canImport(UserNotifications)
        do {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        } catch {
            return false
        }
        #else
        return false
        #endif
    }

    public static func schedule(lastBackupAt: Date?, intervalDays: Int) async -> Bool {
        #if canImport(UserNotifications)
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        guard let date = BackupReminderSchedulePolicy.nextReminderDate(
            lastBackupAt: lastBackupAt,
            intervalDays: intervalDays
        ) else { return false }
        let content = UNMutableNotificationContent()
        content.title = NumiLocalized.string("backup.reminder.notification.title")
        content.body = NumiLocalized.string("backup.reminder.notification.body")
        content.sound = .default
        let fire = BackupReminderSchedulePolicy.triggerDate(date)
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        do {
            try await center.add(UNNotificationRequest(
                identifier: identifier,
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            ))
            return true
        } catch {
            return false
        }
        #else
        return false
        #endif
    }

    public static func cancel() {
        #if canImport(UserNotifications)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
        #endif
    }
}
