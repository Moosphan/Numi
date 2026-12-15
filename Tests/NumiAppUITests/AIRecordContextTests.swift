import XCTest
import NumiCore
@testable import NumiAppUI

final class AIRecordContextTests: XCTestCase {
    let home = Ledger(name: "Home", currencyCode: "CNY")
    let cash = Account(name: "Cash", type: .cash, balance: .zero(currencyCode: "CNY"))
    let card = Account(name: "Card", type: .debitCard, balance: .zero(currencyCode: "CNY"))
    let usd = Account(name: "Travel", type: .creditCard, balance: .zero(currencyCode: "USD"))
    let food = NumiCore.Category(kind: .expense, name: "Food", icon: "", sortOrder: 0)

    func context(_ accounts: [Account], _ categories: [NumiCore.Category]? = nil) -> AIRecordContext {
        AIRecordContext(ledger: home, categories: categories ?? [food], accounts: accounts)
    }

    func testAccountOmissionLeavesAnExplicitChoiceWhenAmbiguous() throws {
        let parsed = ParsedTransaction(type: .expense, amount: 12, categoryName: "Food")
        XCTAssertNil(try context([card, cash]).draft(for: parsed).accountID)
        XCTAssertEqual(try context([cash, usd]).draft(for: parsed).accountID, cash.id)
        XCTAssertThrowsError(try context([usd]).draft(for: parsed))
    }

    func testForeignCurrencyAndMinorUnits() throws {
        let parsed = ParsedTransaction(type: .expense, amount: 12.25, categoryName: " Food ", accountName: "travel")
        let draft = try context([cash, usd]).draft(for: parsed)
        XCTAssertEqual(draft.amount, Money(minorUnits: 1225, currencyCode: "USD"))
        XCTAssertEqual(draft.accountID, usd.id)
        XCTAssertEqual(draft.categoryID, food.id)
        let conflict = ParsedTransaction(type: .expense, amount: 12, categoryName: "Food", currencyCode: "USD", accountName: "Cash")
        XCTAssertThrowsError(try context([cash, usd]).draft(for: conflict))
        let yen = Account(name: "Travel", type: .cash, balance: .zero(currencyCode: "JPY"))
        XCTAssertThrowsError(try context([yen]).draft(for: parsed))
    }

    func testRequireExactUniqueVisibleNamesAndCategoryKind() throws {
        let parsed = ParsedTransaction(type: .expense, amount: 12, categoryName: "Food", accountName: "Cash")
        var hidden = cash
        hidden.isHidden = true
        let duplicate = Account(name: "CASH", type: .cash, balance: cash.balance)
        XCTAssertThrowsError(try context([cash, duplicate]).draft(for: parsed))
        XCTAssertThrowsError(try context([hidden, card]).draft(for: parsed))
        XCTAssertThrowsError(try context([cash], [food, food]).draft(for: parsed))
        var income = food
        income.kind = .income
        XCTAssertThrowsError(try context([cash], [income]).draft(for: parsed))
        var privateFood = food
        privateFood.isHidden = true
        XCTAssertThrowsError(try context([cash], [privateFood]).draft(for: parsed))
        XCTAssertThrowsError(try context([cash]).draft(for: .init(type: .expense, amount: 1, categoryName: "Foo")))
        XCTAssertThrowsError(try context([cash]).draft(for: .init(type: .expense, amount: 1, categoryName: "Food", accountName: "Cas")))
    }

    func testTransferRequiresBothDistinctAccountsOfTheSameCurrency() throws {
        let choices = context([cash, card, usd])
        func transfer(_ source: String?, _ target: String?) throws -> TransactionDraft {
            try choices.draft(for: .init(type: .transfer, amount: 10, categoryName: "", accountName: source, targetAccountName: target))
        }
        XCTAssertThrowsError(try transfer(nil, "Card"))
        XCTAssertThrowsError(try transfer("Card", nil))
        XCTAssertThrowsError(try transfer("Cash", "Cash"))
        XCTAssertThrowsError(try transfer("Cash", "Travel"))
        let result = try transfer("Card", "Cash")
        XCTAssertEqual(result.accountID, card.id)
        XCTAssertEqual(result.targetAccountID, cash.id)
        XCTAssertNil(result.categoryID)
    }

    func testChangingLedgerVisibilityOrCurrencyInvalidatesReviewButBalanceDoesNot() {
        let original = context([cash])
        var edited = cash
        edited.balance = Money(minorUnits: 125, currencyCode: "CNY")
        XCTAssertEqual(original, context([edited]))
        edited.balance = .zero(currencyCode: "USD")
        XCTAssertNotEqual(original, context([edited]))
        edited.isHidden = true
        XCTAssertNotEqual(original, context([edited]))
        XCTAssertNotEqual(original, AIRecordContext(ledger: .init(name: home.name, currencyCode: "CNY"),
                                                   categories: [food], accounts: [cash]))
    }
}
