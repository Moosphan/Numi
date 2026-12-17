import XCTest
import NumiCore

final class ReceiptTests: XCTestCase {
    func testPlatformHintsAndPaidAmountBeatItemsDiscountBalanceAndOrderNumber() throws {
        for (source, kind) in [("微信支付", "other"), ("支付宝", "other"), ("美团", "dining"), ("饿了么", "dining"),
                               ("淘宝", "shopping"), ("京东", "shopping"), ("拼多多", "shopping"), ("滴滴出行", "transport"),
                               ("银行", "other")] {
            let item = try XCTUnwrap(ReceiptCapture(lines: [source, "商户名称：北门小店", "订单号 2026120956450001",
                "￥39.80", "优惠 ¥10", "实付金额", "￥29.80", "账户余额 ￥129.80", "2026年12月09日 18:45:10"]))
            XCTAssertEqual(item.merchant, "北门小店")
            XCTAssertEqual(item.category, kind)
            XCTAssertEqual(item.price, "29.80")
            XCTAssertEqual(Calendar.current.component(.hour, from: try XCTUnwrap(item.date)), 18)
            let encoded = try JSONEncoder().encode(item)
            XCTAssertFalse(String(decoding: encoded, as: UTF8.self).contains("2026120956450001"))
            XCTAssertEqual(try JSONDecoder().decode(ReceiptCapture.self, from: encoded), item)
        }
    }

    func testPaperReceiptAndDuplicateScope() throws {
        let item = try XCTUnwrap(ReceiptCapture(lines: ["Garden Cafe", "RECEIPT", "Coffee", "TOTAL 18.50", "Cash"]))
        XCTAssertEqual(item.payment, .cash)
        XCTAssertEqual(item.category, "dining")
        XCTAssertEqual(item.merchant, "Garden Cafe")
        let money = try Money(decimalString: item.price, currencyCode: "CNY")
        let expense = Transaction(type: .expense, amount: money)
        XCTAssertTrue(item.isDuplicate(of: expense, ledger: expense.ledgerID, amount: money, at: expense.occurredAt))
        XCTAssertFalse(item.isDuplicate(of: expense, ledger: UUID(), amount: money, at: expense.occurredAt))
        XCTAssertFalse(item.isDuplicate(of: expense, ledger: expense.ledgerID, amount: money,
                                        at: expense.occurredAt.addingTimeInterval(172800)))
    }

    func testRejectsAmbiguousOrFailedPayments() throws {
        for line in ["交易失败", "支付失败", "未支付", "待付款", "退款成功", "已取消"] {
            XCTAssertNil(ReceiptCapture(lines: [line, "实付￥12.98"]))
        }
        for line in ["订单号 1251855858454", "余额 188.88", "合计 127.129", "合计 1,23", "¥0.00", "优惠 ￥8"] {
            XCTAssertNil(ReceiptCapture(lines: [line]), line)
        }
        let item = try XCTUnwrap(ReceiptCapture(lines: ["支付宝","信用卡", "实付 ¥1,208.09"]))
        XCTAssertEqual(item.payment, .creditCard)
        XCTAssertEqual(item.price, "1208.09")
    }
}
