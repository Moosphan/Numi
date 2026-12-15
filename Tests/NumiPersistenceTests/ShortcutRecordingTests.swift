import XCTest
import NumiCore
import NumiPersistence

final class ShortcutRecordingTests: XCTestCase {
    private actor Parser: TransactionLLMService {
        private(set) var calls = 0

        func parseTransaction(_ text: String, categories: [String], accounts: [String]) async throws -> ParsedTransaction {
            calls += 1
            XCTAssertFalse(categories.isEmpty)
            XCTAssertTrue(accounts.isEmpty)
            return .init(type: .expense, amount: 26, categoryName: "Dining")
        }
    }

    @MainActor private func fixture() throws -> (SwiftDataBookkeepingStore, TransactionService) {
        let store = try SwiftDataBookkeepingStore(inMemory: true)
        try store.seedDefaultsIfNeeded()
        return (store, TransactionService(store: store, storageMode: .sharedAppGroup) { nil })
    }

    @MainActor func testLocalOnlyAndPrivacy() async throws {
        let (store, service) = try fixture()
        var count = 0
        let result = try await service.recordShortcut("午餐 867", external: {
            XCTFail("Local input should not require a provider")
            return nil
        }, locked: { false }, hideAmounts: { true }) { message in
            XCTAssertFalse(message.contains("867"))
            XCTAssertTrue(store.visibleTransactions.isEmpty)
            count += 1
        }
        XCTAssertFalse(result.contains("867"))
        XCTAssertEqual(count, 1)
        XCTAssertEqual(store.visibleTransactions.first?.amount.minorUnits, 86700)
    }

    @MainActor func testExternalConsentAndSaveAreSeparate() async throws {
        for cancelAt in [1, 2, 3] {
            let (store, service) = try fixture()
            let parser = Parser()
            var prompts = 0
            do {
                _ = try await service.recordShortcut("朋友聚会花了 26", external: { ("TestProvider", parser) },
                                                     locked: { false }, hideAmounts: { false }) { prompt in
                    prompts += 1
                    let calls = await parser.calls
                    XCTAssertEqual(calls, prompts - 1)
                    XCTAssertTrue(prompt.contains(prompts == 1 ? "TestProvider" : "26"))
                    XCTAssertTrue(store.visibleTransactions.isEmpty)
                    if prompts == cancelAt { throw CancellationError() }
                }
                XCTAssertEqual(cancelAt, 3)
            } catch is CancellationError {
                XCTAssertLessThan(cancelAt, 3)
            }
            let calls = await parser.calls
            XCTAssertEqual(calls, cancelAt == 1 ? 0 : 1)
            XCTAssertEqual(store.visibleTransactions.count, cancelAt == 3 ? 1 : 0)
        }
    }

    @MainActor func testLockBeforeOrDuringConfirmationStopsRecording() async throws {
        let (store, service) = try fixture()
        var locked = false
        var prompts = 0
        for _ in 0..<2 {
            _ = try await service.recordShortcut("午餐 28", external: { nil }, locked: { locked }, hideAmounts: { false }) { _ in
                prompts += 1
                locked = true
            }
        }
        XCTAssertEqual(prompts, 1)
        XCTAssertTrue(store.visibleTransactions.isEmpty)
    }
}
