import Foundation
import NumiCore

struct SavingsGoalDraft {
    let currencyCode: String
    private let previousManual: Money
    var total: String
    var manual: String
    var date: Date
    var accountID: UUID?

    init(target: SavingsTarget?, currencyCode: String) {
        self.currencyCode = currencyCode
        // Never silently reinterpret an old amount in a different ledger currency.
        if let amount = target?.amount, amount.currencyCode == currencyCode, amount.minorUnits > 0 {
            total = AccountDraft.decimalText(for: amount)
        } else {
            total = ""
        }
        if let saved = target?.manual, saved.currencyCode == currencyCode, saved.minorUnits >= 0 {
            previousManual = saved
        } else {
            previousManual = .zero(currencyCode: currencyCode)
        }
        manual = previousManual.minorUnits > 0 ? AccountDraft.decimalText(for: previousManual) : ""
        date = target?.deadline ?? Date()
        accountID = target?.accountID
    }

    func eligibleAccounts(_ accounts: [Account]) -> [Account] {
        accounts.filter { !$0.isHidden && $0.balance.currencyCode == currencyCode }
    }

    private func parse(_ input: String) -> Money? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.contains(where: \.isNumber), !text.hasPrefix("-") else { return nil }
        return try? Money(decimalString: text, currencyCode: currencyCode)
    }

    private var saved: Money? {
        manual.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .zero(currencyCode: currencyCode) : parse(manual)
    }

    enum Issue: String, Error {
        case amount = "goal.invalidAmount"
        case manual = "goal.invalidSaved"
        case account = "goal.missingAccount"
        case range = "goal.outOfRange"
    }

    func validated(accounts: [Account]) -> Result<SavingsTarget, Issue> {
        guard let amount = parse(total), amount.minorUnits > 0 else { return .failure(.amount) }
        let manualAmount = saved
        if let accountID {
            guard let account = eligibleAccounts(accounts).first(where: { $0.id == accountID }) else {
                return .failure(.account)
            }
            guard (try? amount.subtracting(account.balance)) != nil else { return .failure(.range) }
        } else if manualAmount == nil {
            return .failure(.manual)
        }
        // Keep the last usable manual value when switching to balance tracking.
        return .success(SavingsTarget(amount: amount, deadline: date, accountID: accountID, manual: manualAmount ?? previousManual))
    }
}
