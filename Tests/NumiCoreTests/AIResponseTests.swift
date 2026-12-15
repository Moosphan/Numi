import XCTest
@testable import NumiCore

final class AIResponseTests: XCTestCase {
    func testAllProvidersRejectUnknownTypesAndInvalidAmountsAndDates() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel(); MockURLProtocol.mockResponse = nil }
        let services: [TransactionLLMService] = [
            ClaudeTransactionParser(apiKey: "test", session: session),
            QwenTransactionParser(apiKey: "test", session: session),
            DeepSeekTransactionParser(apiKey: "test", session: session)
        ]
        for invalid in [
            #"{"type":"other","amount":1,"category":"Food"}"#,
            #"{"type":"expense","amount":0,"category":"Food"}"#,
            #"{"type":"income","amount":-1,"category":"Food"}"#,
            #"{"type":"expense","amount":1,"category":"Food","date":"2026-02-29"}"#,
            #"{"type":"expense","amount":1,"category":"Food","date":"2026-01-01T25:00:00Z"}"#,
            #"{"type":"income","amount":1,"category":"Food","date":"tomorrow"}"#,
            #"[{"type":"expense","amount":1,"category":"Food"}]"#
        ] {
            let body: [String: Any] = ["content": [["text": invalid]], "choices": [["message": ["content": invalid]]]]
            MockURLProtocol.mockResponse = (try JSONSerialization.data(withJSONObject: body),
                HTTPURLResponse(url: URL(string: "https://test")!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            for service in services {
                do {
                    _ = try await service.parseTransaction("lunch", categories: ["Food"])
                    XCTFail("Accepted \(invalid) via \(type(of: service))")
                } catch is LLMError { }
            }
        }
    }
}
