import XCTest
import NumiCore
@testable import NumiAppUI

final class StatementSelectionTests: XCTestCase {
    private func preview(_ text: String, existing: [NumiCore.Transaction] = []) throws -> CSVImportResult {
        let doc = try CSVImportDocument(csv: text)
        return NumiCSVImporter.preview(document: doc, mapping: CSVImportMapping(headers: doc.headers),
            context: CSVImportContext(ledger: Ledger(name: "Daily", currencyCode: "CNY"), categories: [], accounts: []),
            existing: existing)
    }

    func testOnlyExplicitlySelectedSimilarRowsCanBeImported() throws {
        let id = UUID()
        let result = try preview("""
        id,type,amount,date,note
        \(id),expense,2,2026-01-02,Cafe
        \(id),expense,2,2026-01-02,Cafe
        \(id),expense,3,2026-01-02,Cafe
        ,expense,2,2026-01-02,Cafe
        ,expense,?,2026-01-02,Cafe
        ,expense,5,2026-01-02,"First
        Second"
        ,income,8,2026-01-02,Refund
        """)
        XCTAssertEqual(result.candidates.map(\.line), [2, 5, 7, 9])
        XCTAssertEqual(result.matches.map(\.kind), [.duplicate, .conflict, .similar])
        var selection = StatementSelection()
        XCTAssertEqual(selection.summary(for: result.candidates).transactions, result.transactions)
        selection.clear()
        XCTAssertTrue(selection.summary(for: result.candidates).transactions.isEmpty)
        selection.toggle(result.candidates[1])
        let selected = selection.summary(for: result.candidates)
        XCTAssertEqual(selected.transactions, [result.matches[2].transaction])
        XCTAssertEqual(selected.totals.map(\.amount.minorUnits), [200])
        selection.reset()
        XCTAssertFalse(selection.includes(result.candidates[1]))
        XCTAssertEqual(selection.summary(for: result.candidates).transactions, result.transactions)
    }

    func testSelectionPastTwentyUsesSourceLinesAcrossPreviews() throws {
        let fields = "type,amount,note\n"
        let rows = (1...26).map { "expense,\($0),Item \($0)" }.joined(separator: "\n")
        let result = try preview(fields + rows)
        var selection = StatementSelection()
        selection.toggle(result.candidates[20])
        let revised = try preview(fields + rows)
        let chosen = selection.summary(for: revised.candidates)
        XCTAssertEqual(chosen.transactions.count, 25)
        XCTAssertFalse(chosen.transactions.contains { $0.note == "Item 21" })
        XCTAssertEqual(chosen.totals.first?.amount.minorUnits, 33000)
        XCTAssertEqual(chosen.transactions.last?.id, revised.transactions.last?.id)
    }

    func testNeverMergeDirectionsOrCurrenciesAndRecoverFromOverflow() throws {
        let result = try preview("""
        type,amount,currency
        expense,3,USD
        income,2,USD
        expense,4,CNY
        expense,5,USD
        expense,92233720368547758.07,CNY
        """)
        var selection = StatementSelection()
        XCTAssertTrue(selection.summary(for: result.candidates).overflow)
        selection.toggle(result.candidates[4])
        let summary = selection.summary(for: result.candidates)
        XCTAssertFalse(summary.overflow)
        XCTAssertEqual(summary.totals.map(\.amount.currencyCode), ["CNY", "USD", "USD"])
        XCTAssertEqual(summary.totals.map(\.type), [.expense, .expense, .income])
        XCTAssertEqual(summary.totals.map(\.amount.minorUnits), [400, 800, 200])
    }

    func testWalletSkipsAreNeverSelectable() throws {
        let text = """
        报表
        交易时间,交易对方,交易类型,收/支,金额(元),当前状态,交易单号
        2026-01-03 12:11:00,Cafe,消费,支出,8,支付成功,A123
        2026-01-03 12:11:00,Shop,退款,收入,8,已退款,A124
        2026-01-03 12:11:00,Cafe,消费,支出,8,支付成功,A123
        """
        let result = try preview(text)
        XCTAssertEqual(result.candidates.map(\.line), [3])
        XCTAssertEqual(result.errors.map(\.lineNumber), [4])
        XCTAssertEqual(result.matches.map(\.line), [5])
        XCTAssertTrue(try preview(text, existing: result.transactions).candidates.isEmpty)
    }
}
