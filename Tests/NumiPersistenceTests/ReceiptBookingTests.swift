import XCTest
import NumiCore
import NumiPersistence

final class ReceiptBookingTests: XCTestCase {
    @MainActor private final class Fixture {
        let store: SwiftDataBookkeepingStore
        let ledger: Ledger
        var selection: UUID?
        var locked = false
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let suite = UUID().uuidString
        let defaults: UserDefaults
        let date: Date
        lazy var service = ReceiptBookingService(store: store, folder: folder, defaults: defaults,
                                                selection: { [unowned self] in selection },
                                                locked: { [unowned self] in locked })
        init(_ mode: ReceiptSaveMode = .confirm) throws {
            defaults = UserDefaults(suiteName: suite)!
            store = try SwiftDataBookkeepingStore(inMemory: true)
            try store.seedDefaultsIfNeeded()
            ledger = try XCTUnwrap(store.ledgers.first)
            selection = ledger.id
            date = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 9, minute: 15))!
            if mode != .confirm { defaults.set(mode.rawValue, forKey: ReceiptSaveMode.key(ledger.id)) }
        }
        deinit {
            try? FileManager.default.removeItem(at: folder)
            UserDefaults.standard.removePersistentDomain(forName: suite)
        }
        func scan(_ key: String = "a", confident: Bool = true, extra: [String] = []) -> ReceiptScan {
            ReceiptScan(lines: ["微信支付", "支付成功", "商户名称：北门咖啡", "实际支付 ¥28.00",
                                "付款方式：招商银行储蓄卡(5678)", "支付时间 2026-12-18 09:15:00"] + extra,
                        confident: confident, fingerprint: Data(key.utf8))
        }
        func run(_ scan: ReceiptScan) async throws -> ReceiptBookingService.Outcome {
            try await service.process(scan, session: service.session(), now: date) { _,_,_ in XCTFail("Unexpected prompt") }
        }
        var balance: Int64 { store.accounts.first { $0.type == .debitCard }!.balance.minorUnits }
    }

    @MainActor func testSmartSaveReplayUndoAndPrivacy() async throws {
        let f = try Fixture(.smart)
        let scan = f.scan()
        let first = try await f.run(scan)
        XCTAssertEqual(first, .saved)
        let repeatRun = try await f.run(scan)
        XCTAssertEqual(repeatRun, .replay)
        XCTAssertEqual(f.balance, -2800)
        let entry = try XCTUnwrap(f.service.entries(now: f.date).first)
        XCTAssertEqual(entry.reason, .saved)
        let json = try String(contentsOf: f.folder.appending(path: entry.id.uuidString))
        XCTAssertFalse(json.contains("咖啡"))
        XCTAssertFalse(json.contains("5678"))
        try f.service.remove(entry, expected: f.store.visibleTransactions.first)
        XCTAssertEqual(f.balance, 0)
        let replay = try await f.run(scan)
        XCTAssertEqual(replay, .replay)
        XCTAssertTrue(f.store.visibleTransactions.isEmpty)
    }

    @MainActor func testConfirmationRaceStagesOtherImageOnlyAndAllowsSecondExpense() async throws {
        let f = try Fixture()
        let session = try f.service.session()
        XCTAssertEqual(session.mode, .confirm)
        let outcome = try await f.service.process(f.scan(), session: session, now: f.date) { _,_,_ in
            let other = try await f.service.process(f.scan("b"), session: session, now: f.date) { _,_,_ in }
            XCTAssertEqual(other, .saved)
        }
        XCTAssertEqual(outcome, .pending)
        XCTAssertEqual(f.balance, -2800)
        let entry = try XCTUnwrap(f.service.entries(now: f.date).first { $0.reason == .duplicate })
        let original = try XCTUnwrap(f.store.visibleTransactions.first)
        let second = Transaction(id: entry.id, type: .expense, amount: original.amount, occurredAt: f.date,
                                 categoryID: original.categoryID, accountID: original.accountID,
                                 ledgerID: f.ledger.id, note: "Second cup")
        try f.service.accept(entry, transaction: second, revision: f.store.changeRevision)
        XCTAssertThrowsError(try f.service.accept(entry, transaction: second, revision: f.store.changeRevision))
        XCTAssertEqual(f.balance, -5600)
    }

    @MainActor func testRechecksModeLedgerLockAndAccountAfterPrompt() async throws {
        for change in 0...4 {
            let f = try Fixture()
            do {
                _ = try await f.service.process(f.scan(), session: f.service.session(), now: f.date) { _,account,_ in
                    switch change {
                    case 0: f.locked = true
                    case 1: f.selection = UUID()
                    case 2: f.defaults.set("draft", forKey: ReceiptSaveMode.key(f.ledger.id))
                    case 3: try f.store.updateAccountVisibility(id: account.id, isHidden: true)
                    default: throw CancellationError()
                    }
                }
                XCTFail("Unexpected save")
            } catch is ReceiptBookingService.Failure { XCTAssertNotEqual(change, 4) }
              catch is CancellationError { XCTAssertEqual(change, 4) }
            XCTAssertEqual(f.balance, 0)
            XCTAssertFalse(FileManager.default.fileExists(atPath: f.folder.path))
        }
    }

    @MainActor func testReviewOnlyCasesAndLedgerIsolation() async throws {
        let f = try Fixture(.smart)
        let cases = [f.scan("blur", confident: false), f.scan("refund", extra: ["退款成功"]),
                     f.scan("failed", extra: ["交易失败"]), f.scan("two", extra: ["实付 19.99"])]
        for scan in cases {
            let outcome = try await f.run(scan)
            XCTAssertEqual(outcome, .pending)
        }
        _ = try f.store.createAccount(name: "other", type: .debitCard, balance: .zero(currencyCode: "CNY"))
        _ = try await f.run(f.scan("cards"))
        let entries = try f.service.entries(now: f.date)
        XCTAssertEqual(entries.count, 5)
        XCTAssertEqual(entries.filter { $0.capture == nil }.count, 3)
        XCTAssertEqual(entries.filter { $0.reason == .refund }.count, 1)
        XCTAssertTrue(f.store.visibleTransactions.isEmpty)
        f.selection = try f.store.createLedger(name: "Other", currencyCode: "CNY").id
        XCTAssertTrue(try f.service.entries(now: f.date).isEmpty)
        XCTAssertEqual(try f.service.session().mode, .confirm)
        XCTAssertThrowsError(try f.service.remove(entries[0], expected: nil))
    }

    @MainActor func testDraftModeDoesNotWriteAndDiscardsSafely() async throws {
        let f = try Fixture(.draft)
        _ = try await f.run(f.scan())
        let item = try XCTUnwrap(f.service.entries(now: f.date).first)
        XCTAssertEqual(item.reason, .draft)
        XCTAssertEqual(f.balance, 0)
        f.locked = true
        XCTAssertThrowsError(try f.service.entries(now: f.date))
        f.locked = false
        try f.service.remove(item, expected: nil)
        XCTAssertTrue(try f.service.entries(now: f.date).isEmpty)
    }

    @MainActor func testInterruptedStoreWriteAndExpiredHistoryCannotRepost() async throws {
        let f = try Fixture(.smart)
        let scan = f.scan()
        let pending = ReceiptEntry(scan: scan, ledgerID: f.ledger.id, created: f.date, reason: .draft)
        _ = try await f.run(scan)
        let file = f.folder.appending(path: pending.id.uuidString)
        // Simulate termination between committing the expense and trimming the journal.
        try JSONEncoder().encode(pending).write(to: file)
        XCTAssertEqual(try f.service.entries(now: f.date).first?.reason, .saved)
        XCTAssertTrue(try f.service.entries(now: f.date.addingTimeInterval(31 * 86400)).isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        let replay = try await f.run(scan)
        XCTAssertEqual(replay, .replay)
        XCTAssertEqual(f.balance, -2800)
    }

    @MainActor func testReplaysWhileConfirmationIsOpenOnlyDebitOnce() async throws {
        let f = try Fixture()
        let session = try f.service.session()
        let image = f.scan()
        let result = try await f.service.process(image, session: session, now: f.date) { _,_,_ in
            let nested = try await f.service.process(image, session: session, now: f.date) { _,_,_ in }
            XCTAssertEqual(nested, .saved)
        }
        XCTAssertEqual(result, .replay)
        XCTAssertEqual(f.balance, -2800)
        XCTAssertEqual(try f.service.entries(now: f.date).count, 1)
    }

    @MainActor func testReviewRefusesStaleAmountsAndChangedRecords() async throws {
        let f = try Fixture(.draft)
        _ = try await f.run(f.scan())
        let entry = try XCTUnwrap(f.service.entries(now: f.date).first)
        let account = try XCTUnwrap(f.store.accounts.first { $0.type == .debitCard })
        let category = try XCTUnwrap(f.store.categories.first { $0.kind == .expense })
        let tx = Transaction(id: entry.id, type: .expense, amount: Money(minorUnits: 2800, currencyCode: "CNY"),
                             occurredAt: f.date, categoryID: category.id, accountID: account.id,
                             ledgerID: f.ledger.id, note: "Reviewed")
        let revision = f.store.changeRevision
        try f.store.updateCategoryVisibility(id: category.id, isHidden: true)
        XCTAssertThrowsError(try f.service.accept(entry, transaction: tx, revision: revision))
        XCTAssertThrowsError(try f.service.accept(entry, transaction: tx, revision: f.store.changeRevision))
        try f.store.updateCategoryVisibility(id: category.id, isHidden: false)
        try f.service.accept(entry, transaction: tx, revision: f.store.changeRevision)
        let saved = try XCTUnwrap(f.service.entries(now: f.date).first)
        XCTAssertThrowsError(try f.service.remove(saved, expected: nil))
        XCTAssertEqual(f.balance, -2800)
    }

    func testOverlapUsesDirectionTimeAccountMerchantAndLedger() {
        let ledger = UUID(), account = UUID(), time = Date()
        let money = Money(minorUnits: 300, currencyCode: "CNY")
        func row(_ note: String, _ delta: Double, book: UUID? = nil, type: TransactionType = .expense) -> Transaction {
            Transaction(type: type, amount: money, occurredAt: time.addingTimeInterval(delta),
                        accountID: account, ledgerID: book ?? ledger, note: note)
        }
        let tx = row("Rose Cafe", 0)
        XCTAssertFalse(PaymentOverlap.possible(tx, records: [row("Rose Cafe", 1, book: UUID()),
            row("Rose Cafe", 1, type: .income), row("Pizza", 10000), row("Rose Cafe", 90000)]))
        var plan = row("Plan", -8000)
        plan.matchedPlan = UUID()
        var imported = row("ROSE CAFE", 3600)
        imported.walletDebit = UUID()
        for existing in [plan, imported, row("Bank", -100), row("Bank", 100)] {
            XCTAssertTrue(PaymentOverlap.possible(tx, records: [existing]))
        }
    }
}
