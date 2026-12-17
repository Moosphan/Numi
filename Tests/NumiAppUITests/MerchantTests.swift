import XCTest
import NumiCore
@testable import NumiAppUI

final class MerchantTests: XCTestCase {
    let ledger = Ledger(name: "Daily", currencyCode: "CNY")
    let account = UUID()
    var rule: MerchantRule { MerchantRule(ledgerID: ledger.id, name: "Starbucks", aliases: ["Coffee Shop", "星巴克"]) }

    func testSplitPaymentCountsAsOnePurchaseExcludingAdvances() throws {
        let amount = Money(minorUnits: 100, currencyCode: "CNY")
        let split = try XCTUnwrap(SplitExpense(ledgerID: ledger.id,
            total: Money(minorUnits: 300, currencyCode: "CNY"), date: Date(), note: "Starbucks", parts: [
                .init(accountID: account, categoryID: UUID(), amount: amount),
                .init(accountID: UUID(), categoryID: UUID(), amount: amount),
                .init(accountID: account, categoryID: UUID(), amount: nil, collect: true)
            ]))
        let result = MerchantReport(ledger: ledger.id, records: split.rows, rules: [rule])
        XCTAssertEqual(result.rows.first?.purchases, 1)
        XCTAssertEqual(result.rows.first?.net?.minorUnits, 200)
        XCTAssertEqual(result.rows.first?.average?.minorUnits, 200)
    }

    func testLedgerScopedNamesOverridesAndConflicts() throws {
        var choice = rule
        let other = MerchantRule(ledgerID: UUID(), name: "星巴克")
        let index = MerchantIndex([choice,other], ledger: ledger.id)
        XCTAssertNil(index.conflict)
        XCTAssertEqual(index.rule("   COFFEE  shop "), choice)
        XCTAssertNil(index.rule("Coffee Shopping"))
        XCTAssertNotNil(MerchantStorage.logo("Starbucks", rule: nil))
        choice.logo = .brand("bilibili")
        XCTAssertEqual(MerchantStorage.logo("星巴克", rule: choice), .brand("bilibili"))
        choice.categoryIcon = true
        XCTAssertNil(MerchantStorage.logo("星巴克", rule: choice))
        let collision = MerchantRule(ledgerID: ledger.id, name: "Coffee shop")
        XCTAssertNotNil(MerchantIndex([choice,collision], ledger: ledger.id).conflict)
        var snapshot = BookkeepingSnapshot(ledgers: [ledger])
        snapshot.backupPreferences = BackupPreferences()
        snapshot.backupPreferences?.merchants = [choice, collision]
        XCTAssertThrowsError(try snapshot.validateForRestore())
        snapshot.backupPreferences?.merchants = [choice]
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "test.\(UUID())"))
        let device = LedgerBackup(defaults: defaults)
        try device.restore(snapshot) { _ in }
        XCTAssertEqual(try device.capture(snapshot).backupPreferences?.merchants, [choice])
    }

    func testAliasAppliesToImportReconciliationAndNetsPartialRefund() throws {
        let text = """
        交易时间,交易对方,交易类型,收/支,金额(元),交易状态,交易订单号
        2026-12-09 16:00:00,Coffee Shop,消费,支出,10,交易成功,123
        """
        let doc = try CSVImportDocument(csv: text)
        var choice = rule
        choice.categoryID = UUID()
        let rules = MerchantStorage.assignments(doc, [choice], ["Coffee Shop": UUID()], ledger: ledger.id)
        XCTAssertEqual(rules["Coffee Shop"], choice.categoryID)
        let cost = Money(minorUnits: 1000, currencyCode: "CNY")
        func charge(_ note: String) -> Transaction {
            Transaction(type: .expense, amount: cost, accountID: account, ledgerID: ledger.id, note: note)
        }
        let original = charge("Starbucks")
        let incoming = charge("Coffee Shop")
        let refund = Transaction(type: .income, amount: Money(minorUnits: 201, currencyCode: "CNY"),
                                 accountID: account, ledgerID: ledger.id, note: "星巴克")
        let index = WalletReconciliation(ledgerID: ledger.id, records: [original], merchants: [choice])
        XCTAssertEqual(index.matches(incoming, kind: .payment).first?.existing.id, original.id)
        let receipt = try XCTUnwrap(index.matches(refund, kind: .refund).first?.refund)
        let review = MerchantReport(ledger: ledger.id, records: [original,receipt,incoming], rules: [choice])
        XCTAssertEqual(review.rows.count, 1)
        XCTAssertEqual(review.rows.first?.net?.minorUnits, 1799)
        XCTAssertEqual(review.rows.first?.average?.minorUnits, 900)
        XCTAssertEqual(review.rows.first?.expenses.count, 2)
    }
}
