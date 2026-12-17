import XCTest
import NumiCore
import NumiPersistence

final class BudgetScheduleStoreTests: XCTestCase {
    @MainActor func testSaveRestoreAndRemoveIndependentBudgets() throws {
        let store = try SwiftDataBookkeepingStore(inMemory: true)
        try store.seedDefaultsIfNeeded()
        let book = store.ledgers[0]
        let money = Money(minorUnits: 100, currencyCode: book.currencyCode)
        let month = try store.upsertBudgetSetting(period: .month, amount: money, isEnabled: true, isRolloverEnabled: true,
            ledgerID: book.id, cycle: BudgetCycle(startDay: 31, includeOverspend: true))
        let date = Date(timeIntervalSince1970: 1700000000)
        let week = try store.upsertBudgetSetting(period: .week, amount: money, isEnabled: true, ledgerID: book.id)
        XCTAssertTrue(try store.updateBudgetSetting(id: week.id, period: .fortnight, amount: money, isEnabled: true,
            categoryID: nil, accountID: nil, cycle: BudgetCycle(anchor: date)))
        for name in ["One", "Two"] {
            try store.upsertBudgetSetting(period: .trip, amount: money, isEnabled: true, ledgerID: book.id,
                cycle: BudgetCycle(anchor: date, end: date, name: name))
        }
        let saved = store.exportSnapshot()
        XCTAssertEqual(saved.budgetSettings.count, 4)
        try store.importSnapshot(NumiJSONExporter.importSnapshot(from: NumiJSONExporter.exportSnapshot(from: saved)))
        XCTAssertEqual(BudgetSetting.primary(in: store.budgetSettings, ledger: book), month)
        XCTAssertEqual(store.budgetSettings.first { $0.id == week.id }?.cycle.anchor, date)
        var broken = saved
        broken.budgetSettings[0].cycle.startDay = 32
        XCTAssertThrowsError(try store.importSnapshot(broken))
        XCTAssertThrowsError(try store.deleteScopedBudget(id: month.id, ledger: book.id))
        let project = try XCTUnwrap(store.budgetSettings.first { $0.cycle.name == "One" })
        XCTAssertThrowsError(try store.deleteScopedBudget(id: project.id, ledger: UUID()))
        try store.deleteScopedBudget(id: project.id, ledger: book.id)
        XCTAssertEqual(store.budgetSettings.count, 3)
        XCTAssertEqual(store.budgetSettings.filter { $0.period == .trip }.first?.cycle.name, "Two")
    }
}
