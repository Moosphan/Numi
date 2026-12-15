import XCTest
@testable import NumiCore

final class AutomaticBackupStoreTests: XCTestCase {
    private let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: dir.path) { try FileManager.default.removeItem(at: dir) }
    }

    func testScheduleRequiresExplicitIntervalAndOnlyRunsWhenDue() {
        for days in [0, -1, 1, 31] {
            XCTAssertFalse(AutomaticBackupStore.isDue(days: days, latest: nil))
        }
        for days in [7, 14, 30] {
            XCTAssertTrue(AutomaticBackupStore.isDue(days: days, latest: nil))
            let due = Calendar.current.date(byAdding: .day, value: days, to: now)!
            XCTAssertFalse(AutomaticBackupStore.isDue(days: days, latest: now, now: due.addingTimeInterval(-1)))
            XCTAssertTrue(AutomaticBackupStore.isDue(days: days, latest: now, now: due))
        }
    }

    func testRotatesOnlyAutomaticFilesAndKeepsOriginalPasswords() throws {
        let store = AutomaticBackupStore(directory: dir)
        let manual = dir.appendingPathComponent("NumiAuto_manual.numibackup")
        let snapshot = BookkeepingSnapshot(ledgers: [Ledger(name: "Trip", currencyCode: "EUR")])
        try BackupService.shared.protect(snapshot, password: "manual", at: manual)
        for i in 0...3 {
            let copies = try store.create(snapshot, password: "secret-\(i)", now: now.addingTimeInterval(Double(i)))
            XCTAssertEqual(copies.count, min(i + 1, 3))
        }
        let copies = try store.copies()
        XCTAssertEqual(copies.map(\.date), [3, 2, 1].map { now.addingTimeInterval(Double($0)) })
        XCTAssertEqual(BackupService.shared.restoreBackup(from: copies[1].url, password: "secret-2"), .success(snapshot))
        XCTAssertEqual(BackupService.shared.restoreBackup(from: copies[1].url, password: "secret-3"), .failure(.restoreBackup))
        XCTAssertEqual(BackupService.shared.restoreBackup(from: manual, password: "manual"), .success(snapshot))
        XCTAssertTrue(try dir.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        XCTAssertThrowsError(try AutomaticBackupStore(directory: dir.appendingPathComponent("other")).remove(copies[0]))
        try store.remove(copies[0])
        XCTAssertEqual(try store.copies().count, 2)
    }

    func testFailedWriteAndInvalidDataCannotEvictLastGoodBackup() throws {
        let store = AutomaticBackupStore(directory: dir)
        let ledger = Ledger(name: "Travel", currencyCode: "USD")
        let snapshot = BookkeepingSnapshot(ledgers: [ledger])
        for _ in 0..<3 { _ = try store.create(snapshot, password: "original") }
        let copies = try store.copies()
        XCTAssertThrowsError(try store.create(snapshot, password: ""))
        XCTAssertThrowsError(try store.create(.init(ledgers: [ledger, ledger]), password: "new"))
        XCTAssertEqual(Set(try store.copies().map(\.id)), Set(copies.map(\.id)))
    }

    func testClockRollbackDoesNotPostponeBackupIndefinitely() {
        let future = now.addingTimeInterval(90 * 86400)
        XCTAssertTrue(AutomaticBackupStore.isDue(days: 7, latest: future, now: now))
    }

    func testClockRollbackDoesNotRepeatOrDisplaceTheLastCurrentCopies() throws {
        let store = AutomaticBackupStore(directory: dir)
        let snapshot = BookkeepingSnapshot(ledgers: [Ledger(name: "Everyday", currencyCode: "CNY")])
        let future = now.addingTimeInterval(90 * 86400)
        let futureCopies = try store.create(snapshot, password: "sample", now: future)
        XCTAssertTrue(try XCTUnwrap(AutomaticBackupStore.schedule(days: 7, copies: futureCopies, now: now)).isDue)
        for offset in 0...2 {
            let time = now.addingTimeInterval(Double(offset))
            let copies = try store.create(snapshot, password: "sample", now: time)
            let schedule = try XCTUnwrap(AutomaticBackupStore.schedule(days: 7, copies: copies, now: time))
            XCTAssertFalse(schedule.isDue)
            XCTAssertEqual(schedule.latest, time)
            XCTAssertEqual(copies.first?.byteCount, try Data(contentsOf: copies[0].url).count)
        }
        XCTAssertEqual(try store.copies().map(\.date), [now.addingTimeInterval(2), now.addingTimeInterval(1), now])
    }

    func testEmptyCopyCannotDelayTheNextBackupAndDeletionRecomputesSchedule() throws {
        let store = AutomaticBackupStore(directory: dir)
        let snapshot = BookkeepingSnapshot(ledgers: [Ledger(name: "Everyday", currencyCode: "CNY")])
        let base = try store.create(snapshot, password: "sample", now: now)[0]
        let later = now.addingTimeInterval(6 * 86400)
        let latest = try store.create(snapshot, password: "sample", now: later)[0]
        try Data().write(to: latest.url)
        let copies = try store.copies()
        XCTAssertEqual(copies.first?.byteCount, 0)
        XCTAssertEqual(AutomaticBackupStore.schedule(days: 7, copies: copies, now: later)?.latest, now)
        try store.remove(base)
        XCTAssertEqual(AutomaticBackupStore.schedule(days: 7, copies: try store.copies(), now: later)?.isDue, true)
        XCTAssertNil(AutomaticBackupStore.schedule(days: 0, copies: copies))
    }

    func testScheduleUsesLocalCalendarAcrossDaylightSavingTime() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let start = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 4, hour: 8)))
        let store = AutomaticBackupStore(directory: dir)
        let copies = try store.create(.init(), password: "sample", now: start)
        let result = try XCTUnwrap(AutomaticBackupStore.schedule(days: 7, copies: copies, now: start, calendar: calendar))
        XCTAssertEqual(calendar.component(.hour, from: result.next), 8)
        XCTAssertEqual(result.next.timeIntervalSince(start), 167 * 3600)
    }

    func testConfirmationNamesTheExactCopyRotatedAfterVerification() throws {
        let store = AutomaticBackupStore(directory: dir)
        let snapshot = BookkeepingSnapshot(ledgers: [Ledger(name: "Daily", currencyCode: "CNY")])
        for seconds in [0, 60, 120] {
            _ = try store.create(snapshot, password: "test", now: now.addingTimeInterval(Double(seconds)))
        }
        let before = try store.copies()
        let writing = now.addingTimeInterval(180)
        let retiring = AutomaticBackupStore.retiringCopies(from: before, now: writing)
        XCTAssertEqual(retiring.map(\.date), [now])
        let after = try store.create(snapshot, password: "test", now: writing)
        XCTAssertEqual(before.filter { !after.contains($0) }, retiring)
        let corrected = now.addingTimeInterval(90)
        XCTAssertEqual(AutomaticBackupStore.retiringCopies(from: before, now: corrected).map(\.date),
                       [now.addingTimeInterval(120)])
    }
}
