import Foundation

public enum BackupReminderSchedulePolicy {
    public static let intervals = [7, 14, 30]

    /// Minute-precision calendar triggers must never round a future deadline into the past.
    static func triggerDate(_ deadline: Date) -> Date {
        Date(timeIntervalSince1970: (deadline.timeIntervalSince1970 / 60).rounded(.up) * 60)
    }

    static func tomorrow(from now: Date, calendar: Calendar = .current) -> Date? {
        guard let nextDay = calendar.date(byAdding: .day, value: 1, to: now) else { return nil }
        // At 23:59 rounding up would skip the day the user chose.
        return calendar.dateInterval(of: .minute, for: nextDay)?.start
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

/// Preserve the existing scheduling entry points while serializing writes through the same queue.
@MainActor
public enum BackupReminderScheduler {
    public static func requestAuthorization() async -> Bool {
        let client = ReminderClients.shared
        if await client.access() == .undecided { try? await client.requestAccess() }
        return await client.access() == .allowed
    }

    public static func schedule(lastBackupAt: Date?, intervalDays: Int) async -> Bool {
        await BackupReminderCenter.shared.schedule(lastBackupAt: lastBackupAt, intervalDays: intervalDays)
    }

    public static func cancel() {
        BackupReminderCenter.shared.setEnabled(false)
    }
}
