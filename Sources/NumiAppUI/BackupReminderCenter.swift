import Combine
import Foundation
import NumiCore
import UserNotifications

struct BackupNotice: Equatable {
    let date: Date
    let title: String
    let body: String

    init(date: Date, title: String = NumiLocalized.string("backup.reminder.notification.title"),
         body: String = NumiLocalized.string("backup.reminder.notification.body")) {
        self.date = date
        self.title = title
        self.body = body
    }
}

@MainActor
protocol BackupReminderClient: NotificationAuthorization {
    func pendingBackup() async -> BackupNotice?
    func replaceBackup(_ notice: BackupNotice) async throws
    func clearBackup()
    func clearDeliveredBackup()
}

extension SystemPlanNotifications: BackupReminderClient {
    private static let backupID = ReminderDestination.backupIdentifier

    func pendingBackup() async -> BackupNotice? {
        let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
        guard let request = requests.first(where: { $0.identifier == Self.backupID }),
              let trigger = request.trigger as? UNCalendarNotificationTrigger,
              !trigger.repeats, let date = trigger.nextTriggerDate() else { return nil }
        return BackupNotice(date: date, title: request.content.title, body: request.content.body)
    }

    func replaceBackup(_ notice: BackupNotice) async throws {
        let content = UNMutableNotificationContent()
        content.title = notice.title
        content.body = notice.body
        content.sound = .default
        let calendar = Calendar(identifier: .gregorian)
        let parts = calendar.dateComponents(in: TimeZone(secondsFromGMT: 0)!, from: notice.date)
        let components = DateComponents(calendar: calendar, timeZone: parts.timeZone, year: parts.year,
                                        month: parts.month, day: parts.day, hour: parts.hour, minute: parts.minute, second: 0)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        try await UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: Self.backupID, content: content, trigger: trigger))
    }

    func clearBackup() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.backupID])
    }

    func clearDeliveredBackup() {
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [Self.backupID])
    }
}

#if DEBUG
extension IsolatedPlanNotifications: BackupReminderClient {
    private static let key = "test.backup.pending"
    func pendingBackup() async -> BackupNotice? {
        guard let date = PlanReminderPreferences.store.object(forKey: Self.key) as? Date,
              date > Date() else { return nil }
        return BackupNotice(date: date)
    }
    func replaceBackup(_ notice: BackupNotice) async throws {
        if UserDefaults.standard.bool(forKey: "numi.test.dropBackup") { return }
        PlanReminderPreferences.store.set(notice.date, forKey: Self.key)
    }
    func clearBackup() { PlanReminderPreferences.store.removeObject(forKey: Self.key) }
    func clearDeliveredBackup() {}
}
#endif

/// A single writer for the one-shot manual backup reminder. A foreground check
/// reconciles the saved deadline without sending another alert after it passed.
@MainActor
public final class BackupReminderCenter: ObservableObject {
    public static let shared: BackupReminderCenter = {
        let defaults = PlanReminderPreferences.store
        #if DEBUG
        if ReminderClients.shared is IsolatedPlanNotifications {
            let fixture = UserDefaults.standard.string(forKey: "numi.test.manualBackup")
            if fixture == "due" {
                defaults.set(true, forKey: Key.enabled)
                defaults.set(Date().addingTimeInterval(-60), forKey: Key.deadline)
            } else if fixture == "recent" {
                defaults.set(Date().addingTimeInterval(-86400).timeIntervalSince1970, forKey: Key.last)
            }
        }
        #endif
        return BackupReminderCenter(client: ReminderClients.shared, defaults: defaults)
    }()

    private enum Key {
        static let enabled = "app.backup.reminder.enabled"
        static let interval = "app.backup.reminder.intervalDays"
        static let last = "app.backup.reminder.lastBackupAt"
        static let deadline = "app.backup.reminder.deadline"
    }

    enum Status: Equatable { case off, checking, scheduled(Date), due, denied, failed }
    private enum Target { case inherited, recalculate, fixed(Date) }

    @Published private(set) var status: Status = .off
    @Published private(set) var days: Int
    @Published private(set) var lastBackup: Date?
    @Published private(set) var enabled: Bool
    private var target: Target
    private var mayRequest = false
    private let client: any BackupReminderClient
    private let defaults: UserDefaults
    private let now: () -> Date
    private var revision = 0
    private var worker: Task<Void, Never>?

    init(client: any BackupReminderClient, defaults: UserDefaults, now: @escaping () -> Date = Date.init) {
        self.client = client
        self.defaults = defaults
        self.now = now
        let interval = defaults.integer(forKey: Key.interval)
        days = BackupReminderSchedulePolicy.intervals.contains(interval) ? interval : 14
        let timestamp = defaults.double(forKey: Key.last)
        lastBackup = timestamp.isFinite && timestamp > 0 ? Date(timeIntervalSince1970: timestamp) : nil
        enabled = defaults.bool(forKey: Key.enabled)
        target = (defaults.object(forKey: Key.deadline) as? Date).map(Target.fixed) ?? .inherited
        if enabled { status = .checking }
    }

    func setEnabled(_ requested: Bool) {
        if !requested {
            stop(.off)
            revision += 1
            return
        }
        enabled = true
        mayRequest = true
        target = .recalculate
        reconcile()
    }

    func schedule(lastBackupAt: Date?, intervalDays: Int) async -> Bool {
        guard BackupReminderSchedulePolicy.intervals.contains(intervalDays) else { return false }
        days = intervalDays
        lastBackup = lastBackupAt
        defaults.set(lastBackupAt?.timeIntervalSince1970, forKey: Key.last)
        enabled = true
        target = .recalculate
        reconcile()
        let pass = revision
        await waitUntilIdle()
        guard pass == revision, case .scheduled = status else { return false }
        return true
    }

    func setInterval(_ value: Int) {
        guard enabled, BackupReminderSchedulePolicy.intervals.contains(value), days != value else { return }
        days = value
        target = .recalculate
        reconcile()
    }

    func manualBackupCreated() {
        lastBackup = now()
        defaults.set(lastBackup?.timeIntervalSince1970, forKey: Key.last)
        guard enabled else { return }
        target = .recalculate
        reconcile()
    }

    func remindTomorrow() {
        guard enabled, let date = BackupReminderSchedulePolicy.tomorrow(from: now()) else { return }
        target = .fixed(date)
        reconcile()
    }

    public func refresh() {
        guard enabled || status == .denied else { return }
        reconcile()
    }

    func waitUntilIdle() async { await worker?.value }

    private func reconcile() {
        revision += 1
        if enabled { status = .checking }
        guard worker == nil else { return }
        worker = Task {
            while true {
                let pass = revision
                await apply(pass)
                if revision == pass { break }
            }
            worker = nil
        }
    }

    private func apply(_ pass: Int) async {
        guard enabled else {
            // A superseded add may have finished after cancellation.
            client.clearBackup()
            if status == .denied, await client.access() == .allowed, revision == pass { status = .off }
            return
        }
        var access = await client.access()
        guard pass == revision else { return }
        if access == .undecided && mayRequest {
            mayRequest = false
            try? await client.requestAccess()
            access = await client.access()
        }
        guard pass == revision else { return }
        mayRequest = false
        guard access == .allowed else { stop(access == .denied ? .denied : .failed); return }

        let pending = await client.pendingBackup()
        guard pass == revision else { return }
        let current = now()
        var date: Date
        switch target {
        case .fixed(let saved):
            date = saved
        case .inherited:
            // Old versions only saved the switch. Adopt an existing request, or
            // reconstruct a future deadline. A missing past request may have fired.
            let original = lastBackup.flatMap { last -> Date? in
                guard last <= current else { return nil }
                return Calendar.current.date(byAdding: .day, value: days, to: last)
            }
            date = pending?.date ?? original.map(BackupReminderSchedulePolicy.triggerDate) ?? current
        case .recalculate:
            guard let next = BackupReminderSchedulePolicy.nextReminderDate(
                lastBackupAt: lastBackup, intervalDays: days, now: current
            ) else { stop(.failed); return }
            date = BackupReminderSchedulePolicy.triggerDate(next)
        }

        // A clock correction can put even a previously confirmed request beyond a full cycle.
        if let limit = Calendar.current.date(byAdding: .day, value: days, to: current),
           date > limit.addingTimeInterval(60),
           let next = BackupReminderSchedulePolicy.nextReminderDate(lastBackupAt: lastBackup, intervalDays: days, now: current) {
            date = BackupReminderSchedulePolicy.triggerDate(next)
        }
        if date <= current {
            if pending != nil { client.clearBackup() }
            commit(date, status: .due)
            return
        }

        let request = BackupNotice(date: date)
        if pending != request {
            do { try await client.replaceBackup(request) }
            catch {
                if pass == revision { stop(.failed) }
                return
            }
            guard pass == revision else { return }
            let actual = await client.pendingBackup()
            guard pass == revision else { return }
            guard actual == request else { stop(.failed); return }
        }
        client.clearDeliveredBackup()
        commit(date, status: .scheduled(date))
    }

    private func commit(_ date: Date, status: Status) {
        target = .fixed(date)
        defaults.set(date, forKey: Key.deadline)
        defaults.set(days, forKey: Key.interval)
        defaults.set(true, forKey: Key.enabled)
        self.status = status
    }

    private func stop(_ reason: Status) {
        enabled = false
        mayRequest = false
        status = reason
        defaults.set(false, forKey: Key.enabled)
        defaults.removeObject(forKey: Key.deadline)
        client.clearBackup()
        client.clearDeliveredBackup()
    }
}
