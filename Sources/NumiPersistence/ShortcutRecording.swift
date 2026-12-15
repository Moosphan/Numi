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
        do {
            request = try ShortcutRequest(text, currencyCode: ledger.currencyCode, categories: available)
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
                  external()?.name == provider.name else { return changedMessage }
            do {
                parsed = try await provider.parser.parseTransaction(text, categories: names)
                try request.checkExternalResult(parsed)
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

        try await confirm(draft.confirmation(hideAmount: hideAmounts()))
        try Task.checkCancellation()
        guard !locked() else { return lockedMessage }
        do {
            try createTransaction(confirming: draft)
            return NumiLocalized.string("shortcut.saved", draft.kindName)
        } catch is TransactionServiceError {
            return changedMessage
        } catch {
            return ShortcutRequest.feedback(for: error)
        }
    }
}
