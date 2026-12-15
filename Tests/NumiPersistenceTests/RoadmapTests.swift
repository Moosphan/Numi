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

    func testWalletStatements() throws {
        let category = Category(kind: .expense, name: "Lunch", icon: "food", sortOrder: 1)
        let context = CSVImportContext(ledger: Ledger(name: "Daily", currencyCode: "CNY"), categories: [category], accounts: [])
        for (order, status, fee, kind) in [("交易单号","当前状态","金额(元)","交易类型"), ("交易订单号","交易状态","金额","交易分类")] {
            let text = """
            Report
            交易时间,\(kind),交易对方,收/支,\(fee),\(status),\(order),
            2026-11-02 12:21:18,餐饮,Shop,支出,¥25,支付成功,0000001,
            2026-11-02 12:21:18,转账,Shop,支出,¥25,支付成功,0000002,
            2026-11-02 12:21:18,退款,Shop,收入,¥25,交易成功,0000003,
            """
            let doc = try CSVImportDocument(csv: text.replacingOccurrences(of: "\n", with: "\r\n"))
            let mapping = CSVImportMapping(headers: doc.headers)
            let parsed = NumiCSVImporter.preview(document: doc, mapping: mapping, context: context, merchantRules: ["Shop":category.id])
            XCTAssertEqual(parsed.transactions.count, 1)
            XCTAssertEqual(parsed.errors.count, 2)
            XCTAssertEqual(parsed.transactions.first?.categoryID, category.id)
            XCTAssertEqual(parsed.transactions.first?.amount.minorUnits, 2500)
            let repeatImport = NumiCSVImporter.preview(document: doc, mapping: mapping, context: context, existing: parsed.transactions, merchantRules: ["Shop":category.id])
            XCTAssertEqual(repeatImport.matches.first?.kind, .duplicate)
            XCTAssertTrue(repeatImport.transactions.isEmpty)
            XCTAssertTrue(NumiCSVImporter.preview(document: doc, mapping: mapping, context: context, merchantRules: ["Shop":UUID()]).transactions.isEmpty)
        }
    }

    func testBalanceChecksKeepPriorHistory() throws {
        let db = try SwiftDataBookkeepingStore(inMemory: true)
        try db.seedDefaultsIfNeeded()
        let source = try XCTUnwrap(db.accounts.first)
        let amount = Money(minorUnits: 8300, currencyCode: source.balance.currencyCode)
        let updated = try db.updateAccount(id: source.id, name: source.name, type: source.type, balance: amount,
            isIncludedInAssets: true, isHidden: false, checkReason: "Statement")
        let checks = try XCTUnwrap(updated.checks)
        XCTAssertEqual(checks.first?.reason, "Statement")
        XCTAssertEqual(try AccountHistory(accountID: source.id, current: amount, newestFirst: [], checks: checks).initial, source.balance)
        XCTAssertTrue(db.visibleTransactions.isEmpty)
        try db.importSnapshot(db.exportSnapshot())
        XCTAssertEqual(db.accounts.first(where: { $0.id == source.id })?.checks, checks)
    }

    func testReceiptsAcrossMonthsDoNotInflateIncome() throws {
        let db = try SwiftDataBookkeepingStore(inMemory: true)
        try db.seedDefaultsIfNeeded()
        let ledger = try XCTUnwrap(db.ledgers.first)
        let account = try XCTUnwrap(db.accounts.first)
        func cash(_ units: Int64) -> Money { Money(minorUnits: units, currencyCode: ledger.currencyCode) }
        func create(_ type: TransactionType, _ value: Int64, _ time: TimeInterval) throws -> UUID {
            try db.createTransaction(type: type, amount: cash(value), categoryID: nil, accountID: account.id,
                ledgerID: ledger.id, note: "Travel", occurredAt: Date(timeIntervalSince1970: time)).id
        }
        let expense = try create(.expense, 30000, 1000)
        let first = try create(.income, 18000, 2000)
        let last = try create(.income, 12000, 4000000)
        let originalBalance = db.accounts.first?.balance
        try db.updateCollection(expenseID: expense, action: .start(.reimbursement))
        try db.updateCollection(expenseID: expense, action: .link(first))
        let row = try XCTUnwrap(db.visibleTransactions.first { $0.id == expense })
        XCTAssertEqual(CollectionState(expense: row, records: db.visibleTransactions).remaining, cash(12000))
        XCTAssertThrowsError(try db.updateCollection(expenseID: expense, action: .link(first)))
        try db.updateCollection(expenseID: expense, action: .link(last))
        XCTAssertEqual(CollectionState(expense: row, records: db.visibleTransactions).remaining, cash(0))
        XCTAssertEqual(try TransactionSummary.monthly(transactions: db.visibleTransactions, currencyCode: ledger.currencyCode).income, cash(0))
        XCTAssertEqual(originalBalance, db.accounts.first?.balance)
        try db.updateCollection(expenseID: expense, action: .unlink(first))
        try db.updateCollection(expenseID: expense, action: .unlink(last))
        try db.updateCollection(expenseID: expense, action: .clear)
        try db.updateCollection(expenseID: expense, action: .start(.refund))
        try db.updateCollection(expenseID: expense, action: .link(last))
        let nextMonth = db.visibleTransactions.filter { $0.id == last }
        let result = try TransactionSummary.monthly(transactions: nextMonth, currencyCode: ledger.currencyCode)
        XCTAssertEqual(result.income, cash(0))
        XCTAssertEqual(result.expense, cash(-12000))
        XCTAssertEqual(try BudgetSpendingCalculator.spending(from: nextMonth, currencyCode: ledger.currencyCode), cash(-12000))
    }

    func testSavingsUsesBalanceWithoutCreatingTransactions() throws {
        let calendar = Calendar(identifier: .gregorian)
        let date = Date(timeIntervalSince1970: 1741200000)
        let amount = Money(minorUnits: 10000, currencyCode: "CNY")
        var account = Account(name: "Trip", type: .cash, balance: .zero(currencyCode: "CNY"))
        let target = SavingsTarget(amount: amount, deadline: calendar.date(byAdding: .month, value: 2, to: date)!,
                                   accountID: account.id, manual: amount)
        XCTAssertEqual(target.progress(accounts: [account], today: date, calendar: calendar)?.monthly.minorUnits, 3334)
        account.balance = amount
        XCTAssertEqual(target.progress(accounts: [account], today: date, calendar: calendar)?.monthly.minorUnits, 0)
        XCTAssertNil(target.progress(accounts: [], today: date, calendar: calendar))
    }

    func testNoDateCSVRequiresConfirmationAcrossDays() throws {
        let ledger = Ledger(name: "Daily", currencyCode: "CNY")
        let original = Transaction(type: .expense, amount: Money(minorUnits: 2500, currencyCode: "CNY"),
                                   occurredAt: Date(timeIntervalSince1970: 86400), ledgerID: ledger.id, note: "Coffee")
        let document = try CSVImportDocument(csv: "type,amount,note\nexpense,25,Coffee")
        let result = NumiCSVImporter.preview(document: document, mapping: CSVImportMapping(headers: document.headers),
            context: CSVImportContext(ledger: ledger, categories: [], accounts: []), existing: [original])
        XCTAssertTrue(result.transactions.isEmpty)
        XCTAssertEqual(result.matches.first?.kind, .similar)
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
