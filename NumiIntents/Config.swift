import Foundation
import NumiCore
import NumiPersistence

enum Config {
    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: "group.com.numi.shared")
    }

    static func transactionParser() -> TransactionService.ExternalParser? {
        let claudeKey = defaults?.string(forKey: "app.ai.claudeAPIKey") ?? ""
        let qwenKey = defaults?.string(forKey: "app.ai.qwenAPIKey") ?? ""
        let deepSeekKey = defaults?.string(forKey: "app.ai.deepseekAPIKey") ?? ""
        let preferredProvider = defaults?.string(forKey: "app.ai.provider") ?? TransactionAIProvider.claude.rawValue

        switch TransactionAIProvider.resolve(
            preferredProvider: preferredProvider,
            hasClaudeKey: !claudeKey.isEmpty,
            hasQwenKey: !qwenKey.isEmpty,
            hasDeepSeekKey: !deepSeekKey.isEmpty
        ) {
        case .claude:
            return ("Claude", ClaudeTransactionParser(apiKey: claudeKey))
        case .qwen:
            return ("Qwen", QwenTransactionParser(apiKey: qwenKey))
        case .deepSeek:
            return ("DeepSeek", DeepSeekTransactionParser(apiKey: deepSeekKey))
        case nil:
            return nil
        }
    }
}
