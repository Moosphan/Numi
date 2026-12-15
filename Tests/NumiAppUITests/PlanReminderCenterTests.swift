import XCTest
import NumiCore
@testable import NumiAppUI

final class PlanReminderCenterTests: XCTestCase {
    private let suite = "PlanReminderTests." + UUID().uuidString
    private lazy var defaults = UserDefaults(suiteName: suite)!
    private let due = Date().addingTimeInterval(60 * 86400)
    private let id = UUID()

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private var key: PlanReminderID { .subscription(id) }

    private func schedule(enabled: Bool = true, offset: Int = 0, details: Bool = false,
                          deleted: Bool = false) -> PlanReminderSchedule {
        let sub = Subscription(id: id, name: "Private", amount: .init(minorUnits: 3899, currencyCode: "USD"),
                               cycle: .monthly, nextBillingDate: due.addingTimeInterval(Double(offset) * 86400),
                               isEnabled: enabled)
        return PlanReminderSchedule(subscriptions: deleted ? [] : [sub], plans: [], periods: [],
                                    options: .init(showDetails: details), now: due.addingTimeInterval(-864000))
    }

    @MainActor
    func testGrantDoesNotSubscribeOtherPlansAndOptOutSurvivesRelaunch() async {
        let client = TestPlanNotifications(permission: .undecided)
        let center = PlanReminderCenter(client: client, defaults: defaults)
        center.update(schedule())
        await center.waitUntilIdle()
        XCTAssertEqual(client.authorizationCount, 0)
        XCTAssertTrue(client.requests.isEmpty)
        center.setEnabled(true, for: key)
        await center.waitUntilIdle()
        XCTAssertEqual(client.authorizationCount, 1)
        XCTAssertEqual(center.scheduled[key], schedule().requests[key]?.fire)
        client.requests.removeAll()
        let relaunched = PlanReminderCenter(client: client, defaults: defaults)
        relaunched.update(schedule())
        await relaunched.waitUntilIdle()
        XCTAssertNotNil(client.requests[key])
        relaunched.setEnabled(false, for: key)
        await relaunched.waitUntilIdle()
        let last = PlanReminderCenter(client: client, defaults: defaults)
        last.update(schedule())
        await last.waitUntilIdle()
        XCTAssertTrue(last.enabled.isEmpty)
        XCTAssertTrue(client.requests.isEmpty)
    }

    @MainActor
    func testUpgradeInheritsOnlyPendingRequestsAndCleansUpDetailedPreviews() async {
        let client = TestPlanNotifications(permission: .allowed)
        client.requests = schedule(details: true).requests
        client.banners = [key: false]
        let center = PlanReminderCenter(client: client, defaults: defaults)
        center.update(schedule())
        await center.waitUntilIdle()
        XCTAssertEqual(center.enabled, [key])
        XCTAssertTrue(client.banners.isEmpty)
        XCTAssertEqual(client.requests[key]?.anonymous, true)
        center.update(schedule(), force: true)
        await center.waitUntilIdle()
        XCTAssertEqual(client.additions, 1)
        center.setEnabled(false, for: key)
        await center.waitUntilIdle()
        client.requests = schedule(details: true).requests
        let next = PlanReminderCenter(client: client, defaults: defaults)
        next.update(schedule())
        await next.waitUntilIdle()
        XCTAssertTrue(client.requests.isEmpty)
    }

    @MainActor
    func testPauseResumeSkipAndDelete() async {
        let client = TestPlanNotifications(permission: .allowed)
        let center = PlanReminderCenter(client: client, defaults: defaults)
        center.update(schedule())
        center.setEnabled(true, for: key)
        await center.waitUntilIdle()
        center.update(schedule(enabled: false))
        await center.waitUntilIdle()
        XCTAssertTrue(client.requests.isEmpty)
        XCTAssertTrue(center.enabled.contains(key))
        center.update(schedule(offset: 30))
        await center.waitUntilIdle()
        XCTAssertEqual(client.requests, schedule(offset: 30).requests)
        center.update(schedule(deleted: true))
        await center.waitUntilIdle()
        XCTAssertTrue(center.enabled.isEmpty)
        XCTAssertTrue(client.requests.isEmpty)
    }

    @MainActor
    func testRevokedPermissionOrFailedWriteNeverReportsScheduled() async {
        let client = TestPlanNotifications(permission: .denied)
        let center = PlanReminderCenter(client: client, defaults: defaults)
        center.update(schedule())
        center.setEnabled(true, for: key)
        await center.waitUntilIdle()
        XCTAssertTrue(center.enabled.isEmpty)
        XCTAssertTrue(center.scheduled.isEmpty)
        XCTAssertEqual(center.access, .denied)
        client.permission = .allowed
        client.onAdd = { throw CocoaError(.fileWriteUnknown) }
        center.setEnabled(true, for: key)
        await center.waitUntilIdle()
        XCTAssertTrue(center.enabled.isEmpty)
        XCTAssertTrue(center.failed.contains(key))
        client.onAdd = nil
        center.setEnabled(true, for: key)
        await center.waitUntilIdle()
        XCTAssertNotNil(center.scheduled[key])
        client.permission = .denied
        center.reconcile()
        await center.waitUntilIdle()
        XCTAssertTrue(client.requests.isEmpty)
        XCTAssertTrue(center.scheduled.isEmpty)
        XCTAssertTrue(center.enabled.contains(key))
        client.permission = .allowed
        center.reconcile()
        await center.waitUntilIdle()
        XCTAssertNotNil(center.scheduled[key])
    }

    @MainActor
    func testReadFailureProtectsPreviewsWithoutErasingChoices() async {
        let client = TestPlanNotifications(permission: .allowed)
        let center = PlanReminderCenter(client: client, defaults: defaults)
        center.update(schedule(details: true))
        center.setEnabled(true, for: key)
        await center.waitUntilIdle()
        XCTAssertEqual(client.requests[key]?.anonymous, false)
        client.banners = [key: false]
        center.plansUnavailable(protectPreviews: true)
        await center.waitUntilIdle()
        XCTAssertTrue(client.requests.isEmpty)
        XCTAssertTrue(client.banners.isEmpty)
        XCTAssertTrue(center.scheduled.isEmpty)
        XCTAssertTrue(center.enabled.contains(key))
        center.update(schedule())
        await center.waitUntilIdle()
        XCTAssertEqual(client.requests[key]?.anonymous, true)
    }

    @MainActor
    func testLateCompletionCannotReenableCancelledRequestOrUndoPrivacy() async {
        let client = TestPlanNotifications(permission: .allowed)
        let center = PlanReminderCenter(client: client, defaults: defaults)
        center.update(schedule(details: true))
        client.onAdd = {
            client.onAdd = nil
            center.setEnabled(false, for: self.key)
        }
        center.setEnabled(true, for: key)
        await center.waitUntilIdle()
        XCTAssertTrue(client.requests.isEmpty)
        XCTAssertTrue(center.enabled.isEmpty)
        client.onAdd = {
            client.onAdd = nil
            center.update(self.schedule())
        }
        center.setEnabled(true, for: key)
        await center.waitUntilIdle()
        XCTAssertEqual(client.requests[key]?.anonymous, true)
        XCTAssertEqual(center.scheduled[key], schedule().requests[key]?.fire)
    }
}

@MainActor
private final class TestPlanNotifications: PlanNotificationClient {
    var permission: PlanNotificationAccess
    var requests: [PlanReminderID: PlanReminder] = [:]
    var banners: [PlanReminderID: Bool] = [:]
    var authorizationCount = 0
    var additions = 0
    var onAdd: (() throws -> Void)?

    init(permission: PlanNotificationAccess) { self.permission = permission }
    func access() async -> PlanNotificationAccess { permission }
    func requestAccess() async throws {
        authorizationCount += 1
        if permission == .undecided { permission = .allowed }
    }
    func pending() async -> [PlanReminderID: PlanReminder] { requests }
    func delivered() async -> [PlanReminderID: Bool] { banners }
    func removePending(_ ids: Set<PlanReminderID>) { for id in ids { requests[id] = nil } }
    func removeDelivered(_ ids: Set<PlanReminderID>) { for id in ids { banners[id] = nil } }
    func add(_ request: PlanReminder) async throws {
        additions += 1
        try onAdd?()
        requests[request.id] = request
    }
}
