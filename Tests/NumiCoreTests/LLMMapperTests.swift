import XCTest
@testable import NumiCore

final class LLMMapperTests: XCTestCase {

    // MARK: - Extract JSON

    func testExtractJSONFromPlainJSON() {
        let input = #"{"type":"expense","amount":35,"category":"餐饮"}"#
        let result = LLMMapper.extractJSON(from: input)
        XCTAssertTrue(result.hasPrefix("{"))
        XCTAssertTrue(result.hasSuffix("}"))
    }

    func testExtractJSONFromMarkdownCodeBlock() {
        let input = """
        这是解析结果：
        ```json
        {"type":"expense","amount":35,"category":"餐饮"}
        ```
        """
        let result = LLMMapper.extractJSON(from: input)
        XCTAssertTrue(result.contains("\"type\""))
        XCTAssertTrue(result.contains("\"expense\""))
    }

    func testExtractJSONFromTextWithBraces() {
        let input = "根据你的输入，我提取到：{\"type\":\"income\",\"amount\":1000}"
        let result = LLMMapper.extractJSON(from: input)
        XCTAssertTrue(result.hasPrefix("{"))
        XCTAssertTrue(result.hasSuffix("}"))
    }

    func testExtractJSONReturnsOriginalIfNoBraces() {
        let input = "no json here"
        let result = LLMMapper.extractJSON(from: input)
        XCTAssertEqual(result, input)
    }

    // MARK: - Parse Date

    func testParseNilDateReturnsNow() throws {
        let before = Date()
        let result = try XCTUnwrap(LLMMapper.parseDate(nil))
        let after = Date()
        XCTAssertTrue(result >= before && result <= after)
    }

    func testParseEmptyStringReturnsNow() throws {
        let before = Date()
        let result = try XCTUnwrap(LLMMapper.parseDate(""))
        let after = Date()
        XCTAssertTrue(result >= before && result <= after)
    }

    func testLocalDayAndPromptAcrossMidnight() throws {
        let zone = TimeZone(secondsFromGMT: 8 * 3600)!
        let result = try XCTUnwrap(LLMMapper.parseDate("2026-06-20", timeZone: zone))
        XCTAssertEqual(result, LLMMapper.parseDate("2026-06-19T16:00:00.000Z"))
        XCTAssertEqual(result, LLMMapper.parseDate("2026-06-20T00:00:00+08:00"))
        let prompt = try LLMMapper.prompt(text: "meal", categories: [], accounts: [], now: result, timeZone: zone)
        XCTAssertTrue(prompt.contains("2026-06-20"))
        let west = TimeZone(secondsFromGMT: -7 * 3600)!
        XCTAssertEqual(LLMMapper.parseDate("2026-06-20", timeZone: west), LLMMapper.parseDate("2026-06-20T07:00:00Z"))
    }

    func testExplicitInvalidDateDoesNotBecomeToday() {
        XCTAssertNil(LLMMapper.parseDate("not-a-date"))
        XCTAssertNil(LLMMapper.parseDate("2026-04-31"))
        XCTAssertNil(LLMMapper.parseDate("2026-02-29T12:30:00Z"))
    }

    func testExplicitCurrencyAndOptionalTransferCategory() throws {
        let result = try LLMMapper.decode(#"{"type":"transfer","amount":1.23,"currency":"usd","category":null}"#)
        XCTAssertEqual(result.currencyCode, "USD")
        XCTAssertThrowsError(try ShortcutDraft(parsed: result, ledger: Ledger(name: "Home", currencyCode: "CNY"),
                                               categories: [], accounts: [])) { error in
            XCTAssertEqual(error as? ShortcutDraft.ValidationError, .amount)
        }
        XCTAssertEqual(result.amount, Decimal(string: "1.23"))
        XCTAssertThrowsError(try LLMMapper.decode(#"{"type":"income","amount":1,"currency":"$$$","category":"Pay"}"#))
        XCTAssertThrowsError(try LLMMapper.decode(#"{"type":"expense","amount":1,"category":" "}"#))
    }
}
