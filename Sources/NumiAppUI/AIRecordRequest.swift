import Foundation
import NumiCore

/// The selected provider is the only permitted recipient for an in-app entry.
public struct AIRecordService: Equatable {
    public let provider: TransactionAIProvider
    private let key: String

    public init?(defaults: UserDefaults = .standard) {
        guard let provider = TransactionAIProvider(rawValue: defaults.string(forKey: "app.ai.provider") ?? "claude"),
              let key = defaults.string(forKey: "app.ai.\(provider.rawValue)APIKey")?.trimmingCharacters(in: .whitespacesAndNewlines),
              !key.isEmpty else { return nil }
        self.provider = provider
        self.key = key
    }

    public var displayName: String {
        NumiLocalized.string("setting.ai.provider." + provider.rawValue)
    }

    public var parser: TransactionLLMService {
        switch provider {
        case .claude: ClaudeTransactionParser(apiKey: key)
        case .qwen: QwenTransactionParser(apiKey: key)
        case .deepSeek: DeepSeekTransactionParser(apiKey: key)
        }
    }
}

public struct AIRecordRequest {
    public let text: String
    public let service: AIRecordService
    public let context: AIRecordContext

    public init(text: String, service: AIRecordService, context: AIRecordContext) {
        self.text = text
        self.service = service
        self.context = context
    }

    public enum Failure: Error { case serviceChanged }

    @MainActor
    public func execute(using parser: TransactionLLMService, currentService: () -> AIRecordService?,
                        currentContext: () -> AIRecordContext?, permitted: () -> Bool) async throws -> TransactionDraft {
        func validate() throws {
            try Task.checkCancellation()
            guard permitted() else { throw CancellationError() }
            guard currentService() == service else { throw Failure.serviceChanged }
            guard currentContext() == context else { throw AIRecordContext.Failure.changed }
        }
        try validate()
        let parsed = try await parser.parseTransaction(text, categories: context.categories.localizedCategoryNames(),
                                                       accounts: context.accounts.localizedAccountNames())
        try validate()
        return try context.draft(for: parsed)
    }

    public static func feedback(for error: Error) -> String {
        switch error {
        case let error as AIRecordContext.Failure: error.message
        case Failure.serviceChanged: NumiLocalized.string("ai.review.serviceChanged")
        case LLMError.httpError(401), LLMError.httpError(403): NumiLocalized.string("ai.review.key")
        case LLMError.httpError(429): NumiLocalized.string("ai.review.limit")
        case LLMError.httpError, is URLError: NumiLocalized.string("ai.review.connection")
        default: NumiLocalized.string("ai.review.invalid")
        }
    }
}
