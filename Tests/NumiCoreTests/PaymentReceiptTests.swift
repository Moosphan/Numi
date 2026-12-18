import XCTest
import NumiCore

final class PaymentReceiptTests: XCTestCase {
    func testWeChatPrefersNetPaymentOverGrossAndDiscount() throws {
        let receipt = try XCTUnwrap(ReceiptCapture(lines: [
            "微信支付", "支付成功", "交易金额 ￥35.00", "商家", "北门咖啡",
            "优惠金额", "¥7.00", "实际支付", "￥", "28.00", "支付方式", "零钱"
        ]))
        XCTAssertEqual(receipt.merchant, "北门咖啡")
        XCTAssertEqual(receipt.price, "28.00")
        XCTAssertEqual(receipt.payment, .wechat)
        XCTAssertEqual(receipt.category, "dining")
    }

    func testAlipayUsesExplicitChannelInsteadOfMarketingAndMerchantBank() throws {
        let receipt = try XCTUnwrap(ReceiptCapture(lines: [
            "支付宝", "交易成功", "-35.00", "交易对方：森林餐厅", "付款方式：招商银行储蓄卡(1234)",
            "信用卡优惠", "实付金额：¥28.00（已优惠7.00元）", "余额 ¥300"
        ]))
        XCTAssertEqual(receipt.price, "28.00")
        XCTAssertEqual(receipt.payment, .debitCard)
        XCTAssertEqual(receipt.merchant, "森林餐厅")
        XCTAssertEqual(receipt.currency, "CNY")
    }

    func testConflictingNetAmountsAreNotResolvedByReadOrder() {
        for values in [["实付 ¥28.00", "实际付款 35元"], ["实际付款 35元", "实付 ¥28.00"]] {
            XCTAssertNil(ReceiptCapture(lines: ["微信支付", "交易金额 40.00"] + values))
        }
        XCTAssertEqual(ReceiptCapture(lines: ["实付 28", "实际付款 28.00"])?.price, "28")
    }

    func testRejectsInvalidNetAmountInsteadOfFallingBackToGross() {
        for lines in [["实付 0.00"], ["实付", "支付方式"], ["实际支付", "2026-12-15"],
                      ["实付 ¥1.234"], ["实际支付", "6222020000000000"], ["实付 10.00 20.00"]] {
            XCTAssertNil(ReceiptCapture(lines: ["支付宝", "交易金额 88.00"] + lines), lines.description)
        }
    }

    func testRejectsIncomingRefundAndPendingWalletPages() {
        for state in ["收款成功", "转账收入", "退款中", "退款完成", "已退款", "等待付款", "支付中", "交易已关闭", "付款失败", "已撤销", "交易成功\n+28.00"] {
            XCTAssertNil(ReceiptCapture(lines: ["支付宝"] + state.components(separatedBy: "\n") + ["交易金额 28.00"]), state)
        }
    }

    func testBareDecimalRequiresAdjacentSuccessLabel() {
        XCTAssertEqual(ReceiptCapture(lines: ["微信支付", "支付成功", "28.00", "北门咖啡", "信用卡优惠"])?.payment, .wechat)
        XCTAssertEqual(ReceiptCapture(lines: ["支付宝", "交易成功", "28.00元"])?.price, "28.00")
        XCTAssertNil(ReceiptCapture(lines: ["支付宝", "订单编号", "28.00"]))
        XCTAssertNil(ReceiptCapture(lines: ["微信支付", "交易金额 ＋28.00", "实付 28.00"]))
    }

    func testSplitDiscountAndBalanceAreNeverUsedAsPayment() {
        XCTAssertNil(ReceiptCapture(lines: ["微信支付", "优惠", "¥8.00", "余额", "¥120.00"]))
        XCTAssertNil(ReceiptCapture(lines: ["微信支付", "支付成功", "¥35.00", "¥28.00"]))
        XCTAssertEqual(ReceiptCapture(lines: ["支付宝", "账单详情", "-19.90", "付款方式", "余额", "银行卡优惠"])?.payment, .alipay)
    }
}
