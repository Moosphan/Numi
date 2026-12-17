import XCTest
import NumiCore
@testable import NumiPersistence

final class RecurringRuleTests: XCTestCase {
    let calendar = Calendar(identifier: .gregorian)
    func day(_ month: Int, _ number: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: number))!
    }

    func testWeekendCrossMonthRestoresDayAndRespectsLimit() throws {
        func rule(_ adjustment: RecurringRule.Weekend) -> RecurringRule {
            RecurringRule(ledgerID: UUID(), accountID: UUID(), categoryID: UUID(), name: "Rent", income: false,
                          amount: nil, first: day(1,31), weekend: adjustment, count: 3, end: day(3,31))
        }
        let later = rule(.later)
        XCTAssertEqual(later.due(), day(2,2))
        XCTAssertEqual(later.advanced().due(), day(3,2))
        XCTAssertEqual(later.advanced().advanced().due(), day(3,31))
        XCTAssertNil(later.advanced().advanced().advanced().due())
        XCTAssertEqual(rule(.earlier).due(), day(1,30))
        XCTAssertEqual(rule(.lastWeekday).advanced().due(), day(2,27))
        XCTAssertEqual(rule(.unchanged).advanced().due(), day(2,28))
    }

    @MainActor
    func testAutomaticSalaryAndVariableRentAreAtomicAndRecoverable() throws {
        let db = try SwiftDataBookkeepingStore(inMemory: true)
        try db.seedDefaultsIfNeeded()
        let ledger = try XCTUnwrap(db.ledgers.first)
        let account = try XCTUnwrap(db.accounts.first)
        let salary = try XCTUnwrap(db.categories.first { $0.kind == .income })
        let rent = try XCTUnwrap(db.categories.first { $0.kind == .expense })
        func money(_ value: Int64) -> Money { Money(minorUnits: value, currencyCode: ledger.currencyCode) }
        let income = RecurringRule(ledgerID: ledger.id, accountID: account.id, categoryID: salary.id, name: "Payday",
                                   income: true, amount: money(2000), first: day(1,1), weekend: .unchanged,
                                   end: day(2,1), automatic: true)
        let variable = RecurringRule(ledgerID: ledger.id, accountID: account.id, categoryID: rent.id, name: "Rent",
                                     income: false, amount: nil, first: day(1,1), weekend: .unchanged, count: 1, automatic: true)
        XCTAssertFalse(variable.automatic)
        try db.addRecurringRule(income)
        try db.addRecurringRule(variable)
        XCTAssertEqual(try db.processRecurringRules(asOf: day(4,1)), 2)
        XCTAssertEqual(try db.processRecurringRules(asOf: day(4,1)), 0)
        XCTAssertThrowsError(try db.settleRecurringRule(income, amount: nil, asOf: day(4,1)))
        XCTAssertThrowsError(try db.settleRecurringRule(variable, amount: money(0), asOf: day(1,1)))
        XCTAssertThrowsError(try db.settleRecurringRule(variable, amount: money(1200), asOf: day(0,31)))
        let saved = try db.settleRecurringRule(variable, amount: money(1200), asOf: day(1,1))
        XCTAssertEqual(saved.planDueDate, day(1,1))
        XCTAssertThrowsError(try db.settleRecurringRule(variable, amount: money(1200), asOf: day(1,1)))
        XCTAssertEqual(db.visibleTransactions.count, 3)
        XCTAssertEqual(db.accounts.first { $0.id == account.id }?.balance, money(2800))
        let backup = try NumiJSONExporter.exportSnapshot(from: db.exportSnapshot())
        try db.resetAllData()
        XCTAssertTrue(db.recurringRules.isEmpty)
        try db.importSnapshot(NumiJSONExporter.importSnapshot(from: backup))
        XCTAssertEqual(try db.processRecurringRules(asOf: day(5,1)), 0)
        XCTAssertEqual(db.recurringRules.count, 2)
        let paid = try XCTUnwrap(db.visibleTransactions.first { $0.type == .income })
        _ = try db.updateTransaction(id: paid.id, type: .income, amount: money(2000),
                                     categoryID: salary.id, accountID: account.id, note: "Edited")
        for rule in db.recurringRules { try db.stopRecurringRule(rule) }
        XCTAssertTrue(db.recurringRules.isEmpty)
        XCTAssertEqual(db.visibleTransactions.count, 3)
    }
}
