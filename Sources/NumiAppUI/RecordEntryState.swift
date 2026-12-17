import Foundation
import NumiCore

/// The form owns the draft. Opening a picker never replaces the amount or the user's note.
struct RecordEntryState {
    var type: TransactionType
    private var choices: [TransactionType: UUID] = [:]
    var input: MoneyInputState
    var accountID: UUID?
    var targetID: UUID?
    var date: Date
    var note: String

    init(_ draft: TransactionDraft? = nil, currency: String, now: Date = Date()) {
        type = draft?.type ?? .expense
        choices[type] = draft?.categoryID
        input = draft?.amount.map(MoneyInputState.init(money:)) ?? MoneyInputState(currencyCode: currency)
        accountID = draft?.accountID
        targetID = draft?.targetAccountID
        date = draft?.occurredAt ?? now
        note = draft?.note ?? ""
    }

    var categoryID: UUID? {
        get { type == .transfer ? nil : choices[type] }
        set { if type != .transfer { choices[type] = newValue } }
    }

    var amount: Money? {
        guard let money = try? input.money(), money.minorUnits > 0 else { return nil }
        return money
    }

    var hasContent: Bool {
        !note.isEmpty || input.expression != input.displayText || input.displayText.contains { $0 != "0" && $0 != "." }
    }

    func canSplit(in ledger: Ledger?) -> Bool {
        guard type == .expense, let amount, let ledger else { return false }
        return amount.currencyCode == ledger.currencyCode && amount.minorUnits >= 2
    }

    mutating func resetAfterSave(now: Date = Date(), calendar: Calendar = .current) {
        input.apply(.clear)
        note = ""
        if calendar.isDate(date, inSameDayAs: now) {
            date = now
        } else {
            // Keep a backdated day, but timestamp each new entry with the current time.
            let time = calendar.dateComponents([.hour, .minute, .second], from: now)
            if let next = calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0,
                                        second: time.second ?? 0, of: date),
               calendar.isDate(next, inSameDayAs: date) {
                date = next.addingTimeInterval(now.timeIntervalSince1970.truncatingRemainder(dividingBy: 1))
            }
        }
    }

    /// A selection from the full list occupies the last slot without changing the stored pin order.
    static func visibleCategories(_ ordered: [NumiCore.Category], selected: UUID?) -> [NumiCore.Category] {
        var visible = Array(ordered.prefix(8))
        if let selected, !visible.contains(where: { $0.id == selected }),
           let other = ordered.first(where: { $0.id == selected }) {
            visible[visible.count - 1] = other
        }
        return visible
    }
}

public struct TransactionDraft: Hashable, Identifiable {
    public let type: TransactionType
    public let categoryID: UUID?
    public let amount: Money?
    public let accountID: UUID?
    public let targetAccountID: UUID?
    public let occurredAt: Date?
    public let note: String?

    public var id: String {
        "\(type.rawValue)-\(categoryID?.uuidString ?? "transfer")"
    }

    public init(
        type: TransactionType,
        categoryID: UUID?,
        amount: Money? = nil,
        accountID: UUID? = nil,
        targetAccountID: UUID? = nil,
        occurredAt: Date? = nil,
        note: String? = nil
    ) {
        self.type = type
        self.categoryID = categoryID
        self.amount = amount
        self.accountID = accountID
        self.targetAccountID = targetAccountID
        self.occurredAt = occurredAt
        self.note = note
    }
}
