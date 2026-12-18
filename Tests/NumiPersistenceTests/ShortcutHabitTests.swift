import XCTest
import NumiCore
import NumiPersistence

final class ShortcutHabitTests: XCTestCase {
    @MainActor func testMerchantRulesRequireOptInAndSuccessfulConfirmation() async throws {
        let store = try SwiftDataBookkeepingStore(inMemory: true)
        try store.seedDefaultsIfNeeded()
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var ledger = try XCTUnwrap(store.ledgers.first).id
        let service = TransactionService(store: store, storageMode: .sharedAppGroup, defaults: defaults) { ledger }
        func rules() throws -> [MerchantRule] { try MerchantRule.decode(defaults.data(forKey: MerchantRule.storageKey)) }
        let phrase = "昨天用现金在北门咖啡记为餐饮 18块5"
        _ = try await service.recordShortcut(phrase, external: { nil }, locked: { false }, hideAmounts: { false }) { _ in }
        XCTAssertTrue(try rules().isEmpty)
        defaults.set(true, forKey: MerchantRule.learningKey(ledger))
        do {
            _ = try await service.recordShortcut(phrase, external: { nil }, locked: { false }, hideAmounts: { false }) { _ in
                throw CancellationError()
            }
            XCTFail()
        } catch is CancellationError {}
        XCTAssertTrue(try rules().isEmpty)
        _ = try await service.recordShortcut(phrase, external: { nil }, locked: { false }, hideAmounts: { true }) { prompt in
            XCTAssertFalse(prompt.contains("18.5"))
            XCTAssertFalse(prompt.contains("北门咖啡"))
            XCTAssertTrue(prompt.contains(NumiLocalized.string("shortcut.learn")))
        }
        var rule = try XCTUnwrap(rules().first)
        XCTAssertEqual(rule.ledgerID, ledger)
        XCTAssertEqual(rule.name, "北门咖啡")
        XCTAssertEqual(rule.categoryID, store.visibleTransactions.first?.categoryID)
        XCTAssertEqual(store.visibleTransactions.first?.amount.minorUnits, 1850)
        rule.aliases = ["北咖"]
        rule.categoryID = try XCTUnwrap(store.categories.first { $0.builtInKey == "category.default.expense.shopping" }).id
        defaults.set(try JSONEncoder().encode([rule]), forKey: MerchantRule.storageKey)
        _ = try await service.recordShortcut("北咖25", external: { XCTFail(); return nil }, locked: { false }, hideAmounts: { false }) { _ in }
        XCTAssertEqual(store.visibleTransactions.first { $0.amount.minorUnits == 2500 }?.categoryID, rule.categoryID)
        XCTAssertEqual(try rules(), [rule])
        _ = try await service.recordShortcut("北咖25", external: { nil }, locked: { false }, hideAmounts: { false }) { _ in
            defaults.removeObject(forKey: MerchantRule.storageKey)
        }
        _ = try await service.recordShortcut("北咖25", external: { nil }, locked: { false }, hideAmounts: { false }) { _ in XCTFail() }
        defaults.set(try JSONEncoder().encode([rule]), forKey: MerchantRule.storageKey)
        ledger = try store.createLedger(name: "Trip", currencyCode: "CNY").id
        _ = try await service.recordShortcut("北咖25", external: { nil }, locked: { false }, hideAmounts: { false }) { _ in XCTFail() }
        XCTAssertEqual(store.visibleTransactions.count, 3)
    }

    @MainActor func testExplicitAccountAndAmountsNeverFallBackToCash() async throws {
        let store = try SwiftDataBookkeepingStore(inMemory: true)
        try store.seedDefaultsIfNeeded()
        let service = TransactionService(store: store, storageMode: .sharedAppGroup) { nil }
        for text in ["午餐18元用微信", "用支付宝瑞幸12", "午餐 28 with missing", "午餐18元咖啡12元", "午餐十八块咖啡12元", "午餐 18美元"] {
            _ = try await service.recordShortcut(text, external: { XCTFail(text); return nil }, locked: { false },
                                                 hideAmounts: { false }) { _ in XCTFail(text) }
        }
        let wallet = try store.createAccount(name: "生活零钱", type: .wechat, balance: .zero(currencyCode: "CNY"))
        _ = try await service.recordShortcut("用微信在瑞幸花了十八块五", external: { nil }, locked: { false }, hideAmounts: { false }) { _ in }
        XCTAssertEqual(store.visibleTransactions.first?.accountID, wallet.id)
        _ = try store.createAccount(name: "工作零钱", type: .wechat, balance: .zero(currencyCode: "CNY"))
        _ = try await service.recordShortcut("用微信午餐28", external: { nil }, locked: { false }, hideAmounts: { false }) { _ in XCTFail() }
        XCTAssertEqual(store.visibleTransactions.count, 1)
    }
}
