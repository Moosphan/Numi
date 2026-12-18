import Foundation
import NumiCore

public extension TransactionService {
    typealias ExternalParser = (name: String, parser: TransactionLLMService)

    /// User cancellation must propagate out of either prompt. No network or
    /// persistence operation begins until its corresponding prompt returns.
    func recordShortcut(
        _ text: String,
        external: () -> ExternalParser?,
        locked: () -> Bool,
        hideAmounts: () -> Bool,
        confirm: (String) async throws -> Void
    ) async throws -> String {
        let lockedMessage = NumiLocalized.string("shortcut.locked")
        let changedMessage = NumiLocalized.string("shortcut.changed")
        guard !locked() else { return lockedMessage }
        guard let ledger = currentLedger else { return NumiLocalized.string("error.transaction.no.ledger") }
        let available = categories
        let request: ShortcutRequest
        let raw = defaults.data(forKey: MerchantRule.storageKey)
        let rules: [MerchantRule]
        let learningKey = MerchantRule.learningKey(ledger.id)
        let learning = defaults.bool(forKey: learningKey)
        do {
            rules = try MerchantRule.decode(raw)
            let index = MerchantIndex(rules, ledger: ledger.id)
            guard index.conflict == nil else { return changedMessage }
            request = try ShortcutRequest(text, currencyCode: ledger.currencyCode, categories: available, merchants: index)
        } catch {
            return ShortcutRequest.feedback(for: error)
        }

        let parsed: ParsedTransaction
        if let local = request.local {
            parsed = local
        } else {
            guard let provider = external() else { return NumiLocalized.string("shortcut.unknown") }
            let names = available.localizedCategoryNames()
            try await confirm(NumiLocalized.string("shortcut.external", provider.name))
            try Task.checkCancellation()
            guard !locked() else { return lockedMessage }
            guard currentLedger == ledger, availableCategoryNames() == names,
                  defaults.data(forKey: MerchantRule.storageKey) == raw,
                  external()?.name == provider.name else { return changedMessage }
            do {
                parsed = try await provider.parser.parseTransaction(text, categories: names)
                try request.checkExternalResult(parsed)
                guard external()?.name == provider.name, availableCategoryNames() == names else { return changedMessage }
            } catch {
                try Task.checkCancellation()
                return ShortcutRequest.feedback(for: error)
            }
        }
        try Task.checkCancellation()
        guard !locked() else { return lockedMessage }
        guard currentLedger == ledger else { return changedMessage }
        let draft: ShortcutDraft
        do {
            draft = try preview(parsed)
        } catch TransactionServiceError.noAccount {
            return NumiLocalized.string("shortcut.account")
        } catch {
            return ShortcutRequest.feedback(for: error)
        }

        guard defaults.data(forKey: MerchantRule.storageKey) == raw else { return changedMessage }
        // Prepare the optional rule before confirmation. A cancelled or failed transaction
        // must never train the directory, nor may a model response create a rule.
        var learned: Data?
        if learning, let merchant = request.merchant, let category = draft.categoryID,
           MerchantIndex(rules, ledger: ledger.id).rule(merchant) == nil {
            let rule = MerchantRule(ledgerID: ledger.id, name: merchant, categoryID: category)
            learned = try JSONEncoder().encode(rules + [rule])
        }
        let hidden = hideAmounts()
        var prompt = draft.confirmation(hideAmount: hidden)
        if let name = request.merchant, !hidden { prompt += " · " + name }
        if learned != nil { prompt += "\n" + NumiLocalized.string("shortcut.learn") }
        try await confirm(prompt)
        try Task.checkCancellation()
        guard !locked() else { return lockedMessage }
        do {
            guard defaults.data(forKey: MerchantRule.storageKey) == raw,
                  learned == nil || defaults.bool(forKey: learningKey) else { return changedMessage }
            try createTransaction(confirming: draft)
            if let learned { defaults.set(learned, forKey: MerchantRule.storageKey) }
            return NumiLocalized.string("shortcut.saved", draft.kindName)
        } catch is TransactionServiceError {
            return changedMessage
        } catch {
            return ShortcutRequest.feedback(for: error)
        }
    }
}
