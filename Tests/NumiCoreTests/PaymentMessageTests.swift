import XCTest
import NumiCore

final class PaymentMessageTests: XCTestCase {
    func testBankSeparatesBalanceTimestampCardAndAmount() throws {
        let input = "【招商银行】您尾号1234的储蓄卡于12月18日09:15在北门咖啡消费人民币28.00元，余额189.00元。"
        for source in [PaymentSource.sms, .bank] {
            let payment = try XCTUnwrap(PaymentMessage(input, source: source))
            XCTAssertEqual(payment.lastFour, "1234")
            XCTAssertEqual(payment.payment, .debitCard)
            XCTAssertEqual(payment.amount, Money(minorUnits: 2800, currencyCode: "CNY"))
            XCTAssertEqual(payment.merchant, "北门咖啡")
            XCTAssertEqual(payment.category, "dining")
            XCTAssertEqual(Calendar.current.component(.minute, from: try XCTUnwrap(payment.occurredAt)), 15)
        }
        let other = try XCTUnwrap(PaymentMessage("尾号9876信用卡消费USD1,208.90【建设银行】", source: .sms))
        XCTAssertEqual(other.amount, Money(minorUnits: 120890, currencyCode: "USD"))
        XCTAssertNil(other.occurredAt)
        XCTAssertEqual(other.payment, .creditCard)
    }

    func testWalletLayoutsAndExplicitFunding() throws {
        let wechat = try XCTUnwrap(PaymentMessage("微信支付\n支付成功￥28.00，商户：北门咖啡，支付方式：零钱", source: .wechat))
        XCTAssertEqual(wechat.merchant, "北门咖啡")
        XCTAssertEqual(wechat.payment, .wechat)
        let ali = try XCTUnwrap(PaymentMessage("支付宝 你已向北门咖啡付款28元，付款方式：招商银行储蓄卡(5678)", source: .alipay))
        XCTAssertEqual(ali.payment, .debitCard)
        XCTAssertEqual(ali.lastFour, "5678")
        XCTAssertEqual(ali.amount.minorUnits, 2800)
        let bare = try XCTUnwrap(PaymentMessage("支付宝：你已向北门咖啡付款18.90元。", source: .alipay))
        XCTAssertNil(bare.payment)
        XCTAssertFalse(bare.canMatchAccount)
    }

    func testMultilineNotificationAndTrailingBankSignature() throws {
        let message = "支付宝\n支付成功￥28.00\n商户：北门咖啡\n付款方式：花呗\n交易时间：2026-12-18 09:15"
        let result = try XCTUnwrap(PaymentMessage(message, source: .alipay))
        XCTAssertNotNil(result.occurredAt)
        XCTAssertEqual(result.merchant, "北门咖啡")
        XCTAssertFalse(ReceiptScan(message: result).reliable)
        XCTAssertNil(PaymentMessage(message + "，付款方式：余额", source: .alipay))
        let sms = "尾号1234储蓄卡消费28元，余额189元。【招商银行】"
        XCTAssertEqual(PaymentMessage(sms, source: .sms)?.amount.minorUnits, 2800)
    }

    func testRejectsCredentialsChatsAmbiguityAndNonExpenses() {
        for bad in ["验证码123456", "请及时还款", "支付失败", "退款成功", "动态码1234",
                    "请点击", "积分到账", "取消", "http://example.org", "优惠", "扣款8元", "取现"] {
            XCTAssertNil(PaymentMessage("【招商银行】尾号1234信用卡消费人民币22.00元，" + bad, source: .sms), bad)
        }
        for bad in ["【招商银行】尾号1234信用卡余额123.00元", "【某银行】尾号5678账户消费0元",
                    "【某银行】尾号1234账户消费美元0.50元", "【某银行】尾号1234账户消费9.999元",
                    "【某银行】尾号1234账户消费19元 20元", "尾号1234消费18元",
                    "【某银行】尾号1234账户于13月45日19:55消费19元", "【某银行】尾号1234账户消费18",
                    "【某银行】尾号1234卡消费128.12.18 09:15元", "【某银行】尾号1234卡消费123,456,789元",
                    "【某银行】尾号1234卡消费28元，商户：北门咖啡实付20元",
                    "【某银行】尾号1234账户于2025-02-29 09:15消费19元"] {
            XCTAssertNil(PaymentMessage(bad, source: .sms), bad)
        }
        for bad in ["小张：微信支付 付款成功18元", "微信支付 收款18元", "微信支付 你付了18元",
                    "微信支付 付款成功18元，商户：张三123456", "支付宝 已向餐厅付款18元", "支付成功￥18"] {
            XCTAssertNil(PaymentMessage(bad, source: .wechat), bad)
        }
    }

    func testNewYearAndProvidedDate() throws {
        let cal = Calendar(identifier: .gregorian)
        let now = try XCTUnwrap(cal.date(from: DateComponents(year: 2027, month: 1, day: 1)))
        let value = try XCTUnwrap(PaymentMessage("【测试银行】尾号1234卡于12月31日23:59消费12元",
                                                  source: .bank, now: now, calendar: cal))
        XCTAssertEqual(value.occurredAt, now.addingTimeInterval(-60))
        XCTAssertEqual(PaymentMessage("微信支付 付款成功12元", source: .wechat, receivedAt: now)?.occurredAt, now)
    }
}
