import XCTest
import NumiCore
@testable import NumiPersistence

@MainActor
final class RoadmapTests: XCTestCase {
    func testSettlementIncludesRemainder() throws {
        let db = try SwiftDataBookkeepingStore(inMemory: true)
        try db.seedDefaultsIfNeeded()
        let ledger = try XCTUnwrap(db.ledgers.first)
        let plan = InstallmentPlan(name: "Plan", totalAmount: Money(minorUnits: 10000, currencyCode: ledger.currencyCode),
            feePerPeriod: Money(minorUnits: 100, currencyCode: ledger.currencyCode), periodCount: 3, firstPaymentDate: Date())
        try db.createInstallmentPlan(plan)
        XCTAssertEqual(try db.settleInstallmentPlan(planID: plan.id, ledgerID: ledger.id), 3)
        XCTAssertEqual(db.visibleTransactions.map { $0.amount.minorUnits }.sorted(), [3433,3433,3434])
        XCTAssertEqual(try db.settleInstallmentPlan(planID: plan.id, ledgerID: ledger.id), 0)
    }

    func testTransferHistory() throws {
        let a = UUID(), b = UUID()
        func cash(_ v: Int64) -> Money { Money(minorUnits: v, currencyCode: "CNY") }
        let transfer = Transaction(type: .transfer, amount: cash(20000), accountID: a, targetAccountID: b)
        let spend = Transaction(type: .expense, amount: cash(5000), accountID: a)
        let history = try AccountHistory(accountID: a, current: cash(75000), newestFirst: [spend, transfer])
        XCTAssertEqual(history.initial, cash(100000))
        XCTAssertEqual(history.after[transfer.id], cash(80000))
        XCTAssertEqual(history.after[spend.id], cash(75000))
        XCTAssertEqual(try AccountHistory(accountID: b, current: cash(20000), newestFirst: [transfer]).initial, cash(0))
    }

    func testLedgerOwnershipAndRecovery() throws {
        let db = try SwiftDataBookkeepingStore(inMemory: true)
        try db.seedDefaultsIfNeeded()
        let first = try XCTUnwrap(db.ledgers.first)
        let second = try db.createLedger(name: "Holiday", currencyCode: first.currencyCode)
        let money = Money(minorUnits: 1200, currencyCode: first.currencyCode)
        let date = Date()
        let sub = Subscription(ledgerID: second.id, name: "Pass", amount: money, cycle: .monthly, nextBillingDate: date)
        try db.createSubscription(sub)
        try db.createSubscription(Subscription(name: "Legacy", amount: money, cycle: .monthly, nextBillingDate: date))
        let plan = InstallmentPlan(ledgerID: second.id, name: "Plan", totalAmount: money, feePerPeriod: .zero(currencyCode: first.currencyCode), periodCount: 2, firstPaymentDate: date)
        try db.createInstallmentPlan(plan)
        let saved = db.exportSnapshot()
        try db.importSnapshot(saved)
        XCTAssertEqual(try db.processDueSubscriptions(asOf: date), 1)
        XCTAssertEqual(try db.processDueSubscriptions(asOf: date), 0)
        XCTAssertEqual(db.visibleTransactions.first?.ledgerID, second.id)
        XCTAssertThrowsError(try db.settleInstallmentPlan(planID: plan.id, ledgerID: first.id))
        XCTAssertEqual(try db.settleInstallmentPlan(planID: plan.id, ledgerID: second.id), 2)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let latest = db.exportSnapshot()
        try BackupService.shared.protect(latest, password: "temporary", at: url)
        XCTAssertThrowsError(try BackupService.shared.protect(latest, password: "temporary", at: url.appendingPathComponent("fail")))
        try db.importSnapshot(saved)
        XCTAssertTrue(db.visibleTransactions.isEmpty)
        XCTAssertEqual(BackupService.shared.restoreBackup(from: url, password: "wrong"), .failure(.restoreBackup))
        guard case .success(let undo) = BackupService.shared.restoreBackup(from: url, password: "temporary") else { return XCTFail() }
        try db.importSnapshot(undo)
        XCTAssertEqual(Set(db.visibleTransactions.map(\.id)), Set(latest.transactions.map(\.id)))
    }

    func testReserveMovesToSpentOnlyOnce() throws {
        let db = try SwiftDataBookkeepingStore(inMemory: true)
        try db.seedDefaultsIfNeeded()
        let ledger = try XCTUnwrap(db.ledgers.first)
        let account = try XCTUnwrap(db.accounts.first)
        let now = Date()
        func money(_ units: Int64) -> Money { .init(minorUnits: units, currencyCode: ledger.currencyCode) }
        for value: Int64 in [20000, 40000] {
            try db.createSubscription(Subscription(ledgerID: ledger.id, name: "Due", amount: money(value), cycle: .monthly,
                                                   accountID: account.id, nextBillingDate: now))
        }
        func remaining(_ uncertain: Bool = false) throws -> MonthlyAllowance {
            let outlook = try BudgetOutlook(period: .month, amount: money(150000), records: db.visibleTransactions, today: now)
            return MonthlyAllowance(outlook: outlook, subscriptions: db.subscriptions, plans: [], periods: [],
                                    unresolved: uncertain, today: now, calendar: .current)
        }
        XCTAssertEqual(try remaining().available, money(90000))
        XCTAssertNil(try remaining(true).daily)
        let item = try XCTUnwrap(remaining().items.first { $0.amount == money(20000) })
        let tx = try db.createTransaction(type: .expense, amount: item.amount, categoryID: nil,
                                          accountID: account.id, ledgerID: ledger.id, note: "Manual", occurredAt: now)
        try db.matchPlan(item, expenseID: tx.id)
        XCTAssertThrowsError(try db.matchPlan(item, expenseID: tx.id))
        XCTAssertEqual(try remaining().available, money(90000))
        XCTAssertEqual(db.visibleTransactions.count, 1)
    }

    func testDuplicateCSV() throws {
        let id = UUID()
        let doc = try CSVImportDocument(csv: "id,type,amount,date,note\n\(id),expense,10,2026-10-01,Coffee\n\(id),expense,10,2026-10-01,Coffee\n\(id),expense,20,2026-10-01,Coffee\n,expense,10,2026-10-01,Coffee")
        let context = CSVImportContext(ledger: Ledger(name: "Daily", currencyCode: "CNY"), categories: [], accounts: [])
        let mapping = CSVImportMapping(headers: doc.headers)
        let first = NumiCSVImporter.preview(document: doc, mapping: mapping, context: context)
        XCTAssertEqual(first.transactions.count, 1)
        XCTAssertEqual(first.matches.map(\.kind), [.duplicate, .conflict, .similar])
        XCTAssertTrue(NumiCSVImporter.preview(document: doc, mapping: mapping, context: context, existing: first.transactions).transactions.isEmpty)
        XCTAssertEqual(NumiCSVImporter.preview(document: doc, mapping: mapping, context: context, keepLines: [5]).transactions.count, 2)
    }
}
