import Foundation

/// 基于 Claude API 的账单解析器
public final class ClaudeTransactionParser: TransactionLLMService, @unchecked Sendable {
    private let apiKey: String
    private let session: URLSession

    public init(apiKey: String, session: URLSession = .shared) {
        self.apiKey = apiKey
        self.session = session
    }

    public func parseTransaction(_ text: String, categories: [String], accounts: [String]) async throws -> ParsedTransaction {
        let prompt = try LLMMapper.prompt(text: text, categories: categories, accounts: accounts)
        let response = try await callLLM(prompt: prompt)
        return try LLMMapper.decode(response)
    }

    private func callLLM(prompt: String) async throws -> String {
        guard let url = URL(string: "https://api.anthropic.com/v1/messages") else {
            throw LLMError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.timeoutInterval = 15

        let body: [String: Any] = [
            "model": "claude-haiku-4-5-20251001",
            "max_tokens": 256,
            "messages": [["role": "user", "content": prompt]]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw LLMError.invalidResponse
        }
        guard httpResponse.statusCode == 200 else {
            throw LLMError.httpError(httpResponse.statusCode)
        }

        let claudeResp = try JSONDecoder().decode(ClaudeResponse.self, from: data)
        guard let content = claudeResp.content.first?.text else {
            throw LLMError.emptyResponse
        }

        return content
    }
}

// MARK: - Claude Response

private struct ClaudeResponse: Decodable {
    let content: [ContentBlock]
    struct ContentBlock: Decodable {
        let text: String
    }
}

// MARK: - Errors

public enum LLMError: Error, LocalizedError {
    case invalidURL
    case invalidResponse
    case httpError(Int)
    case emptyResponse
    case invalidJSON

    public var errorDescription: String? {
        switch self {
        case .invalidURL: return NumiLocalized.string("error.ai.invalid.url")
        case .invalidResponse: return NumiLocalized.string("error.ai.invalid.response")
        case .httpError(let code): return NumiLocalized.string("error.ai.http", code)
        case .emptyResponse: return NumiLocalized.string("error.ai.empty.response")
        case .invalidJSON: return NumiLocalized.string("error.ai.invalid.json")
        }
    }
}
