import Foundation
import NumiCore

public extension TransactionService {
    struct TemplateChoice: Identifiable, Sendable {
        public let id: UUID
        public let name: String
        public let ledger: String
        public let fixed: Bool
    }

    // Shortcuts can cache display representations. Never include balances, notes or prices.
    func templateChoices(locked: Bool) -> [TemplateChoice] {
        guard !locked, currentLedger != nil, let store else { return [] }
        let ledgers = Dictionary(store.ledgers.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let available = QuickTemplate.Availability(categories: store.categories, accounts: store.accounts)
        let templates = savedTemplates
        let groups = Dictionary(grouping: templates, by: \.id)
        return templates.compactMap { template in
            guard groups[template.id]?.count == 1,
                  let ledger = ledgers[template.record.ledgerID], available.canUse(template, in: ledger) else { return nil }
            return TemplateChoice(id: template.id, name: template.name, ledger: ledger.localizedDisplayName, fixed: template.fixed)
        }
    }

    /// Use the template's original ledger. Capture its live references before either
    /// system prompt, then resolve them again before committing in the app process.
    func recordTemplate(id: UUID, locked: () -> Bool, hideAmounts: () -> Bool,
                        ask: () async throws -> String, confirm: (String) async throws -> Void) async throws -> String {
        let lockedMessage = NumiLocalized.string("shortcut.locked")
        let changed = NumiLocalized.string("shortcut.templateChanged")
        let repeated = NumiLocalized.string("shortcut.repeated")
        try Task.checkCancellation()
        guard !locked() else { return lockedMessage }
        guard let store, let selection = currentLedger, let initial = templateSnapshot(id) else { return changed }
        let amount: Money
        if initial.template.fixed {
            amount = initial.template.record.amount
        } else {
            let input = try await ask()
            try Task.checkCancellation()
            guard !locked() else { return lockedMessage }
            guard currentLedger == selection, templateSnapshot(id) == initial else { return changed }
            guard let value = try? Money(decimalString: input.folding(options: .widthInsensitive, locale: nil),
                                         currencyCode: initial.ledger.currencyCode), value.minorUnits > 0 else {
                return NumiLocalized.string("shortcut.invalid")
            }
            amount = value
        }
        let row = initial.template.record
        let tx = Transaction(type: row.type, amount: amount, occurredAt: Date(), categoryID: row.categoryID,
                             accountID: initial.source.id, targetAccountID: row.targetAccountID,
                             ledgerID: initial.ledger.id, note: row.note)
        func recentMatch() throws -> Bool {
            try store.paymentCandidates(for: tx).contains {
                $0.id != row.id && $0.type == tx.type && $0.amount == amount &&
                $0.accountID == tx.accountID && $0.targetAccountID == tx.targetAccountID &&
                $0.categoryID == tx.categoryID && $0.note == tx.note &&
                abs($0.occurredAt.timeIntervalSince(tx.occurredAt)) < 60
            }
        }
        if try recentMatch() { return repeated }
        try await confirm(initial.prompt(amount: amount, hidden: hideAmounts()))
        try Task.checkCancellation()
        guard !locked() else { return lockedMessage }
        guard currentLedger == selection, templateSnapshot(id) == initial else { return changed }
        if try recentMatch() { return repeated }
        try store.createTransaction(type: tx.type, amount: tx.amount, categoryID: tx.categoryID,
                                    accountID: initial.source.id, targetAccountID: tx.targetAccountID,
                                    ledgerID: tx.ledgerID, note: tx.note, occurredAt: tx.occurredAt)
        return NumiLocalized.string("shortcut.saved", initial.kind)
    }

    private var savedTemplates: [QuickTemplate] {
        QuickTemplate.decode(defaults.string(forKey: QuickTemplate.storageKey) ?? "")
    }

    private func templateSnapshot(_ id: UUID) -> TemplateSnapshot? {
        let matches = savedTemplates.filter { $0.id == id }
        guard matches.count == 1, let template = matches.first, let store,
              let ledger = store.ledgers.first(where: { $0.id == template.record.ledgerID }) else { return nil }
        return TemplateSnapshot(template: template, ledger: ledger, categories: store.categories, accounts: store.accounts)
    }
}

private struct TemplateSnapshot: Equatable {
    let template: QuickTemplate
    let ledger: Ledger
    let source: Account
    let target: Account?
    let category: NumiCore.Category?

    init?(template: QuickTemplate, ledger: Ledger, categories: [NumiCore.Category], accounts: [Account]) {
        let row = template.record
        guard QuickTemplate.Availability(categories: categories, accounts: accounts).canUse(template, in: ledger),
              let account = accounts.first(where: { $0.id == row.accountID }) else { return nil }
        self.template = template
        self.ledger = ledger
        source = account
        target = accounts.first { $0.id == row.targetAccountID }
        category = categories.first { $0.id == row.categoryID }
    }

    var kind: String { NumiLocalized.string("shortcut." + template.record.type.rawValue) }

    func prompt(amount: Money, hidden: Bool) -> String {
        let accounts = source.localizedDisplayName + (target.map { " → " + $0.localizedDisplayName } ?? "")
        let details = [ledger.localizedDisplayName, kind, category?.localizedDisplayName, accounts,
                       hidden ? nil : amount.formatted(), hidden ? nil : template.record.note]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        return NumiLocalized.string("shortcut.confirm", details)
    }
}
