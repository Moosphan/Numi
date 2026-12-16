import XCTest
@testable import NumiCore

final class StatementFileTests: XCTestCase {
    private let header = "交易时间,交易对方,收/支,交易状态,交易订单号,金额"
    private let row = "2026-12-01 08:30:00,小满花店,支出,交易成功,000123,18.50"

    func testWalletIdentityAndAmountAcrossEncodings() throws {
        let csv = header + "\r\n" + row
        let legacy = try XCTUnwrap(Data(base64Encoded: "vbvS18qxvOQsvbvS17bUt70sytUv1qcsvbvS19e0zKwsvbvS17aptaW6xSy98LbuDQoyMDI2LTEyLTAxIDA4OjMwOjAwLNChwvq7qLXqLNans/YsvbvS17PJuaYsMDAwMTIzLDE4LjUw"))
        let fixtures = [
            Data(csv.utf8), Data([0xef, 0xbb, 0xbf]) + Data(csv.utf8), legacy,
            Data([0xff, 0xfe]) + (try XCTUnwrap(csv.data(using: .utf16LittleEndian))),
            Data([0xfe, 0xff]) + (try XCTUnwrap(csv.data(using: .utf16BigEndian)))
        ]
        let expected = try CSVImportDocument(csv: csv)
        for bytes in fixtures {
            let doc = try CSVImportDocument(statementData: bytes, format: .csv)
            XCTAssertEqual(doc.walletSource, .alipay)
            XCTAssertEqual(doc.format, .csv)
            XCTAssertEqual(doc.rows.first?.values[5], "小满花店")
            XCTAssertEqual(doc.rows.first?.values[2], "18.50")
            XCTAssertEqual(doc, expected)
        }
    }

    func testEmptyAndDamagedFilesDoNotReachMapping() throws {
        for text in ["", " \r\n", "type,amount\n", header] {
            XCTAssertThrowsError(try CSVImportDocument(statementData: Data(text.utf8), format: .csv)) {
                XCTAssertEqual($0 as? StatementFileError, .empty)
            }
        }
        for bytes: [UInt8] in [[0xff, 0xfe, 0x41], [0xef, 0xbb, 0xbf, 0xc4, 0xe3],
                               [0x50, 0x4b, 3, 4], [0x30, 0, 0x0a, 0x30]] {
            XCTAssertThrowsError(try CSVImportDocument(statementData: Data(bytes), format: .csv)) {
                XCTAssertEqual($0 as? StatementFileError, .encoding)
            }
        }
        XCTAssertThrowsError(try CSVImportDocument(statementData: Data(row.utf8), format: .xlsx)) {
            XCTAssertEqual($0 as? WalletWorkbookError, .damaged)
        }
    }

    func testFileReadPreservesAllSkippedRowsAndDoesNotRequireSecurityScopeForLocalFiles() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".CSV")
        defer { try? FileManager.default.removeItem(at: url) }
        let csv = header + "\n" + row.replacingOccurrences(of: "交易成功", with: "退款")
        try Data(csv.utf8).write(to: url)
        let doc = try CSVImportDocument(statementURL: url)
        XCTAssertTrue(doc.rows.isEmpty)
        XCTAssertEqual(doc.skipped.first?.code, .walletReview(.refund))
        XCTAssertThrowsError(try CSVImportDocument(statementURL: url.appendingPathExtension("tmp"))) {
            XCTAssertEqual($0 as? StatementFileError, .unsupportedFormat)
        }
        try FileManager.default.removeItem(at: url)
        XCTAssertThrowsError(try CSVImportDocument(statementURL: url)) {
            XCTAssertEqual($0 as? StatementFileError, .unreadable)
        }
    }
}
