import XCTest
import NumiCore
@testable import NumiAppUI

final class BatchEditDraftTests: XCTestCase {
    private let ledger = Ledger(name: "Daily", currencyCode: "CNY")
    private let food = NumiCore.Category(kind: .expense, name: "Food", icon: "acai-bowl", sortOrder: 0)

    private func record(_ units: Int64, type: TransactionType = .expense, ledgerID: UUID? = nil,
                        currency: String = "CNY", locked: Money? = nil, categoryID: UUID? = nil) -> Transaction {
        Transaction(type: type, amount: Money(minorUnits: units, currencyCode: currency), categoryID: categoryID,
                    ledgerID: ledgerID ?? ledger.id, convertedAmountAtRecord: locked)
    }

    private func day(_ name: String, _ transactions: [Transaction]) -> TransactionHomeSection {
        TransactionHomeSection(id: name, title: name, rows: transactions.map {
            TransactionHomeRow(transaction: $0, fallbackCategoryName: "", fallbackIconName: "", fallbackSubtitle: nil)
        })
    }

    func testSelectionKeepsScopeEvenWhenCleared() throws {
        let first = record(1200), next = record(1800), third = record(2800)
        let income = record(2000, type: .income), transfer = record(650, type: .transfer)
        let days = [day("A", [first, next, income, transfer]), day("B", [third]), day("C", [record(400, ledgerID: UUID())])]
        var draft = try XCTUnwrap(BatchEditDraft(source: first, ledger: ledger, period: "Dec", sections: days))
        XCTAssertEqual(draft.days.map(\.id), ["A", "B"])
        XCTAssertEqual(draft.selected, [first.id])
        draft.toggleDay(draft.days[0])
        XCTAssertEqual(draft.total?.minorUnits, 3000)
        draft.toggle(third.id)
        XCTAssertTrue(draft.allSelected)
        draft.toggleDay(draft.days[0])
        XCTAssertEqual(draft.selected, [third.id])
        draft.toggle(third.id)
        draft.toggle(income.id)
        XCTAssertTrue(draft.selected.isEmpty)
        draft.toggleAll()
        XCTAssertEqual(draft.selected, [first.id, next.id, third.id])
        XCTAssertEqual(draft.total?.minorUnits, 5800)
        draft.toggleAll()
        XCTAssertEqual(draft.total?.minorUnits, 0)
        XCTAssertNil(BatchEditDraft(source: transfer, ledger: ledger, period: "", sections: days))
        XCTAssertNil(BatchEditDraft(source: record(300), ledger: ledger, period: "", sections: days))
        let credit = try XCTUnwrap(BatchEditDraft(source: income, ledger: ledger, period: "", sections: days))
        XCTAssertEqual(credit.count, 1)
        XCTAssertTrue(credit.changes(to: food).isEmpty)
    }

    func testPreviewAndUndoOnlyIncludeRealChanges() throws {
        let first = record(1200, categoryID: food.id), next = record(1800)
        var draft = try XCTUnwrap(BatchEditDraft(source: first, ledger: ledger, period: "", sections: [day("A", [first, next])]))
        XCTAssertTrue(draft.changes(to: food).isEmpty)
        draft.toggleAll()
        XCTAssertEqual(draft.changes(to: food), [next.id])
        XCTAssertEqual(draft.snapshot(for: draft.changes(to: food)), [next.id: next])
        XCTAssertNil(draft.snapshot(for: [next.id, UUID()]))
        XCTAssertNil(draft.snapshot(for: []))
        var hidden = food
        hidden.isHidden = true
        XCTAssertTrue(draft.changes(to: hidden).isEmpty)
    }

    func testTotalUsesLedgerCurrencyAndNeverShowsPartialSums() throws {
        let local = record(300)
        let converted = record(100, currency: "USD", locked: Money(minorUnits: 715, currencyCode: "CNY"))
        let missing = record(100, currency: "EUR")
        let huge = record(Int64.max)
        var draft = try XCTUnwrap(BatchEditDraft(source: local, ledger: ledger, period: "",
                                                sections: [day("A", [local, converted, missing, huge])]))
        draft.toggle(converted.id)
        XCTAssertEqual(draft.total, Money(minorUnits: 1015, currencyCode: "CNY"))
        draft.toggle(missing.id)
        XCTAssertNil(draft.total)
        draft.toggle(missing.id)
        draft.toggle(huge.id)
        XCTAssertNil(draft.total)
    }
}
