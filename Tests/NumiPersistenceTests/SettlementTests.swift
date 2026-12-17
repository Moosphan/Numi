import XCTest
import NumiCore
import NumiPersistence

final class SettlementTests: XCTestCase {
    private func cash(_ n: Int64) -> Money { Money(minorUnits: n, currencyCode: "CNY") }

    @MainActor func testBorrowAndLendKeepPrincipalOutOfNetTotalsAndBudget() throws {
        for borrowed in [false, true] {
            let store = try SwiftDataBookkeepingStore(inMemory: true)
            try store.seedDefaultsIfNeeded()
            let ledger = store.ledgers[0].id, a = store.accounts[0].id, b = store.accounts[1].id
            let other = try store.createLedger(name: "Other", currencyCode: "CNY")
            let loan = try store.recordLoan(.start(borrowed: borrowed, name: " Alex ", due: nil, remind: false),
                                            ledger: ledger, account: a, amount: cash(10000))
            let payment = try store.recordLoan(.repay(loan.id), ledger: ledger, account: b, amount: cash(3000))
            XCTAssertEqual(loan.note, "Alex")
            XCTAssertThrowsError(try store.recordLoan(.repay(loan.id), ledger: other.id, account: a, amount: cash(100)))
            XCTAssertThrowsError(try store.recordLoan(.repay(loan.id), ledger: ledger, account: a, amount: cash(7001)))
            XCTAssertThrowsError(try store.recordLoan(.repay(loan.id), ledger: ledger, account: a, amount: cash(0)))
            XCTAssertThrowsError(try store.updateCollection(expenseID: borrowed ? payment.id : loan.id, action: .start(.refund)))
            XCTAssertThrowsError(try store.softDeleteTransaction(id: loan.id))
            XCTAssertTrue(try store.settlements(for: other.id).isEmpty)
            let entry = try XCTUnwrap(store.settlements(for: ledger).first)
            XCTAssertEqual(entry.kind, borrowed ? .borrowed : .lent)
            XCTAssertEqual(entry.payments, [payment])
            XCTAssertEqual(entry.status, .partial)
            XCTAssertEqual(entry.remaining, cash(7000))
            XCTAssertEqual(store.accounts.first { $0.id == a }?.balance, cash(borrowed ? 10000 : -10000))
            XCTAssertEqual(store.accounts.first { $0.id == b }?.balance, cash(borrowed ? -3000 : 3000))
            let summary = try TransactionSummary.monthly(transactions: store.visibleTransactions, currencyCode: "CNY")
            XCTAssertEqual(summary.income, cash(0))
            XCTAssertEqual(summary.expense, cash(0))
            XCTAssertEqual(try BudgetSpendingCalculator.spending(from: store.visibleTransactions, currencyCode: "CNY"), cash(0))
            try store.softDeleteTransaction(id: payment.id)
            XCTAssertEqual(try store.settlements(for: ledger).first?.status, .pending)
            try store.recordLoan(.repay(loan.id), ledger: ledger, account: a, amount: cash(10000))
            XCTAssertThrowsError(try store.restoreTransaction(id: payment.id))
            XCTAssertEqual(try store.settlements(for: ledger).first?.status, .settled)
            XCTAssertEqual(store.accounts.first { $0.id == a }?.balance, cash(0))
        }
    }

    @MainActor func testReminderBackupAndRepaymentUndo() throws {
        let store = try SwiftDataBookkeepingStore(inMemory: true)
        try store.seedDefaultsIfNeeded()
        let ledger = store.ledgers[0].id, account = store.accounts[0].id
        let calendar = Calendar.current, now = Date()
        let due = try XCTUnwrap(calendar.date(byAdding: .day, value: 3, to: now))
        let fire = try XCTUnwrap(calendar.date(bySettingHour: 9, minute: 0, second: 0, of: due))
        let loan = try store.recordLoan(.start(borrowed: true, name: "Lee", due: due, remind: true),
                                        ledger: ledger, account: account, amount: cash(700))
        let partial = try store.recordLoan(.repay(loan.id), ledger: ledger, account: account, amount: cash(100))
        let backup = try NumiJSONExporter.exportSnapshot(from: store.exportSnapshot())
        try store.importSnapshot(NumiJSONExporter.importSnapshot(from: backup))
        XCTAssertEqual(try store.loanReminders()[loan.id], [fire])
        XCTAssertTrue(try store.loanReminders(now: fire).isEmpty)
        let csv = NumiCSVExporter.exportTransactions(store.visibleTransactions)
        let doc = try CSVImportDocument(csv: csv)
        let preview = NumiCSVImporter.preview(document: doc, mapping: CSVImportMapping(headers: doc.headers),
            context: CSVImportContext(ledger: store.ledgers[0], categories: [], accounts: store.accounts))
        XCTAssertTrue(preview.errors.isEmpty)
        XCTAssertEqual(Settlement.loan(preview.transactions)?.remaining, cash(600))
        XCTAssertNotNil(Settlement.loan(preview.transactions)?.original.loanDue)
        var broken = store.exportSnapshot()
        broken.transactions.removeAll { $0.id == loan.id }
        XCTAssertThrowsError(try store.importSnapshot(broken))
        XCTAssertThrowsError(try store.recordLoan(.start(borrowed: false, name: " ", due: nil, remind: false),
                                                  ledger: ledger, account: account, amount: cash(1)))
        let last = try store.recordLoan(.repay(loan.id), ledger: ledger, account: account, amount: cash(600))
        XCTAssertTrue(try store.loanReminders().isEmpty)
        try store.softDeleteTransaction(id: last.id)
        XCTAssertEqual(try store.loanReminders()[loan.id], [fire])
        try store.softDeleteTransaction(id: partial.id)
        try store.softDeleteTransaction(id: loan.id)
        XCTAssertThrowsError(try store.restoreTransaction(id: partial.id))
        try store.restoreTransaction(id: loan.id)
        try store.restoreTransaction(id: partial.id)
        XCTAssertEqual(try store.settlements(for: ledger).first?.remaining, cash(600))
    }

    @MainActor func testIncrementalLoanImportAndUnmarkedRefundLinks() throws {
        let store = try SwiftDataBookkeepingStore(inMemory: true)
        try store.seedDefaultsIfNeeded()
        let ledger = store.ledgers[0].id, account = store.accounts[0].id
        let loan = try store.recordLoan(.start(borrowed: false, name: "Jo", due: nil, remind: false),
                                        ledger: ledger, account: account, amount: cash(700))
        var payment = Transaction(type: .income, amount: cash(500), accountID: account, ledgerID: ledger, note: "Jo")
        payment.loanID = loan.id
        try store.appendTransactions([payment])
        XCTAssertEqual(try store.settlements(for: ledger).first?.remaining, cash(200))
        var extra = Transaction(type: .income, amount: cash(201), accountID: account, ledgerID: ledger, note: "Jo")
        extra.loanID = loan.id
        XCTAssertThrowsError(try store.appendTransactions([extra]))
        let original = Transaction(type: .expense, amount: cash(100), accountID: account, ledgerID: ledger)
        let refund = Transaction(type: .income, amount: cash(100), accountID: account, ledgerID: ledger,
                                 refundOfTransactionID: original.id)
        try store.appendTransactions([original, refund])
        XCTAssertEqual(try store.settlements(for: ledger).last?.payments, [refund])
        XCTAssertThrowsError(try store.softDeleteTransaction(id: original.id))
        XCTAssertEqual(store.accounts.first { $0.id == account }?.balance, cash(-200))
    }

    @MainActor func testRefundAndClaimCanBeCollectedDirectlyWithoutDuplicatingIncome() throws {
        for kind: CollectionKind in [.reimbursement, .refund] {
            let store = try SwiftDataBookkeepingStore(inMemory: true)
            try store.seedDefaultsIfNeeded()
            let ledger = store.ledgers[0].id, account = store.accounts[0].id
            let category = try XCTUnwrap(store.categories.first { $0.kind == .expense })
            let row = try store.createTransaction(type: .expense, amount: cash(8200), categoryID: category.id,
                                                   accountID: account, ledgerID: ledger, note: "Travel")
            try store.updateCollection(expenseID: row.id, action: .start(kind))
            XCTAssertEqual(try store.settlements(for: ledger).first?.status, .pending)
            func collect(_ n: Int64) throws {
                try store.updateCollection(expenseID: row.id, action: .receive(account: account, amount: cash(n)))
            }
            try collect(3200)
            let entry = try XCTUnwrap(store.settlements(for: ledger).first)
            XCTAssertEqual(entry.status, .partial)
            XCTAssertEqual(entry.remaining, cash(5000))
            XCTAssertThrowsError(try collect(5001))
            let summary = try TransactionSummary.monthly(transactions: store.visibleTransactions, currencyCode: "CNY")
            XCTAssertEqual(summary.income, cash(0))
            XCTAssertEqual(summary.expense, cash(kind == .refund ? 5000 : 0))
            XCTAssertEqual(try BudgetSpendingCalculator.spending(from: store.visibleTransactions,
                                                                   categoryID: category.id, currencyCode: "CNY"), summary.expense)
            try collect(5000)
            XCTAssertEqual(try store.settlements(for: ledger).first?.status, .settled)
            XCTAssertEqual(store.accounts.first { $0.id == account }?.balance, cash(0))
            try store.softDeleteTransaction(id: entry.payments[0].id)
            try collect(3200)
            XCTAssertThrowsError(try store.restoreTransaction(id: entry.payments[0].id))
        }
    }
}
