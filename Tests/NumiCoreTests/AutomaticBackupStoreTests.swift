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
}
