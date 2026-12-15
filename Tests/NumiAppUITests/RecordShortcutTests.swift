import XCTest
import NumiCore
@testable import NumiAppUI

final class RecordShortcutTests: XCTestCase {
    private let coffee = Category(kind: .expense, name: "Café", icon: "cup", sortOrder: 2)
    private let rent = Category(kind: .expense, name: "Rent", icon: "house", sortOrder: 1)
    private let cash = Account(name: "Cash", type: .cash, balance: .zero(currencyCode: "JPY"))
    private let amount = Money(minorUnits: 500, currencyCode: "JPY")

    private func expense(_ category: NumiCore.Category, time: TimeInterval) -> NumiCore.Transaction {
        .init(type: .expense, amount: amount, occurredAt: Date(timeIntervalSince1970: time),
              categoryID: category.id, accountID: cash.id, note: "private")
    }

    func testReceiptFindsLargestChangeAndRequiresHistory() {
        let record = expense(coffee, time: 10)
        let next = expense(coffee, time: 20)
        let report = MonthlyReceipt(previous: [record], current: [record, next], categories: [coffee],
                                    currency: "JPY", history: ExchangeRateHistory())
        XCTAssertEqual(report?.after.minorUnits, 1000)
        XCTAssertEqual(report?.before.minorUnits, 500)
        XCTAssertNil(MonthlyReceipt(previous: [], current: [next], categories: [coffee], currency: "JPY", history: ExchangeRateHistory()))
    }

    func testQuickTemplateIsIndependent() throws {
        var saved = QuickTemplates()
        saved.save(expense(coffee, time: 5), name: "Flat white")
        saved.values[0].fixed = false
        let copy = try XCTUnwrap(QuickTemplates(rawValue: saved.rawValue).values.first)
        XCTAssertEqual(copy.name, "Flat white")
        let draft = try XCTUnwrap(copy.draft(categories: [coffee], accounts: [cash]))
        XCTAssertEqual(draft.amount?.minorUnits, 0)
        XCTAssertEqual(draft.note, "private")
        XCTAssertNil(copy.draft(categories: [], accounts: [cash]))
    }

    func testCopyAndRepeatUseCurrentDateAndKeepOriginalCurrency() throws {
        let record = expense(coffee, time: 10)
        for copy in [true, false] {
            let before = Date()
            let draft = try XCTUnwrap(RecordShortcut.draft(
                from: record, copyAmount: copy, categories: [coffee], accounts: [cash]
            ))
            XCTAssertEqual(draft.type, .expense)
            XCTAssertEqual(draft.accountID, cash.id)
            XCTAssertEqual(draft.categoryID, coffee.id)
            XCTAssertEqual(draft.note, copy ? "private" : nil)
            XCTAssertEqual(draft.amount, copy ? amount : .zero(currencyCode: "JPY"))
            XCTAssertTrue((before...Date()).contains(try XCTUnwrap(draft.occurredAt)))
        }
    }

    func testInvalidOrUnavailableReferencesCannotBeReused() {
        let record = expense(coffee, time: 10)
        var hidden = cash
        hidden.isHidden = true
        var category = coffee
        category.isHidden = true
        XCTAssertFalse(RecordShortcut.canReuse(record, categories: [coffee], accounts: [hidden]))
        XCTAssertFalse(RecordShortcut.canReuse(record, categories: [category], accounts: [cash]))
        XCTAssertFalse(RecordShortcut.canReuse(record, categories: [], accounts: [cash]))
        XCTAssertFalse(RecordShortcut.canReuse(record, categories: [coffee], accounts: []))
        category.isHidden = false
        category.kind = .income
        XCTAssertFalse(RecordShortcut.canReuse(record, categories: [category], accounts: [cash]))
        let zero = NumiCore.Transaction(type: .expense, amount: .zero(currencyCode: "JPY"),
                                        categoryID: coffee.id, accountID: cash.id)
        XCTAssertFalse(RecordShortcut.canReuse(zero, categories: [coffee], accounts: [cash]))
    }

    func testTransferNeedsTwoDistinctAvailableAccountsInOriginalCurrency() {
        var target = Account(name: "Card", type: .debitCard, balance: .zero(currencyCode: "JPY"))
        func transfer(_ destination: Account) -> TransactionDraft? {
            let record = NumiCore.Transaction(type: .transfer, amount: amount, accountID: cash.id,
                                               targetAccountID: destination.id)
            return RecordShortcut.draft(from: record, copyAmount: false, categories: [], accounts: [cash, destination])
        }
        XCTAssertEqual(transfer(target)?.targetAccountID, target.id)
        XCTAssertNil(transfer(cash))
        target.isHidden = true
        XCTAssertNil(transfer(target))
        target.isHidden = false
        target.balance = .zero(currencyCode: "CNY")
        XCTAssertNil(transfer(target))
    }

    func testTemplatesKeepPinOrderAndTwentyMostRecentUsableRecords() {
        let records = (0..<40).map { expense(coffee, time: Double($0)) }
        let unavailable = expense(rent, time: 50)
        var pins = RecordPins()
        for id in [records[36].id, unavailable.id, records[0].id] { pins.toggle(id) }
        let available = RecordShortcut.Availability(categories: [coffee], accounts: [cash])
        let history = [unavailable] + records
        let result = available.templates(in: history, type: .expense, pins: pins)
        XCTAssertEqual(result.pinned.map(\.id), [records[0].id, records[36].id])
        let expected = records.reversed().filter { !pins.ids.contains($0.id) }.prefix(20)
        XCTAssertEqual(result.recent.map(\.id), expected.map(\.id))
        XCTAssertTrue(available.templates(in: history, type: .income, pins: pins).recent.isEmpty)
    }

    func testCategorySearchSortAndManualPins() async throws {
        var hidden = Category(kind: .expense, name: "Cafe", icon: "cup", sortOrder: 0)
        hidden.isHidden = true
        let income = Category(kind: .income, name: "Cafe", icon: "cup", sortOrder: 0)
        let history = [expense(rent, time: 30), expense(coffee, time: 20), expense(coffee, time: 10)]
        var pins = RecordPins()
        let usage = try await RecordCategoryUsage.build(history)
        XCTAssertEqual(usage.byType[.expense]?[coffee.id]?.count, 2)
        XCTAssertEqual(usage.byType[.expense]?[coffee.id]?.latest, history[1].occurredAt)
        XCTAssertNil(usage.byType[.income])
        func result(_ order: RecordCategoryOrder, query: String = "") -> [NumiCore.Category] {
            order.categories([coffee, rent, hidden, income], type: .expense, usage: usage, pins: pins, query: query)
        }
        XCTAssertEqual(result(.standard), [rent, coffee])
        XCTAssertEqual(result(.frequent), [coffee, rent])
        XCTAssertEqual(result(.recent), [rent, coffee])
        XCTAssertEqual(result(.standard, query: " CAFE "), [coffee])
        pins.toggle(coffee.id)
        XCTAssertEqual(result(.recent), [coffee, rent])
        XCTAssertEqual(pins.rawValue, coffee.id.uuidString)
        pins = RecordPins(rawValue: pins.rawValue + ",bad," + pins.rawValue)
        pins.toggle(coffee.id)
        XCTAssertTrue(pins.ids.isEmpty)
        XCTAssertEqual(result(.recent), [rent, coffee])
    }
}
