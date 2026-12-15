import XCTest
import NumiCore
@testable import NumiAppUI

@MainActor
private final class BackupQueue: BackupReminderClient {
    var permission = PlanNotificationAccess.allowed
    var requestCount = 0
    var pending: BackupNotice?
    var delivered = false
    var writes = 0
    var dropWrite = false
    var throwError = false
    var duringWrite: (() -> Void)?

    func access() async -> PlanNotificationAccess { permission }
    func requestAccess() async throws {
        requestCount += 1
        if permission == .undecided { permission = .allowed }
    }
    func pendingBackup() async -> BackupNotice? { pending }
    func replaceBackup(_ notice: BackupNotice) async throws {
        writes += 1
        let action = duringWrite
        duringWrite = nil
        action?()
        if throwError { throw CocoaError(.fileWriteUnknown) }
        if !dropWrite { pending = notice }
    }
    func clearBackup() { pending = nil }
    func clearDeliveredBackup() { delivered = false }
}

final class BackupReminderCenterTests: XCTestCase {
    private let suite = "BackupReminderTests." + UUID().uuidString
    private lazy var defaults = UserDefaults(suiteName: suite)!
    private var now = Date(timeIntervalSince1970: 1_800_000_005)

    func testReminderMessagesAreLocalized() {
        NumiAppUILocalization.registerBundle()
        for language in ["zh-Hans", "zh-Hant", "en", "ja"] {
            let locale = Locale(identifier: language)
            for label in ["latest", "none", "next", "due", "tomorrow", "retry", "authorization.failed", "schedule.failed"] {
                let key = "backup.reminder." + label
                XCTAssertNotEqual(NumiLocalized.lookup(key, locale: locale), key)
            }
        }
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    @MainActor private func makeCenter(_ queue: BackupQueue) -> BackupReminderCenter {
        BackupReminderCenter(client: queue, defaults: defaults, now: { self.now })
    }

    @MainActor func testPermissionOnlyOnExplicitEnableAndQueueReadbackRequired() async {
        let queue = BackupQueue()
        queue.permission = .undecided
        let center = makeCenter(queue)
        center.refresh()
        await center.waitUntilIdle()
        XCTAssertEqual(queue.requestCount, 0)
        queue.dropWrite = true
        center.setEnabled(true)
        await center.waitUntilIdle()
        XCTAssertEqual(queue.requestCount, 1)
        XCTAssertEqual(center.status, .failed)
        XCTAssertFalse(center.enabled)
        XCTAssertFalse(makeCenter(queue).enabled)
        queue.dropWrite = false
        center.setEnabled(true)
        await center.waitUntilIdle()
        XCTAssertEqual(center.status, .scheduled(now.addingTimeInterval(55)))
        XCTAssertTrue(makeCenter(queue).enabled)
    }

    @MainActor func testCloseDuringLateWriteWinsAndClearsDeliveredAndPending() async {
        let queue = BackupQueue()
        let center = makeCenter(queue)
        queue.delivered = true
        queue.duringWrite = { center.setEnabled(false) }
        center.setEnabled(true)
        await center.waitUntilIdle()
        XCTAssertNil(queue.pending)
        XCTAssertFalse(queue.delivered)
        XCTAssertFalse(makeCenter(queue).enabled)
        XCTAssertEqual(center.status, .off)
    }

    @MainActor func testFinalIntervalAndLatestManualBackupWinDuringWrite() async throws {
        let queue = BackupQueue()
        let center = makeCenter(queue)
        queue.duringWrite = {
            center.setInterval(7)
            center.manualBackupCreated()
            center.setInterval(30)
        }
        center.setEnabled(true)
        await center.waitUntilIdle()
        let deadline = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 30, to: now))
        XCTAssertEqual(queue.pending?.date, deadline.addingTimeInterval(55))
        XCTAssertEqual(queue.writes, 2)
        XCTAssertEqual(center.days, 30)
        let reopened = makeCenter(queue)
        XCTAssertEqual(reopened.days, 30)
        XCTAssertEqual(reopened.lastBackup, now)
        let original = queue.pending
        queue.pending = nil
        reopened.refresh()
        await reopened.waitUntilIdle()
        XCTAssertEqual(queue.pending, original)
        XCTAssertEqual(queue.writes, 3)
    }

    @MainActor func testDueDoesNotResendOnForegroundAndTomorrowDoesNotMoveLastBackup() async throws {
        let queue = BackupQueue()
        let center = makeCenter(queue)
        center.setEnabled(true)
        await center.waitUntilIdle()
        now = now.addingTimeInterval(120)
        queue.pending = nil
        queue.delivered = true
        let reopened = makeCenter(queue)
        reopened.refresh()
        await reopened.waitUntilIdle()
        XCTAssertEqual(reopened.status, .due)
        XCTAssertEqual(queue.writes, 1)
        XCTAssertTrue(queue.delivered)
        reopened.remindTomorrow()
        await reopened.waitUntilIdle()
        XCTAssertEqual(queue.pending?.date, BackupReminderSchedulePolicy.tomorrow(from: now))
        XCTAssertNil(reopened.lastBackup)
        XCTAssertFalse(queue.delivered)
        let snoozed = makeCenter(queue)
        snoozed.refresh()
        await snoozed.waitUntilIdle()
        XCTAssertEqual(queue.writes, 2)
        snoozed.manualBackupCreated()
        await snoozed.waitUntilIdle()
        XCTAssertEqual(snoozed.lastBackup, now)
        let deadline = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 14, to: now))
        XCTAssertEqual(queue.pending?.date, deadline.addingTimeInterval(55))
    }

    @MainActor func testFailedReplacementAndRevokedPermissionClearOldRequests() async {
        let queue = BackupQueue()
        let center = makeCenter(queue)
        center.manualBackupCreated()
        XCTAssertEqual(queue.writes, 0)
        center.setEnabled(true)
        await center.waitUntilIdle()
        queue.throwError = true
        center.setInterval(7)
        await center.waitUntilIdle()
        XCTAssertNil(queue.pending)
        XCTAssertEqual(center.status, .failed)
        XCTAssertFalse(makeCenter(queue).enabled)
        queue.throwError = false
        center.setEnabled(true)
        await center.waitUntilIdle()
        queue.permission = .denied
        center.refresh()
        await center.waitUntilIdle()
        XCTAssertEqual(center.status, .denied)
        XCTAssertNil(queue.pending)
        XCTAssertFalse(makeCenter(queue).enabled)
        queue.permission = .allowed
        center.refresh()
        await center.waitUntilIdle()
        XCTAssertEqual(center.status, .off)
        XCTAssertEqual(queue.requestCount, 0)
        XCTAssertNil(queue.pending)
    }

    @MainActor func testLegacyPreferenceAdoptsPendingAndNeverSendsOverdueAgain() async {
        defaults.set(true, forKey: "app.backup.reminder.enabled")
        defaults.set(7, forKey: "app.backup.reminder.intervalDays")
        let queue = BackupQueue()
        let first = now.addingTimeInterval(115)
        queue.pending = BackupNotice(date: first)
        let center = makeCenter(queue)
        center.refresh()
        await center.waitUntilIdle()
        XCTAssertEqual(center.status, .scheduled(first))
        XCTAssertEqual(center.days, 7)
        XCTAssertEqual(queue.writes, 0)
        defaults.removeObject(forKey: "app.backup.reminder.deadline")
        queue.pending = nil
        let reopened = makeCenter(queue)
        reopened.refresh()
        await reopened.waitUntilIdle()
        XCTAssertEqual(reopened.status, .due)
        XCTAssertEqual(queue.writes, 0)
    }

    @MainActor func testRollbackRepairsPersistedFutureRequestOnce() async {
        let queue = BackupQueue()
        let center = makeCenter(queue)
        let scheduled = await center.schedule(lastBackupAt: now, intervalDays: 7)
        XCTAssertTrue(scheduled)
        now = now.addingTimeInterval(-90 * 86400)
        let restarted = makeCenter(queue)
        restarted.refresh()
        await restarted.waitUntilIdle()
        XCTAssertEqual(restarted.status, .scheduled(now.addingTimeInterval(55)))
        restarted.refresh()
        await restarted.waitUntilIdle()
        XCTAssertEqual(queue.writes, 2)
    }
}
