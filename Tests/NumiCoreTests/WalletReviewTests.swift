import XCTest
@testable import NumiCore

final class WalletReviewTests: XCTestCase {
    private func statement(_ rows: String) throws -> CSVImportDocument {
        try CSVImportDocument(csv: "说明\n交易时间,交易对方,交易类型,收/支,金额(元),当前状态,交易单号\n" + rows)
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
