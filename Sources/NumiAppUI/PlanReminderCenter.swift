import Combine
import Foundation
import NumiCore

public enum PlanReminderPreferences {
    public static let minute = "app.reminders.minute"
    public static let details = "app.reminders.details"
    public static let subscriptionDays = "app.subscription.reminder.daysBefore"
    public static let installmentDays = "app.installment.reminder.daysBefore"

    public static let store: UserDefaults = {
        #if DEBUG
        if let id = ProcessInfo.processInfo.environment["NUMI_UI_TEST_STORE_ID"], !id.isEmpty {
            return UserDefaults(suiteName: "Numi.UITests.Reminders." + id)!
        }
        #endif
        return .standard
    }()
}

/// One writer for both plan types. A change during an asynchronous system call
/// invalidates that pass and schedules another comparison against the actual queue.
@MainActor
public final class PlanReminderCenter: ObservableObject {
    public static let shared: PlanReminderCenter = {
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        if let id = env["NUMI_UI_TEST_STORE_ID"], !id.isEmpty {
            let access: PlanNotificationAccess = switch UserDefaults.standard.string(forKey: "numi.test.notifications") {
            case "denied": .denied
            case "undecided": .undecided
            default: .allowed
            }
            return PlanReminderCenter(client: IsolatedPlanNotifications(permission: access), defaults: PlanReminderPreferences.store)
        }
        #endif
        return PlanReminderCenter(client: SystemPlanNotifications(), defaults: PlanReminderPreferences.store)
    }()

    @Published private(set) var access = PlanNotificationAccess.unknown
    @Published private(set) var enabled: Set<PlanReminderID>
    @Published private(set) var scheduled: [PlanReminderID: Date] = [:]
    @Published private(set) var failed: Set<PlanReminderID> = []
    @Published private(set) var requesting: Set<PlanReminderID> = []
    @Published private(set) var schedule: PlanReminderSchedule?
    @Published private(set) var directory: PlanReminderDirectory?
    private let client: PlanNotificationClient
    private let defaults: UserDefaults
    private static let key = "app.reminders.enabledIDs"
    private var protectWhileUnavailable = false
    private var revision = 0
    private var worker: Task<Void, Never>?

    init(client: PlanNotificationClient, defaults: UserDefaults) {
        self.client = client
        self.defaults = defaults
        enabled = Set((defaults.stringArray(forKey: Self.key) ?? []).compactMap(PlanReminderID.init))
    }

    public func refresh(subscriptions: [NumiCore.Subscription], plans: [InstallmentPlan], periods: [InstallmentPeriod],
                        ledgers: [Ledger], locked: Bool, hideAmounts: Bool, force: Bool = false) {
        let latest = PlanReminderDirectory(ledgers: ledgers, subscriptions: subscriptions, plans: plans, periods: periods)
        if directory != latest { directory = latest }
        func int(_ key: String, fallback: Int) -> Int { defaults.object(forKey: key) as? Int ?? fallback }
        let options = PlanReminderOptions(
            subscriptionDays: int(PlanReminderPreferences.subscriptionDays, fallback: 1),
            installmentDays: int(PlanReminderPreferences.installmentDays, fallback: 1),
            minute: int(PlanReminderPreferences.minute, fallback: 540),
            showDetails: defaults.bool(forKey: PlanReminderPreferences.details), locked: locked, hideAmounts: hideAmounts)
        update(PlanReminderSchedule(subscriptions: subscriptions, plans: plans, periods: periods, options: options), force: force)
    }

    /// Stop using the previous snapshot on read failure. Never interpret this as an empty ledger.
    public func plansUnavailable(protectPreviews: Bool) {
        schedule = nil
        directory = nil
        protectWhileUnavailable = protectPreviews
        scheduled = [:]
        requesting = []
        failed = enabled
        reconcile()
    }

    func update(_ value: PlanReminderSchedule, force: Bool = false) {
        guard force || value != schedule else { return }
        schedule = value
        reconcile()
    }

    func setEnabled(_ value: Bool, for id: PlanReminderID) {
        if value {
            guard schedule?.active.contains(id) == true else { return }
            requesting.insert(id)
        } else {
            requesting.remove(id)
            enabled.remove(id)
            persist()
            scheduled[id] = nil
            client.removePending([id])
            client.removeDelivered([id])
        }
        failed.remove(id)
        reconcile()
    }

    func requestPermission() async {
        if await client.access() == .undecided { try? await client.requestAccess() }
        reconcile()
    }

    func reconcile() {
        revision += 1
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

    func waitUntilIdle() async { await worker?.value }

    private func persist() {
        let ids = enabled.map(\.identifier).sorted()
        if defaults.stringArray(forKey: Self.key) != ids { defaults.set(ids, forKey: Self.key) }
    }

    private func apply(_ pass: Int) async {
        var permission = await client.access()
        guard revision == pass else { return }
        if permission == .undecided && !requesting.isEmpty {
            try? await client.requestAccess()
            permission = await client.access()
        }
        guard revision == pass else { return }
        access = permission
        guard schedule != nil || protectWhileUnavailable else { return }
        let pending = await client.pending()
        let delivered = await client.delivered()
        guard revision == pass else { return }
        guard let schedule else {
            // Retain legacy opt-ins even if their detailed requests must be removed before the first successful read.
            if defaults.object(forKey: Self.key) == nil && !pending.isEmpty {
                enabled = Set(pending.keys)
                persist()
            }
            client.removePending(Set(pending.filter { !$0.value.anonymous }.keys))
            client.removeDelivered(Set(delivered.filter { !$0.value }.keys))
            return
        }

        // The old build stored no switches. Inherit only requests already on
        // this device, once. An empty saved list means the user turned all off.
        if defaults.object(forKey: Self.key) == nil {
            enabled = Set(pending.keys).intersection(schedule.inventory)
            persist()
        }
        enabled.formIntersection(schedule.inventory)
        requesting.formIntersection(schedule.active)
        let selected = permission == .allowed ? enabled.union(requesting) : []
        let wanted = schedule.requests.filter { selected.contains($0.key) && $0.value.fire > Date() }
        let stale = Set(pending.keys).subtracting(wanted.keys)
        let sensitive = Set(pending.compactMap { !schedule.detailsAllowed && !$0.value.anonymous ? $0.key : nil })
        client.removePending(stale.union(sensitive))
        client.removeDelivered(Set(delivered.compactMap { id, anonymous in
            !selected.contains(id) || !schedule.active.contains(id) || (!schedule.detailsAllowed && !anonymous) ? id : nil
        }))

        var errors = Set<PlanReminderID>()
        for request in wanted.values.sorted(by: { $0.fire < $1.fire }) where pending[request.id] != request {
            guard revision == pass else { return }
            do {
                try await client.add(request)
            } catch {
                client.removePending([request.id])
                errors.insert(request.id)
            }
        }
        guard revision == pass else { return }
        let actual = await client.pending()
        guard revision == pass else { return }
        let confirmed = wanted.filter { actual[$0.key] == $0.value }
        errors.formUnion(Set(wanted.keys).subtracting(confirmed.keys))
        if permission == .allowed {
            enabled.formUnion(requesting.subtracting(errors))
        } else {
            errors.formUnion(requesting)
        }
        requesting.removeAll()
        persist()
        failed = errors
        scheduled = confirmed.mapValues(\.fire)
    }
}
