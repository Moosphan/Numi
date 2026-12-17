import Foundation

/// Only structured fields cross the app group boundary. Images and raw OCR text never do.
public struct ReceiptCapture: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public let merchant: String
    public let price: String
    public let date: Date?
    public let category: String
    public let payment: AccountType?
    public let currency: String?

    public init?(lines: [String], calendar: Calendar = .current) {
        let rows = lines.prefix(300).map { String($0.prefix(180)).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let content = rows.joined(separator: "\n")
        func has(_ terms: [String]) -> Bool { terms.contains { content.localizedCaseInsensitiveContains($0) } }
        guard !has(["交易关闭", "交易失败", "支付失败", "待付款", "退款成功", "已全额退款", "已取消", "未支付"]) else { return nil }

        func match(_ pattern: String, _ text: String) -> String? {
            text.range(of: pattern, options: [.regularExpression, .caseInsensitive]).map { String(text[$0]) }
        }
        var best = 0
        var value = ""
        var vendor: String?
        var occurred: Date?
        let label = #"^(?:商户全称|交易对方|收款方|商家名称|店铺名称|收款商户|商户名称|商户|店名|merchant)\s*[:：]?\s*"#
        let total = #"实付(?:金额|款)?|实际支付|实际付款|付款金额|支付金额|交易金额|扣款金额|订单实付|实收|实扣|amount paid|grand total"#
        let number = #"(?<![0-9.,])(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]{1,8})(?:\.[0-9]{1,2})?(?![0-9.,])"#
        let datePattern = #"20[0-9]{2}[-/年.][0-9]{1,2}[-/月.][0-9]{1,2}日?(?:\s+[0-9]{1,2}:[0-9]{2}(?::[0-9]{2})?)?"#
        func safeName(_ text: String) -> String? {
            guard (2...40).contains(text.count), text.contains(where: \.isLetter),
                  match(#"[0-9]{5}|[¥￥$@]|订单|支付|金额|银行|账户|交易|发票|优惠|合计|时间|收据|电话|total|receipt|https?://"#, text) == nil
            else { return nil }
            return text
        }
        for (i, row) in rows.enumerated() {
            let next = rows.indices.contains(i + 1) ? rows[i+1] : ""
            if let prefix = match(label, row) {
                let name = String(row.dropFirst(prefix.count))
                vendor = safeName(name.isEmpty ? next : name) ?? vendor
            }
            if occurred == nil, let stamp = match(datePattern, row) {
                let fields = stamp.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
                if fields.count >= 3 {
                    let components = DateComponents(year: fields[0], month: fields[1], day: fields[2],
                        hour: fields.count > 3 ? fields[3] : 12, minute: fields.count > 4 ? fields[4] : 0,
                        second: fields.count > 5 ? fields[5] : 0)
                    if components.isValidDate(in: calendar) { occurred = calendar.date(from: components) }
                }
                continue
            }
            guard match(#"余额|优惠|找零|折扣|积分|订单号|流水号|卡号|手续费|原价|立减|配送费|subtotal|discount|change|balance"#, row) == nil else { continue }
            let rank: Int
            if match(total, row) != nil { rank = 4 }
            else if match(#"合计|总计|应付|小计金额|总金额|\btotal\b"#, row) != nil { rank = 3 }
            else if match(#"^[+\-−]?\s*[¥￥$€]|^[\-−]\s*[0-9]+\.[0-9]{2}$"#, row) != nil { rank = 2 }
            else { continue }
            guard rank > best else { continue }
            let raw = match(number, row) ?? (rank > 2 && match(#"^[\-−¥￥$€\s]*[0-9]"#, next) != nil &&
                 match(datePattern, next) == nil ? match(number, next) : nil)
            guard let raw, let money = try? Money(decimalString: raw.replacingOccurrences(of: ",", with: ""), currencyCode: "CNY"),
                  money.minorUnits > 0 else { continue }
            best = rank
            value = raw.replacingOccurrences(of: ",", with: "")
        }
        guard !value.isEmpty else { return nil }
        id = UUID()
        merchant = vendor ?? rows.prefix(5).compactMap(safeName).first ?? ""
        price = value
        date = occurred
        currency = has(["USD", "$"]) ? "USD" : has(["€","EUR"]) ? "EUR" : has(["CNY", "人民币","元","￥","微信","支付宝"]) ? "CNY" : nil
        if has(["信用卡", "贷记卡"]) { payment = .creditCard }
        else if has(["储蓄卡", "借记卡", "银行卡", "银行"]) { payment = .debitCard }
        else if has(["微信", "零钱", "WeChat"]) { payment = .wechat }
        else if has(["支付宝", "花呗", "Alipay"]) { payment = .alipay }
        else if has(["现金", "cash"]) { payment = .cash }
        else { payment = nil }
        if has(["滴滴", "出行", "地铁", "打车", "taxi"]) { category = "transport" }
        else if has(["美团", "饿了么", "餐", "咖啡", "食堂", "外卖", "coffee", "cafe"]) { category = "dining" }
        else if has(["京东", "淘宝", "天猫", "拼多多", "超市", "便利店", "购物"]) { category = "shopping" }
        else { category = "other" }
    }

    public func isDuplicate(of row: Transaction, ledger: UUID, amount: Money, at day: Date,
                            calendar: Calendar = .current) -> Bool {
        row.ledgerID == ledger && row.loanID == nil && row.type == .expense && row.amount == amount &&
            (calendar.isDate(day, inSameDayAs: row.occurredAt) || abs(day.timeIntervalSince(row.occurredAt)) <= 300)
    }
}
