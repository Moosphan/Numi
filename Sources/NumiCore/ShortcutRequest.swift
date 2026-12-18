import Foundation

/// A single amount with a known category or two explicitly named accounts.
/// Only unsupported wording can fall through to an optional external parser.
public struct ShortcutRequest: Sendable {
    public enum Failure: Error { case invalidInput, currency, ambiguous, changedAmount }

    public let local: ParsedTransaction?
    public private(set) var merchant: String?
    private let amount: Decimal

    public init(_ text: String, currencyCode: String, categories: [Category],
                merchants: MerchantIndex? = nil, now: Date = Date(), calendar: Calendar = .current) throws {
        let phrase = try ShortcutPhrase(text)
        let input = phrase.text
        guard input.count <= 256,
              let match = input.wholeMatch(of: #/([^0-9\n]+?)\s*([0-9]+(?:\.[0-9]+)?)\s*([^0-9\s]*)/#),
              let money = try? Money(decimalString: String(match.2), currencyCode: currencyCode),
              money.minorUnits > 0 else { throw Failure.invalidInput }

        var label = String(match.1).trimmingCharacters(in: .whitespaces)
        guard !label.isEmpty, !label.hasSuffix("-"), !label.hasSuffix("+"), !label.hasSuffix("."),
              !label.hasSuffix("负"), !label.hasSuffix("負"), !label.hasSuffix("−") else { throw Failure.invalidInput }
        let unit = String(match.3)
        let units = ["元": "CNY", "块": "CNY", "塊": "CNY", "円": "JPY", "美元": "USD",
                     "港元": "HKD", "欧元": "EUR", "歐元": "EUR", "台幣": "TWD", "台币": "TWD"]
        if !unit.isEmpty, (units[unit] ?? unit.uppercased()) != money.currencyCode {
            throw Failure.currency
        }
        if let symbol = label.last, "$¥€£".contains(symbol) {
            let codes: [Character: [String]] = ["$": ["USD"], "¥": ["CNY", "JPY"], "€": ["EUR"], "£": ["GBP"]]
            guard codes[symbol]?.contains(money.currencyCode) == true, unit.isEmpty else { throw Failure.currency }
            label = label.dropLast().trimmingCharacters(in: .whitespaces)
        }
        amount = Decimal(money.minorUnits) / Decimal(Money.scale(for: currencyCode))
        var date = now
        if let yesterday = ["昨天", "昨日", "yesterday "].first(where: { label.hasPrefix($0) }) {
            label = label.dropFirst(yesterday.count).trimmingCharacters(in: .whitespaces)
            guard let previous = calendar.date(byAdding: .day, value: -1, to: now) else { throw Failure.invalidInput }
            date = previous
        }
        if label.hasSuffix(" for") { label.removeLast(4) }
        if let transfer = label.wholeMatch(of: #/(.+?)(?:转到|轉到|转给|轉給|转入|轉入|转|轉| to |→)(.+)/#) {
            guard phrase.account == nil else { throw Failure.invalidInput }
            local = ParsedTransaction(type: .transfer, amount: amount, categoryName: "",
                                      accountName: String(transfer.1), targetAccountName: String(transfer.2), occurredAt: date)
            return
        }
        if let transfer = label.wholeMatch(of: #/(.+?)から(.+?)(?:へ|に)/#) {
            guard phrase.account == nil else { throw Failure.invalidInput }
            local = ParsedTransaction(type: .transfer, amount: amount, categoryName: "",
                                      accountName: String(transfer.1), targetAccountName: String(transfer.2), occurredAt: date)
            return
        }

        label = ShortcutPhrase.cleaned(label)
        guard !label.isEmpty else { throw Failure.invalidInput }
        // An explicit classification applies to this entry. Never silently change an existing rule.
        if let pair = label.wholeMatch(of: #/(.{1,40}?)(?:记为|記為|归为|歸為| as |として)(.+)/#) {
            let name = pair.1.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { throw Failure.invalidInput }
            merchant = name
            label = pair.2.trimmingCharacters(in: .whitespaces)
        }
        let rule = merchants?.rule(label)
        let exact = categories.filter { $0.runtimeSearchNames.contains { $0.lowercased() == label } }
        let matches: [Category]
        if merchant == nil, let id = rule?.categoryID {
            matches = categories.filter { $0.id == id && $0.kind == .expense }
            guard !matches.isEmpty else { throw Failure.ambiguous }
            merchant = rule?.name
        } else if !exact.isEmpty {
            matches = exact
        } else if let key = Self.aliases[label] ?? ShortcutPhrase.brands[label] {
            matches = categories.filter { $0.builtInKey == key }
            if merchant == nil, ShortcutPhrase.brands[label] != nil { merchant = label }
        } else {
            guard merchant == nil else { throw Failure.ambiguous }
            guard phrase.account == nil, !label.hasPrefix("用"), !label.hasPrefix("使用") else {
                throw ShortcutDraft.ValidationError.account
            }
            local = nil
            return
        }
        guard matches.count == 1, let category = matches.first, !category.isHidden,
              merchant == nil || category.kind == .expense else { throw Failure.ambiguous }
        local = ParsedTransaction(type: category.kind == .expense ? .expense : .income,
                                  amount: amount, categoryName: category.localizedDisplayName,
                                  accountName: phrase.account, occurredAt: date, note: merchant ?? label)
    }

    public func checkExternalResult(_ parsed: ParsedTransaction) throws {
        guard amount == parsed.amount else { throw Failure.changedAmount }
    }

    private static let aliases: [String: String] = {
        var map: [String: String] = [:]
        for name in ["早餐", "早饭", "早飯", "午餐", "午饭", "午飯", "晚餐", "晚饭", "晚飯", "咖啡", "奶茶",
                     "breakfast", "lunch", "dinner", "coffee", "ランチ", "朝食", "昼食", "夕食", "コーヒー"] {
            map[name] = "category.default.expense.dining"
        }
        for name in ["地铁", "地鐵", "捷運", "公交", "打车", "打車", "taxi", "bus", "subway", "地下鉄", "電車", "タクシー"] {
            map[name] = "category.default.expense.transport"
        }
        for name in ["薪水", "薪資", "薪资", "工资", "工資", "paycheck", "給与"] {
            map[name] = "category.default.income.salary"
        }
        return map
    }()
}

public extension ShortcutDraft {
    var kindName: String {
        switch parsed.type {
        case .expense: return NumiLocalized.string("shortcut.expense")
        case .income: return NumiLocalized.string("shortcut.income")
        case .transfer: return NumiLocalized.string("shortcut.transfer")
        }
    }

    func confirmation(hideAmount: Bool) -> String {
        let date = parsed.occurredAt.formatted(.dateTime.year().month().day().locale(NumiLocalized.currentLocale))
        let accounts = targetName.map { accountName + " → " + $0 } ?? accountName
        let details = [ledgerName, date, kindName, categoryName, accounts, hideAmount ? nil : amount.formatted()]
            .compactMap { $0 }.joined(separator: " · ")
        return NumiLocalized.string("shortcut.confirm", details)
    }
}

public extension ShortcutRequest {
    /// Never display a provider error body or the original request in Siri.
    static func feedback(for error: Error) -> String {
        switch error {
        case Failure.ambiguous, ShortcutDraft.ValidationError.category:
            return NumiLocalized.string("shortcut.category")
        case ShortcutDraft.ValidationError.account:
            return NumiLocalized.string("shortcut.account")
        case Failure.invalidInput, Failure.currency, ShortcutDraft.ValidationError.amount:
            return NumiLocalized.string("shortcut.invalid")
        default:
            return NumiLocalized.string("shortcut.failed")
        }
    }
}
