import Foundation
import UserNotifications

enum PlanNotificationAccess: Equatable {
    case unknown, undecided, denied, allowed
}

@MainActor
enum ReminderClients {
    static let shared: any PlanNotificationClient & BackupReminderClient = {
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        if let id = env["NUMI_UI_TEST_STORE_ID"], !id.isEmpty {
            let access: PlanNotificationAccess = switch UserDefaults.standard.string(forKey: "numi.test.notifications") {
            case "denied": .denied
            case "undecided": .undecided
            default: .allowed
            }
            return IsolatedPlanNotifications(permission: access)
        }
        #endif
        return SystemPlanNotifications()
    }()
}

@MainActor
protocol NotificationAuthorization: AnyObject {
    func access() async -> PlanNotificationAccess
    func requestAccess() async throws
}

@MainActor
protocol PlanNotificationClient: NotificationAuthorization {
    func pending() async -> [PlanReminderID: PlanReminder]
    func delivered() async -> [PlanReminderID: Bool]
    func removePending(_ ids: Set<PlanReminderID>)
    func removeDelivered(_ ids: Set<PlanReminderID>)
    func add(_ request: PlanReminder) async throws
}

@MainActor
final class SystemPlanNotifications: PlanNotificationClient {
    private var center: UNUserNotificationCenter { .current() }
    private let anonymousKey = "numi.plan.anonymous"

    func access() async -> PlanNotificationAccess {
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: .allowed
        case .denied: .denied
        case .notDetermined: .undecided
        @unknown default: .unknown
        }
    }

    func requestAccess() async throws {
        _ = try await center.requestAuthorization(options: [.alert, .sound])
    }

    func pending() async -> [PlanReminderID: PlanReminder] {
        var result: [PlanReminderID: PlanReminder] = [:]
        for request in await center.pendingNotificationRequests() {
            guard let id = PlanReminderID(request.identifier) else { continue }
            let fire = (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() ?? .distantPast
            result[id] = PlanReminder(id: id, fire: fire, title: request.content.title, body: request.content.body,
                                      anonymous: request.content.userInfo[anonymousKey] as? Bool == true)
        }
        return result
    }

    /// Values indicate that a banner is safe to keep when details are hidden.
    func delivered() async -> [PlanReminderID: Bool] {
        var result: [PlanReminderID: Bool] = [:]
        for item in await center.deliveredNotifications() {
            guard let id = PlanReminderID(item.request.identifier) else { continue }
            let anonymous = item.request.content.userInfo[anonymousKey] as? Bool == true
            result[id] = (result[id] ?? true) && anonymous
        }
        return result
    }

    func removePending(_ ids: Set<PlanReminderID>) {
        guard !ids.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: ids.map(\.identifier))
    }

    func removeDelivered(_ ids: Set<PlanReminderID>) {
        guard !ids.isEmpty else { return }
        center.removeDeliveredNotifications(withIdentifiers: ids.map(\.identifier))
    }

    func add(_ request: PlanReminder) async throws {
        let content = UNMutableNotificationContent()
        content.title = request.title
        content.body = request.body
        content.userInfo = [anonymousKey: request.anonymous]
        content.sound = .default
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: request.fire)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        try await center.add(UNNotificationRequest(identifier: request.id.identifier, content: content, trigger: trigger))
    }
}

#if DEBUG
/// UI test stores never request device permissions or touch real notifications.
@MainActor
final class IsolatedPlanNotifications: PlanNotificationClient {
    private var permission: PlanNotificationAccess
    private var requests: [PlanReminderID: PlanReminder] = [:]

    init(permission: PlanNotificationAccess) { self.permission = permission }
    func access() async -> PlanNotificationAccess { permission }
    func requestAccess() async throws {
        if permission == .undecided { permission = .allowed }
    }
    func pending() async -> [PlanReminderID: PlanReminder] { requests }
    func delivered() async -> [PlanReminderID: Bool] { [:] }
    func removePending(_ ids: Set<PlanReminderID>) { for id in ids { requests[id] = nil } }
    func removeDelivered(_ ids: Set<PlanReminderID>) {}
    func add(_ request: PlanReminder) async throws { requests[request.id] = request }
}
#endif
