import XCTest
import NumiCore
@testable import NumiAppUI

final class WalletReconciliationTests: XCTestCase {
    func testWalletSuggestionsRequireConfirmationAndExcludeDeletedAndOtherLedger() throws {
        let ledger = Ledger(name: "Daily", currencyCode: "CNY")
        let account = Account(name: "Cash", type: .cash, balance: .zero(currencyCode: "CNY"))
        let csv = """
        交易时间,交易对方,交易类型,收/支,金额(元),交易状态,交易订单号
        2026-12-09 00:01:00,Cafe,消费,支出,10,交易成功,123
        2026-12-09 00:01:00,Other,消费,支出,10,交易成功,124
        2026-12-09 01:02:00,Cafe,退款,收入,4,退款成功,125
        2026-12-09 01:02:00,Cafe,退款,收入,4,退款中,126
        """
        let doc = try CSVImportDocument(csv: csv)
        let input = StatementPreview.Input(mapping: CSVImportMapping(headers: doc.headers), accounts: ["CNY": account.id], rules: [:])
        let context = CSVImportContext(ledger: ledger, categories: [], accounts: [account])
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-08T23:59:00+08:00"))
        let tx = Transaction(type: .expense, amount: Money(minorUnits: 1000, currencyCode: "CNY"),
                              occurredAt: date, accountID: account.id, ledgerID: ledger.id, note: "Cafe")
        let expanded = try CSVImportDocument(csv: csv + "\n2026-12-09 01:05:00,Cafe,退款,收入,8,已退款,127")
        let combined = StatementPreview(input: input, document: expanded, context: context, existing: [tx])
        var refunds = StatementSelection()
        refunds.link(try XCTUnwrap(combined.proposals[4]?.first), line: 4)
        XCTAssertEqual(refunds.summary(for: combined.candidates).refundTotal?.minorUnits, 400)
        refunds.link(try XCTUnwrap(combined.proposals[6]?.first), line: 6)
        XCTAssertTrue(refunds.summary(for: combined.candidates).excessiveRefund)
        XCTAssertFalse(refunds.summary(for: combined.candidates).canImport)
        let preview = StatementPreview(input: input, document: doc, context: context, existing: [tx])
        XCTAssertEqual(Set(preview.proposals.keys), [2, 4])
        XCTAssertEqual(preview.skipped.map(\.line), [5])
        var selection = StatementSelection()
        XCTAssertEqual(selection.summary(for: preview.candidates).transactions.map(\.note), ["Other"])
        selection.toggle(preview.candidates[0])
        XCTAssertEqual(selection.summary(for: preview.candidates).transactions.count, 2)
        let option = try XCTUnwrap(preview.proposals[2]?.first)
        selection.link(option, line: 2)
        XCTAssertEqual(selection.summary(for: preview.candidates).transactions.count, 1)
        XCTAssertEqual(selection.summary(for: preview.candidates).resolutions.count, 1)
        selection.clearLinks()
        XCTAssertTrue(selection.summary(for: preview.candidates).resolutions.isEmpty)
        XCTAssertTrue(StatementPreview(input: input, document: doc, context: context, existing: [tx],
                                        deletedIDs: [tx.id]).proposals.isEmpty)
        XCTAssertTrue(WalletReconciliation(ledgerID: UUID(), records: [tx]).matches(option.incoming, kind: .payment).isEmpty)
        var linked = tx
        linked.walletDebit = option.incoming.id
        let later = StatementPreview(input: input, document: doc, context: context, existing: [linked])
        XCTAssertEqual(later.rows(for: .duplicate).map(\.line), [2])
    }
}
