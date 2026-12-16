import XCTest
@testable import NumiCore

final class WalletReviewTests: XCTestCase {
    private func statement(_ rows: String) throws -> CSVImportDocument {
        try CSVImportDocument(csv: "说明\n交易时间,交易对方,交易类型,收/支,金额(元),当前状态,交易单号\n" + rows)
    }

    private let payment = "2026-01-03 12:11:00,Cafe,餐饮,支出,12,支付成功,A123"

    func testDisputedOrderCannotBeSelectedInEitherOrder() throws {
        let context = CSVImportContext(ledger: Ledger(name: "Test", currencyCode: "CNY"), categories: [], accounts: [])
        for (field, replacement) in [(",12,", ",15,"), ("支出", "收入"), ("12:11", "12:12"), ("Cafe", "Shop"),
                                     ("支付成功", "已部分退款￥1.00"), ("支付成功", "已关闭"), ("餐饮", "转账"),
                                     (",12,", ",12.345,")] {
            let changed = payment.replacingOccurrences(of: field, with: replacement)
            let other = payment.replacingOccurrences(of: "A123", with: "A456")
            for group in [[payment, payment, changed], [changed, payment, payment]] {
                let doc = try statement((group + [other]).joined(separator: "\n"))
                XCTAssertEqual(doc.rows.map(\.lineNumber), [6], replacement)
                XCTAssertEqual(doc.skipped.map(\.lineNumber), [3, 4, 5])
                let result = NumiCSVImporter.preview(document: doc, mapping: CSVImportMapping(headers: doc.headers),
                                                     context: context, keepLines: [3, 4, 5])
                XCTAssertEqual(result.candidates.map(\.line), [6])
                XCTAssertEqual(result.transactions.count, 1)
            }
        }
    }

    func testConflictReferencesAnIncompatibleLineAndKeepsRefundReason() throws {
        let other = payment.replacingOccurrences(of: ",12,", with: ",14,")
        let doc = try statement([payment, payment, other, other].joined(separator: "\n"))
        XCTAssertEqual(doc.skipped.map(\.relatedLine), [6, 6, 3, 3])
        XCTAssertTrue(doc.skipped.allSatisfy { $0.code == .walletReview(.orderConflict) && $0.message == "Cafe" })
        let refund = payment.replacingOccurrences(of: "支付成功", with: "已部分退款￥1.00")
        let adjusted = try statement(refund + "\n" + payment)
        XCTAssertEqual(adjusted.skipped.map(\.code), [.walletReview(.refund), .walletReview(.orderConflict)])
        XCTAssertEqual(adjusted.skipped.map(\.relatedLine), [nil, 3])
    }

    func testEquivalentPricesStillDeduplicateAndHistoryStaysIntact() throws {
        let context = CSVImportContext(ledger: Ledger(name: "Test", currencyCode: "CNY"), categories: [], accounts: [])
        let first = payment.replacingOccurrences(of: ",12,", with: ",1200,")
        let second = payment.replacingOccurrences(of: ",12,", with: ",\"￥1,200.00\",")
        let doc = try statement(first + "\n" + second)
        let mapping = CSVImportMapping(headers: doc.headers)
        let original = NumiCSVImporter.preview(document: doc, mapping: mapping, context: context)
        XCTAssertEqual(original.transactions.count, 1)
        XCTAssertEqual(original.matches.map(\.kind), [.duplicate])
        let updated = try statement(payment + "\n" + first)
        let check = NumiCSVImporter.preview(document: updated, mapping: mapping, context: context, existing: original.transactions)
        XCTAssertTrue(check.transactions.isEmpty)
        XCTAssertEqual(check.errors.map(\.lineNumber), [3, 4])
        XCTAssertEqual(original.transactions.first?.amount.minorUnits, 120000)
    }

    private let header = "交易时间,交易对方,收/支,交易状态,交易订单号,金额"
    private let row = "2026-01-03 12:11:00,Cafe,支出,交易成功,A123,12.00"

    func testAmbiguousWalletColumnsAndAppendedStatementsAreRejected() throws {
        for alias in ["金额", " 金额（元） ", "金额(元)", "交易单号", "当前状态", "收/支", "交易时间", "交易对方"] {
            XCTAssertThrowsError(try CSVImportDocument(csv: "说明\n\(header),\(alias)\n\(row),99"))
        }
        let next = header.replacingOccurrences(of: "交易订单号", with: "交易单号")
        XCTAssertThrowsError(try CSVImportDocument(csv: "\(header)\n\(row)\n\(next)\n\(row)")) {
            XCTAssertEqual($0 as? WalletHeaderError, .multiple(line: 3))
        }
    }

    func testMissingWalletColumnsDoNotFallBackToGenericMapping() throws {
        let names = header.components(separatedBy: ",")
        for omitted in names {
            let damaged = names.filter { $0 != omitted }.joined(separator: ",")
            XCTAssertThrowsError(try CSVImportDocument(csv: "\(damaged)\n\(row)"), omitted)
        }
        XCTAssertThrowsError(try CSVImportDocument(csv: "说明\n交易时间,交易对方,收/支,交易状态,金额")) {
            XCTAssertEqual($0 as? WalletHeaderError, .missing(line: 2, column: .order))
        }
        let generic = try CSVImportDocument(csv: "交易时间,交易对方,金额\nToday,Cafe,12")
        XCTAssertFalse(generic.wallet)
    }

    func testSplitAmountAndShortRowsCannotBeImportedOrLeakMisalignedValues() throws {
        let split = row.replacingOccurrences(of: "12.00", with: "1,234.56")
        let other = row.replacingOccurrences(of: "A123", with: "A456")
        let text = [header + ",", split, other + ",,", "2026-01-03 12:11:00,A999999,支出,交易成功,30"].joined(separator: "\n")
        let doc = try CSVImportDocument(csv: text)
        XCTAssertEqual(doc.rows.map(\.lineNumber), [3])
        XCTAssertEqual(doc.skipped.map(\.lineNumber), [2, 4])
        XCTAssertTrue(doc.skipped.allSatisfy { $0.message.isEmpty })
        XCTAssertEqual(doc.skipped.map(\.code), [.walletReview(.columns), .walletReview(.columns)])
        let one = row.replacingOccurrences(of: "12.00", with: "1")
        let sameOrder = try CSVImportDocument(csv: "\(header)\n\(one)\n\(split)")
        XCTAssertTrue(sameOrder.rows.isEmpty)
        XCTAssertEqual(sameOrder.skipped.first?.relatedLine, 3)
    }

    func testQuotedAmountsAndPhysicalLinesAcrossLineEndings() throws {
        let quoted = row.replacingOccurrences(of: "12.00", with: "\"1,234.56\"")
        for separator in ["\r", "\r\n", "\n"] {
            let multiline = quoted.replacingOccurrences(of: "Cafe", with: "\"Cafe,\(separator)\"\"A\"\"\"")
            let doc = try CSVImportDocument(csv: [header, multiline, "wrong,columns"].joined(separator: separator))
            XCTAssertEqual(doc.rows.first?.values[2], "1234.56")
            XCTAssertEqual(doc.rows.first?.values[5], "Cafe,\n\"A\"")
            XCTAssertEqual(doc.skipped.first?.lineNumber, 4)
        }
    }

    func testCharactersAfterClosingQuoteCannotSilentlyChangeAmount() throws {
        let broken = row.replacingOccurrences(of: "12.00", with: "\"12\"3")
        XCTAssertThrowsError(try CSVImportDocument(csv: "\(header)\n\(broken)")) {
            XCTAssertEqual($0 as? CSVImportDocumentError, .malformedQuotedField(line: 2))
        }
        XCTAssertThrowsError(try CSVImportDocument(csv: "type,amount,note\nexpense,1,\"Cafe\nBook")) {
            XCTAssertEqual($0 as? CSVImportDocumentError, .unterminatedQuotedField(line: 2))
        }
        let valid = try CSVImportDocument(csv: "type,amount,note\nexpense,\"12\" \t,\"Cafe, Book\"")
        XCTAssertEqual(valid.rows.first?.values, ["expense", "12", "Cafe, Book"])
    }

    func testMisplacedSeparatorsAndCurrencySignsAreNotSilentlyRemoved() throws {
        let rows = ["1,25", "12,3,456", "1¥2", "￥¥6", "1.1,2", "0", "-1", "12.345", "1.３"]
        for value in rows {
            let doc = try statement("2026-01-03 12:11:00,Cafe,餐饮,支出,\"\(value)\",支付成功,A123")
            XCTAssertTrue(doc.rows.isEmpty, value)
            XCTAssertEqual(doc.skipped.first?.lineNumber, 3, value)
        }
    }

    func testDamagedOrderNumbersNeverBecomeNewTransactions() throws {
        for order in ["", "-", "/", "1.123E+19", "000123.0", "12 34", "123456e000"] {
            let doc = try statement("2026-01-03 12:11:00,Cafe,餐饮,支出,12.30,支付成功,\(order)")
            XCTAssertTrue(doc.rows.isEmpty, order)
        }
    }

    func testValidThousandsAndPaddedTextOrdersPreserveValueAndIdentity() throws {
        let a = try statement("2026-01-03 12:11:00,Cafe,餐饮,支出,\"￥ 1,234,567.89\",支付成功,00012345\t")
        let b = try statement("2026-01-03 12:11:00,Cafe,餐饮,支出,1234567.89,支付成功,00012345")
        XCTAssertEqual(a.rows, b.rows)
        XCTAssertEqual(a.rows.first?.values[2], "1234567.89")
    }

    func testReviewExplainsEachSkippedLineWithoutPublishingOrderOrRefundAmount() throws {
        let doc = try statement("""
        2026-01-03 12:11:00,Cafe,消费,支出,8,已退款￥8.00,A123
        2026-01-03 12:11:00,Cafe,转账,支出,8,支付成功,A123
        2026-01-03 12:11:00,Cafe,消费,支出,8,已关闭,A123
        2026-01-03 12:11:00,Cafe,消费,其他,8,支付成功,A123
        2026-01-03 12:11:00,Cafe,消费,支出,8,支付成功,
        2026-02-30 12:11:00,Cafe,消费,支出,8,支付成功,A123
        2026-01-03 12:11:00,Cafe,消费,支出,-8,支付成功,A123
        """)
        XCTAssertEqual(doc.skipped.map(\.code), [.walletReview(.refund), .walletReview(.transfer),
            .walletReview(.status), .walletReview(.direction), .walletReview(.order),
            .walletReview(.date), .walletReview(.amount)])
        XCTAssertEqual(doc.skipped.map(\.lineNumber), Array(3...9))
        XCTAssertTrue(doc.skipped.allSatisfy { $0.message == "Cafe" })
    }
}
