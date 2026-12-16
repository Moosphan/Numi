import XCTest
import ZIPFoundation
@testable import NumiCore

final class WalletWorkbookTests: XCTestCase {
    private let order = "42000012345678901234567890"
    private let context = CSVImportContext(ledger: Ledger(name: "家", currencyCode: "CNY"), categories: [], accounts: [])

    private func data(_ sheets: [String], date1904: Bool = false) throws -> Data {
        let archive = try Archive(accessMode: .create)
        func add(_ path: String, _ xml: String) throws {
            let bytes = Data(xml.utf8)
            try archive.addEntry(with: path, type: .file, uncompressedSize: Int64(bytes.count),
                                 compressionMethod: .deflate) { offset, count in
                bytes.subdata(in: Int(offset)..<(Int(offset) + count))
            }
        }
        try add("xl/workbook.xml", "<workbook><workbookPr date1904=\"\(date1904 ? 1 : 0)\"/></workbook>")
        try add("xl/sharedStrings.xml", "<sst><si><r><t>咖</t></r><r><t>啡</t></r></si><si><t>\(order)</t></si></sst>")
        for (i, sheet) in sheets.enumerated() { try add("xl/worksheets/sheet\(i + 1).xml", sheet) }
        return try XCTUnwrap(archive.data)
    }

    private func sheet(wechat: Bool = true, status: String = "交易成功", date: String = "46000.5",
                       identifier: String = "<c t=\"s\"><v>1</v></c>") -> String {
        let fields = ["交易时间","交易对方","备注","收/支","金额(元)",wechat ? "当前状态" : "交易状态",
                      wechat ? "交易单号" : "交易订单号"]
        func text(_ value: String) -> String { "<c t=\"inlineStr\"><is><t>\(value)</t></is></c>" }
        return """
        <worksheet><sheetData><row r="1">\(text("账单说明"))</row>
        <row r="5">\(fields.map(text).joined())</row>
        <row r="8"><c r="A8"><v>\(date)</v></c><c r="B8" t="s"><v>0</v></c>
        <c r="D8" t="inlineStr"><is><t>支出</t></is></c><c><v>12.5</v></c>\(text(status))\(identifier)</row>
        </sheetData></worksheet>
        """
    }

    func testBothWalletsDeduplicateAgainstCSVAndKeepSparseColumns() throws {
        for wechat in [true, false] {
            let workbook = try CSVImportDocument(walletWorkbook: data(["<worksheet/>", sheet(wechat: wechat)]))
            let orderKey = wechat ? "交易单号" : "交易订单号"
            let csv = try CSVImportDocument(csv: """
            交易时间,交易对方,收/支,金额,交易状态,\(orderKey)
            2025-12-09 12:00:00,咖啡,支出,12.50,交易成功,\(order)
            """)
            let mapping = CSVImportMapping(headers: csv.headers)
            let entries = NumiCSVImporter.preview(document: csv, mapping: mapping, context: context).transactions
            let preview = NumiCSVImporter.preview(document: workbook, mapping: mapping, context: context, existing: entries)
            XCTAssertTrue(workbook.wallet)
            XCTAssertEqual(workbook.walletSource, wechat ? .wechat : .alipay)
            XCTAssertEqual(workbook.walletSource, csv.walletSource)
            XCTAssertEqual(workbook.format, .xlsx)
            XCTAssertEqual(csv.format, .csv)
            XCTAssertEqual(workbook.rows.first?.lineNumber, 8)
            XCTAssertEqual(workbook.rows.first?.values[5], "咖啡")
            XCTAssertTrue(preview.transactions.isEmpty)
            XCTAssertEqual(preview.matches.first?.kind, .duplicate)
        }
    }

    func testConflictingWorkbookRowsKeepOriginalSheetNumbers() throws {
        for wechat in [true, false] {
            let extra = """
            <row r="27"><c><v>46000.5</v></c><c t="s"><v>0</v></c>
            <c r="D27" t="inlineStr"><is><t>支出</t></is></c><c><v>19</v></c>
            <c t="inlineStr"><is><t>交易成功</t></is></c><c t="s"><v>1</v></c></row>
            """
            let xml = sheet(wechat: wechat).replacingOccurrences(of: "</sheetData>", with: extra + "</sheetData>")
            let doc = try CSVImportDocument(walletWorkbook: data([xml]))
            XCTAssertTrue(doc.rows.isEmpty)
            XCTAssertEqual(doc.skipped.map(\.lineNumber), [8, 27])
            XCTAssertEqual(doc.skipped.map(\.relatedLine), [27, 8])
        }
    }

    func testConflictingSpreadsheetHeaders() throws {
        let xml = sheet().replacingOccurrences(of: "备注", with: "金额（元）")
        XCTAssertThrowsError(try CSVImportDocument(walletWorkbook: data([xml]))) {
            XCTAssertEqual($0 as? WalletHeaderError, .duplicate(line: 5, column: .amount))
        }
    }

    func testSparseTrailingCellsAndUnexpectedValues() throws {
        let trailingHeader = "<c t=\"inlineStr\"><is><t>备注2</t></is></c>"
        let sparse = sheet().replacingOccurrences(of: "</row>\n<row r=\"8\"", with: trailingHeader + "</row>\n<row r=\"8\"")
        XCTAssertTrue(sparse.contains("备注2"))
        let doc = try CSVImportDocument(walletWorkbook: data([sparse]))
        XCTAssertEqual(doc.rows.first?.lineNumber, 8)
        let extra = sheet().replacingOccurrences(of: "</row>\n</sheetData>", with: "<c><v>567</v></c></row>\n</sheetData>")
        let review = try CSVImportDocument(walletWorkbook: data([extra]))
        XCTAssertTrue(review.rows.isEmpty)
        XCTAssertEqual(review.skipped.first?.code, .walletReview(.columns))
        XCTAssertEqual(review.skipped.first?.message, "")
    }

    func testDateSystemsAndUnsafeRows() throws {
        let windows = try CSVImportDocument(walletWorkbook: data([sheet()]))
        let mac = try CSVImportDocument(walletWorkbook: data([sheet(date: "44538.5")], date1904: true))
        XCTAssertEqual(windows.rows, mac.rows)
        for xml in [sheet(status: "已退款"), sheet(identifier: "<c><v>\(order)</v></c>"),
                    sheet(identifier: "<c t=\"inlineStr\"><is><t>4.20000123E+25</t></is></c>"),
                    sheet(identifier: "<c><f>1+1</f><v>2</v></c>")] {
            let review = try CSVImportDocument(walletWorkbook: data([xml]))
            XCTAssertTrue(review.rows.isEmpty)
            XCTAssertEqual(review.skipped.first?.lineNumber, 8)
        }
    }

    func testRejectsMalformedOrAmbiguousWorkbooks() throws {
        XCTAssertThrowsError(try CSVImportDocument(walletWorkbook: Data("broken".utf8)))
        for sheets in [["<worksheet/>"], [sheet(), sheet()], ["<!DOCTYPE book><worksheet/>"],
                       [sheet(identifier: "<c t=\"s\"><v>42</v></c>")]] {
            XCTAssertThrowsError(try CSVImportDocument(walletWorkbook: data(sheets)))
        }
    }
}
