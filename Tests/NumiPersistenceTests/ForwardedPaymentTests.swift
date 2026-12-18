import XCTest
import NumiCore
import NumiPersistence

final class ForwardedPaymentTests: XCTestCase {
    @MainActor private final class Fixture {
        let store: SwiftDataBookkeepingStore
        let ledger: Ledger
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let suite = UUID().uuidString
        let defaults: UserDefaults
        var locked = false
        var selection: UUID
        let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 9, minute: 15))!
        let sms = "【招商银行】您尾号1234的储蓄卡于12月18日09:15在北门咖啡消费人民币28.00元，余额189.00元。"
        let wechat = "微信支付 付款成功28元，商户：北门咖啡，支付方式：零钱"
        lazy var service = ReceiptBookingService(store: store, folder: folder, defaults: defaults,
                                                 selection: { [unowned self] in selection },
                                                 locked: { [unowned self] in locked })
        init() throws {
            defaults = UserDefaults(suiteName: suite)!
            store = try SwiftDataBookkeepingStore(inMemory: true)
            try store.seedDefaultsIfNeeded()
            ledger = try XCTUnwrap(store.ledgers.first)
            selection = ledger.id
        }
        deinit {
            try? FileManager.default.removeItem(at: folder)
            UserDefaults.standard.removePersistentDomain(forName: suite)
        }
        func mode(_ value: ForwardingMode, _ source: PaymentSource = .sms) {
            defaults.set(value.rawValue, forKey: source.key(selection))
        }
        func send(_ source: PaymentSource = .sms, body: String? = nil) async throws -> ReceiptBookingService.Forwarded {
            try await service.forward(body ?? sms, source: source, receivedAt: now, now: now)
        }
    }

    @MainActor func testDefaultOffDiagnosticAndLockDoNotCreateEntries() async throws {
        let f = try Fixture()
        f.defaults.set("smart", forKey: ReceiptSaveMode.key(f.selection))
        let off = try await f.send()
        XCTAssertEqual(off, .off)
        f.mode(.diagnose)
        for _ in 1...2 {
            let outcome = try await f.send()
            XCTAssertEqual(outcome, .diagnosed)
        }
        let rejected = try await f.send(body: f.sms + "验证码443322")
        XCTAssertEqual(rejected, .ignored)
        let data = try XCTUnwrap(f.defaults.data(forKey: PaymentSource.sms.key(f.selection) + ".diagnostics"))
        let report = ForwardingDiagnostics.read(data)
        XCTAssertEqual(report.received, 3)
        XCTAssertEqual(report.recognized, 2)
        XCTAssertEqual(report.repeated, 1)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("咖啡"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: f.folder.path))
        XCTAssertTrue(f.store.visibleTransactions.isEmpty)
        f.locked = true
        do { _ = try await f.send(); XCTFail("Lock must stop forwarding") }
        catch ReceiptBookingService.Failure.locked {}
    }

    @MainActor func testCrossSourceBankWalletAndScreenshotOnlyDebitOnce() async throws {
        let f = try Fixture()
        let card = try f.store.createAccount(name: "我的卡 1234", type: .debitCard, balance: .zero(currencyCode: "CNY"))
        _ = try f.store.createAccount(name: "零钱", type: .wechat, balance: .zero(currencyCode: "CNY"))
        f.mode(.smart)
        f.mode(.smart, .bank)
        f.mode(.smart, .wechat)
        let first = try await f.send()
        XCTAssertEqual(first, .saved)
        let bank = try await f.send(.bank)
        let wallet = try await f.send(.wechat, body: f.wechat)
        XCTAssertEqual(bank, .pending)
        XCTAssertEqual(wallet, .pending)
        let scan = ReceiptScan(lines: ["微信支付", "付款成功", "商户名称：北门咖啡", "实付28元", "付款方式：零钱",
                                       "2026-12-18 09:15:00"], confident: true, fingerprint: Data("example".utf8))
        let result = try await f.service.process(scan, session: f.service.session(), now: f.now) { _,_,_ in XCTFail() }
        XCTAssertEqual(result, .pending)
        XCTAssertEqual(f.store.visibleTransactions.count, 1)
        XCTAssertEqual(f.store.accounts.first { $0.id == card.id }?.balance.minorUnits, -2800)
        let entries = try f.service.entries(now: f.now)
        XCTAssertEqual(entries.filter { $0.reason == .duplicate }.count, 3)
        XCTAssertEqual(entries.first { $0.reason == .saved }?.source, .sms)
        for file in try FileManager.default.contentsOfDirectory(at: f.folder, includingPropertiesForKeys: nil) {
            let raw = try String(contentsOf: file)
            for token in ["招商银行", "余额", "您尾号", "189.00"] { XCTAssertFalse(raw.contains(token)) }
        }
    }

    @MainActor func testMissingOrAmbiguousCardAndDisabledSource() async throws {
        let f = try Fixture()
        f.mode(.smart)
        let missing = try await f.send()
        XCTAssertEqual(missing, .pending)
        for name in ["Bank 1234", "Card 1234"] {
            _ = try f.store.createAccount(name: name, type: .debitCard, balance: .zero(currencyCode: "CNY"))
        }
        let ambiguous = try await f.send()
        XCTAssertEqual(ambiguous, .pending)
        f.mode(.off)
        let stopped = try await f.send()
        XCTAssertEqual(stopped, .off)
        f.mode(.draft, .wechat)
        let draft = try await f.send(.wechat, body: f.wechat)
        XCTAssertEqual(draft, .pending)
        XCTAssertTrue(f.store.visibleTransactions.isEmpty)
        XCTAssertEqual(try f.service.entries(now: f.now).count, 3)
        f.selection = try f.store.createLedger(name: "Other", currencyCode: "CNY").id
        let switched = try await f.send(.wechat, body: f.wechat)
        XCTAssertEqual(switched, .off)
        XCTAssertTrue(try f.service.entries(now: f.now).isEmpty)
    }

    @MainActor func testOnlyAnExactCardSuffixMayMatch() async throws {
        let f = try Fixture()
        f.mode(.smart)
        for name in ["我的卡 1234 7890", "我的卡 01234"] {
            _ = try f.store.createAccount(name: name, type: .debitCard, balance: .zero(currencyCode: "CNY"))
            let result = try await f.send()
            XCTAssertEqual(result, .pending)
        }
        XCTAssertTrue(f.store.visibleTransactions.isEmpty)
        for file in try FileManager.default.contentsOfDirectory(at: f.folder, includingPropertiesForKeys: nil) {
            let data = try Data(contentsOf: file)
            let draft = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            XCTAssertNil(draft["lastFour"])
            XCTAssertNil((draft["capture"] as? [String: Any])?["lastFour"])
        }
    }

    @MainActor func testTimestampAndSourceBoundaries() async throws {
        let f = try Fixture()
        _ = try f.store.createAccount(name: "零钱", type: .wechat, balance: .zero(currencyCode: "CNY"))
        f.mode(.smart, .wechat)
        let noTime = try await f.service.forward(f.wechat, source: .wechat, now: f.now)
        XCTAssertEqual(noTime, .pending)
        let mismatch = try await f.send(.wechat, body: f.sms)
        XCTAssertEqual(mismatch, .ignored)
        let old = try await f.service.forward(f.wechat, source: .wechat, receivedAt: f.now.addingTimeInterval(-90000), now: f.now)
        XCTAssertEqual(old, .pending)
        let future = try await f.service.forward(f.wechat, source: .wechat, receivedAt: f.now.addingTimeInterval(60), now: f.now)
        XCTAssertEqual(future, .pending)
        let actual = try await f.send(.wechat, body: f.wechat)
        XCTAssertEqual(actual, .saved)
        XCTAssertEqual(f.store.visibleTransactions.count, 1)
    }
}
