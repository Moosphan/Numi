import XCTest
import NumiCore
@testable import NumiAppUI

private actor TestBackupCredentials: AutomaticBackupCredentials {
    private(set) var password: String?
    private(set) var saves = 0
    private var failRead = false
    private var pauseRead = false
    private var suspended: CheckedContinuation<Void, Never>?

    func save(_ password: String) {
        self.password = password
        saves += 1
    }
    func clear() { password = nil }
    func simulateFailure(_ value: Bool) { failRead = value }
    func pause() { pauseRead = true }
    func resume() {
        pauseRead = false
        suspended?.resume()
        suspended = nil
    }
    func read() async throws -> String {
        if pauseRead { await withCheckedContinuation { suspended = $0 } }
        guard !failRead, let password else { throw BackupError.encryptionFailed }
        return password
    }
}

final class AutomaticBackupControllerTests: XCTestCase {
    private let suite = "AutoBackup." + UUID().uuidString
    private lazy var defaults = UserDefaults(suiteName: suite)!
    private lazy var directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
    private let credentials = TestBackupCredentials()
    private var access = AutomaticBackupController.Access.available
    private let snapshot = BookkeepingSnapshot(ledgers: [Ledger(name: "Daily", currencyCode: "CNY")])

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: directory)
        super.tearDown()
    }

    @MainActor private func makeController() -> AutomaticBackupController {
        AutomaticBackupController(store: .init(directory: directory), keychain: credentials,
                                  defaults: defaults, preference: "days") { self.access }
    }

    @MainActor func testEditingDoesNotRecreateFilesOrCredentialsAndSurvivesRelaunch() async throws {
        let controller = makeController()
        await controller.enable(days: 7, password: "test") { snapshot }
        let original = try XCTUnwrap(controller.copies.first)
        controller.changeInterval(to: 30)
        for invalid in [0, 1, 8, 31] { controller.changeInterval(to: invalid) }
        XCTAssertEqual(controller.days, 30)
        let restored = makeController()
        XCTAssertEqual(restored.days, 30)
        XCTAssertEqual(restored.copies, [original])
        let successful = await restored.backUpNow { snapshot }
        XCTAssertTrue(successful)
        let saved = await credentials.saves
        XCTAssertEqual(saved, 1)
        XCTAssertEqual(restored.copies.count, 2)
        for copy in restored.copies {
            guard case .success(let decoded) = BackupService.shared.restoreBackup(from: copy.url, password: "test")
            else { return XCTFail("Could not read copy") }
            XCTAssertEqual(decoded.ledgers, snapshot.ledgers)
        }
        await restored.runIfDue { XCTFail("Fresh backup"); return snapshot }
        XCTAssertEqual(restored.copies.count, 2)
    }

    @MainActor func testUnavailableAccessBlocksWritesButAllowsDisableAndExistingCopies() async throws {
        let controller = makeController()
        controller.changeInterval(to: 7)
        await controller.backUpNow { XCTFail("Disabled"); return snapshot }
        XCTAssertEqual(controller.days, 0)
        await controller.enable(days: 14, password: "test") { snapshot }
        let original = try XCTUnwrap(controller.copies.first)
        for state in [AutomaticBackupController.Access.checking, .paused, .migrating] {
            access = state
            controller.changeInterval(to: 30)
            await controller.backUpNow { XCTFail("Paused"); return snapshot }
            XCTAssertEqual(controller.days, 14)
            XCTAssertEqual(controller.copies, [original])
        }
        await controller.disable()
        let remaining = await credentials.password
        XCTAssertNil(remaining)
        XCTAssertEqual(makeController().days, 0)
        XCTAssertEqual(controller.copies, [original])
    }

    @MainActor func testFailedImmediateWritePreservesScheduleAndCanRetry() async throws {
        let controller = makeController()
        await controller.enable(days: 7, password: "test") { snapshot }
        let original = try XCTUnwrap(controller.copies.first)
        await credentials.simulateFailure(true)
        let failed = await controller.backUpNow { snapshot }
        XCTAssertFalse(failed)
        XCTAssertTrue(controller.failed)
        XCTAssertEqual(controller.copies, [original])
        XCTAssertEqual(controller.days, 7)
        await credentials.simulateFailure(false)
        let retried = await controller.backUpNow { snapshot }
        XCTAssertTrue(retried)
        XCTAssertFalse(controller.failed)
        XCTAssertEqual(controller.copies.count, 2)
    }

    @MainActor func testInFlightBackupRejectsSecondWriteChangesAndDeletion() async throws {
        let controller = makeController()
        await controller.enable(days: 7, password: "test") { snapshot }
        let original = try XCTUnwrap(controller.copies.first)
        await credentials.pause()
        let exporting = expectation(description: "First write started")
        let first = Task {
            await controller.backUpNow {
                exporting.fulfill()
                return self.snapshot
            }
        }
        await fulfillment(of: [exporting], timeout: 3)
        XCTAssertTrue(controller.busy)
        controller.changeInterval(to: 30)
        controller.remove(original)
        await controller.disable()
        await controller.backUpNow { XCTFail("Duplicate write"); return snapshot }
        await controller.runIfDue { XCTFail("Concurrent foreground"); return snapshot }
        await credentials.resume()
        let result = await first.value
        XCTAssertTrue(result)
        XCTAssertEqual(controller.days, 7)
        XCTAssertEqual(controller.copies.count, 2)
        XCTAssertTrue(controller.copies.contains(original))
    }

    @MainActor func testMissingLatestFileIsRecheckedOnForegroundOnlyOnce() async throws {
        let controller = makeController()
        await controller.enable(days: 14, password: "test") { snapshot }
        let original = try XCTUnwrap(controller.copies.first)
        try FileManager.default.removeItem(at: original.url)
        await controller.runIfDue { snapshot }
        await controller.runIfDue { XCTFail("Recreated twice"); return snapshot }
        XCTAssertEqual(controller.copies.count, 1)
        XCTAssertNotEqual(controller.copies.first?.url, original.url)
    }

    @MainActor func testShorterIntervalDoesNotWriteUntilNextForeground() async throws {
        let source = AutomaticBackupStore(directory: directory)
        let past = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: -9, to: Date()))
        let old = try source.create(snapshot, password: "sample", now: past)
        await credentials.save("sample")
        defaults.set(30, forKey: "days")
        let controller = makeController()
        await controller.runIfDue { XCTFail("Not due"); return snapshot }
        controller.changeInterval(to: 7)
        XCTAssertEqual(controller.copies, old)
        await controller.runIfDue { snapshot }
        XCTAssertEqual(controller.copies.count, 2)
        XCTAssertFalse(try XCTUnwrap(AutomaticBackupStore.schedule(days: 7, copies: controller.copies)).isDue)
    }

    func testScheduleAndRotationMessagesAreLocalized() {
        NumiAppUILocalization.registerBundle()
        for language in ["zh-Hans", "zh-Hant", "en", "ja"] {
            let locale = Locale(identifier: language)
            for label in ["now", "latest", "next", "due", "migrating", "verified", "rotate.title", "rotate.setup"] {
                let key = "auto." + label
                XCTAssertNotEqual(NumiLocalized.lookup(key, locale: locale), key)
            }
            let count = NumiLocalized.format("auto.savedCount", arguments: [2, 3], locale: locale)
            XCTAssertTrue(count.contains("2") && count.contains("3"))
            let message = NumiLocalized.format("auto.rotate.message", arguments: ["Sample"], locale: locale)
            XCTAssertTrue(message.contains("Sample"))
        }
    }
}
