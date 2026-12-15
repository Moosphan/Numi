import Foundation

/// 基于 DeepSeek API 的账单解析器
public final class DeepSeekTransactionParser: TransactionLLMService, @unchecked Sendable {
    private let apiKey: String
    private let session: URLSession
    private let model: String

    public init(apiKey: String, model: String = "deepseek-chat", session: URLSession = .shared) {
        self.apiKey = apiKey
        self.model = model
        self.session = session
    }

    public func parseTransaction(_ text: String, categories: [String], accounts: [String]) async throws -> ParsedTransaction {
        let prompt = try LLMMapper.prompt(text: text, categories: categories, accounts: accounts)
        let response = try await callLLM(prompt: prompt)
        return try LLMMapper.decode(response)
    }

    private func callLLM(prompt: String) async throws -> String {
        guard let url = URL(string: "https://api.deepseek.com/chat/completions") else {
            throw LLMError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 15

        let body: [String: Any] = [
            "model": model,
            "messages": [["role": "user", "content": prompt]],
            "max_tokens": 256
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw LLMError.httpError(code)
        }

        let dsResp = try JSONDecoder().decode(DeepSeekResponse.self, from: data)
        guard let content = dsResp.choices.first?.message.content else {
            throw LLMError.emptyResponse
        }

        return content
    }
}

// MARK: - DeepSeek Response

private struct DeepSeekResponse: Decodable {
    let choices: [Choice]
    struct Choice: Decodable {
        let message: Message
        struct Message: Decodable {
            let content: String
        }
    }
}
