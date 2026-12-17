import Foundation
import NumiCore
import UserNotifications

@MainActor
public enum CreditReminders {
    private static var jobs: [String: Task<Void, Never>] = [:]

    public static func refreshLoans(_ dates: [UUID: [Date]]) {
        schedule(dates, prefix: "numi.loan.", title: "settle.title", body: "loan.today")
    }

    /// Serialize replacement so a delayed add cannot resurrect a fully repaid bill.
    public static func refresh(_ dates: [UUID: [Date]]) {
        schedule(dates, prefix: "numi.credit.", title: "credit.title", body: "credit.today")
    }

    private static func schedule(_ dates: [UUID: [Date]], prefix: String, title: String, body: String) {
        #if DEBUG
        guard ProcessInfo.processInfo.environment["NUMI_UI_TEST_STORE_ID"] == nil else { return }
        #endif
        let previous = jobs[prefix]
        previous?.cancel()
        jobs[prefix] = Task {
            await previous?.value
            guard !Task.isCancelled else { return }
            let center = UNUserNotificationCenter.current()
            let requests = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(prefix) }
            guard !Task.isCancelled else { return }
            let desired = dates.flatMap { id, fires in
                fires.map { (prefix + id.uuidString + "." + String(Int($0.timeIntervalSince1970)), $0) }
            }.sorted { $0.1 < $1.1 }.prefix(12)
            let ids = Set(desired.map(\.0))
            let old = Set(requests.map(\.identifier))
            center.removePendingNotificationRequests(withIdentifiers: Array(old.subtracting(ids)))
            guard !ids.isEmpty, await ReminderClients.shared.access() == .allowed else { return }
            let content = UNMutableNotificationContent()
            content.title = NumiLocalized.string(title)
            content.body = NumiLocalized.string(body)
            content.sound = .default
            for (key, date) in desired {
                guard !Task.isCancelled else { return }
                if requests.contains(where: { $0.identifier == key && $0.content.body == content.body }) { continue }
                let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
                let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
                try? await center.add(UNNotificationRequest(identifier: key, content: content, trigger: trigger))
            }
        }
    }
}
