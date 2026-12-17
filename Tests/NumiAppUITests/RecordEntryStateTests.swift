import XCTest
import NumiCore
@testable import NumiAppUI

final class RecordEntryStateTests: XCTestCase {
    func testChangingTypeKeepsIndependentChoicesAndSharedInput() {
        var form = RecordEntryState(currency: "CNY")
        let dining = UUID(), salary = UUID()
        form.categoryID = dining
        form.input.apply(.token("4"))
        form.note = "Lunch"
        form.type = .income
        XCTAssertNil(form.categoryID)
        form.categoryID = salary
        form.type = .transfer
        form.categoryID = UUID()
        XCTAssertNil(form.categoryID)
        form.type = .expense
        XCTAssertEqual(form.categoryID, dining)
        form.type = .income
        XCTAssertEqual(form.categoryID, salary)
        XCTAssertEqual(form.amount?.minorUnits, 400)
        XCTAssertEqual(form.note, "Lunch")
    }

    func testFullListSelectionOnlyReplacesTheLastQuickSlot() {
        let categories = (0..<10).map { Category(kind: .expense, name: "\($0)", icon: "cup", sortOrder: $0) }
        let firstEight = Array(categories.prefix(8))
        XCTAssertEqual(RecordEntryState.visibleCategories(categories, selected: categories[9].id),
                       Array(categories.prefix(7)) + [categories[9]])
        XCTAssertEqual(RecordEntryState.visibleCategories(categories, selected: categories[3].id), firstEight)
        XCTAssertEqual(RecordEntryState.visibleCategories(categories, selected: UUID()), firstEight)
        XCTAssertEqual(RecordEntryState.visibleCategories([], selected: UUID()), [])
    }

    func testSplitRequiresTwoMinorUnitsAndACompleteExpenseInLedgerCurrency() {
        let ledger = Ledger(name: "Home", currencyCode: "JPY")
        var form = RecordEntryState(currency: "JPY")
        XCTAssertFalse(form.canSplit(in: ledger))
        form.input.apply(.token("1"))
        XCTAssertFalse(form.canSplit(in: ledger))
        form.input.apply(.token("+"))
        XCTAssertNil(form.amount)
        XCTAssertFalse(form.canSplit(in: ledger))
        form.input.apply(.token("1"))
        XCTAssertTrue(form.canSplit(in: ledger))
        XCTAssertFalse(form.canSplit(in: nil))
        XCTAssertFalse(form.canSplit(in: Ledger(name: "Other", currencyCode: "CNY")))
        form.type = .income
        XCTAssertFalse(form.canSplit(in: ledger))
        form.type = .transfer
        XCTAssertFalse(form.canSplit(in: ledger))
    }

    func testZeroAmountShortcutIsEmptyUntilTyping() {
        let draft = TransactionDraft(type: .expense, categoryID: UUID(), amount: .zero(currencyCode: "CNY"))
        var form = RecordEntryState(draft, currency: "USD")
        XCTAssertFalse(form.hasContent)
        XCTAssertNil(form.amount)
        form.note = "Coffee"
        XCTAssertTrue(form.hasContent)
        form.note = ""
        form.input.apply(.token("1"))
        form.input.apply(.token("-"))
        XCTAssertTrue(form.hasContent)
        XCTAssertNil(form.amount)
    }

    func testSaveAnotherClearsInputAndRetainsBackdatedDayAndAccounts() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(timeIntervalSince1970: 172_801.25)
        let draft = TransactionDraft(type: .transfer, categoryID: nil, amount: Money(minorUnits: 420, currencyCode: "JPY"),
                                     accountID: UUID(), targetAccountID: UUID(), occurredAt: Date(timeIntervalSince1970: 60),
                                     note: "Top up")
        var form = RecordEntryState(draft, currency: "CNY")
        form.resetAfterSave(now: now, calendar: calendar)
        XCTAssertEqual(form.date, Date(timeIntervalSince1970: 1.25))
        XCTAssertEqual(form.input.currencyCode, "JPY")
        XCTAssertEqual(form.accountID, draft.accountID)
        XCTAssertEqual(form.targetID, draft.targetAccountID)
        XCTAssertEqual(form.type, .transfer)
        XCTAssertFalse(form.hasContent)
        XCTAssertNil(form.amount)
        form.date = now.addingTimeInterval(60)
        form.resetAfterSave(now: now, calendar: calendar)
        XCTAssertEqual(form.date, now)
    }
}
