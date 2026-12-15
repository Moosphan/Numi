import XCTest
import NumiCore
@testable import NumiAppUI

final class AIRecordRequestTests: XCTestCase {
    private struct Parser: TransactionLLMService {
        var shouldCall = true

        func parseTransaction(_ text: String, categories: [String], accounts: [String]) async throws -> ParsedTransaction {
            XCTAssertTrue(shouldCall)
            XCTAssertEqual(categories, ["Food"])
            XCTAssertEqual(accounts, ["Wallet 17"])
            XCTAssertEqual(text, "Lunch 18")
            return ParsedTransaction(type: .expense, amount: 18, categoryName: "Food")
        }
    }

    private let suite = UUID().uuidString
    private lazy var defaults = UserDefaults(suiteName: suite)!

    override func setUp() {
        super.setUp()
        defaults.set("claude", forKey: "app.ai.provider")
        defaults.set("first", forKey: "app.ai.claudeAPIKey")
        defaults.set("second", forKey: "app.ai.deepseekAPIKey")
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func request() throws -> AIRecordRequest {
        let context = AIRecordContext(ledger: Ledger(name: "Home", currencyCode: "CNY"), categories: [
            .init(kind: .expense, name: "Food", icon: "", sortOrder: 0),
            .init(kind: .expense, name: "Private", icon: "", isHidden: true, sortOrder: 1)
        ], accounts: [
            .init(name: "Wallet 17", type: .cash, balance: .zero(currencyCode: "CNY")),
            .init(name: "Hidden", type: .cash, balance: .zero(currencyCode: "CNY"), isHidden: true)
        ])
        return AIRecordRequest(text: "Lunch 18", service: try XCTUnwrap(AIRecordService(defaults: defaults)), context: context)
    }

    func testNoSilentFallbackAndKeyChangeIsDetected() throws {
        let original = try request().service
        defaults.set("   ", forKey: "app.ai.claudeAPIKey")
        XCTAssertNil(AIRecordService(defaults: defaults))
        defaults.set("changed", forKey: "app.ai.claudeAPIKey")
        XCTAssertNotEqual(original, AIRecordService(defaults: defaults))
        defaults.set("deepseek", forKey: "app.ai.provider")
        XCTAssertEqual(AIRecordService(defaults: defaults)?.provider, .deepSeek)
    }

    @MainActor
    func testNoRequestAfterConsentIfServiceChangedOrAppIsLocked() async throws {
        let entry = try request()
        defaults.set("deepseek", forKey: "app.ai.provider")
        do {
            _ = try await entry.execute(using: Parser(shouldCall: false), currentService: { AIRecordService(defaults: defaults) },
                                        currentContext: { entry.context }, permitted: { true })
            XCTFail()
        } catch AIRecordRequest.Failure.serviceChanged {}
        do {
            _ = try await entry.execute(using: Parser(shouldCall: false), currentService: { entry.service },
                                        currentContext: { entry.context }, permitted: { false })
            XCTFail()
        } catch is CancellationError {}
    }

    @MainActor
    func testRequestOnlySendsVisibleNamesAndDropsStaleResponse() async throws {
        let entry = try request()
        let draft = try await entry.execute(using: Parser(), currentService: { entry.service },
                                            currentContext: { entry.context }, permitted: { true })
        XCTAssertEqual(draft.accountID, entry.context.accounts.first?.id)
        var reads = 0
        do {
            _ = try await entry.execute(using: Parser(), currentService: { entry.service }, currentContext: {
                reads += 1
                return reads == 1 ? entry.context : nil
            }, permitted: { true })
            XCTFail()
        } catch AIRecordContext.Failure.changed {}
        XCTAssertEqual(reads, 2)
    }

    func testFailureDetailsAreNotPassedThroughAndAllMessagesAreLocalized() {
        NumiAppUILocalization.registerBundle()
        let error = NSError(domain: "private", code: 1, userInfo: [NSLocalizedDescriptionKey: "sensitive value"])
        XCTAssertFalse(AIRecordRequest.feedback(for: error).contains("sensitive"))
        XCTAssertNotEqual(AIRecordRequest.feedback(for: LLMError.httpError(401)), AIRecordRequest.feedback(for: LLMError.httpError(429)))
        for key in ["account", "transfer", "category", "amount", "currency", "changed", "choose",
                    "serviceChanged", "key", "limit", "connection", "invalid", "title", "hint", "send"] {
            let id = "ai.review." + key
            for language in ["zh-Hans", "zh-Hant", "en", "ja"] {
                XCTAssertNotEqual(NumiLocalized.lookup(id, locale: Locale(identifier: language)), id)
            }
        }
    }
}
