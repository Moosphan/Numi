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
        guard let value = ReceiptPayment.price(in: rows) else { return nil }

        func match(_ pattern: String, _ text: String) -> String? {
            text.range(of: pattern, options: [.regularExpression, .caseInsensitive]).map { String(text[$0]) }
        }
        var vendor: String?
        var occurred: Date?
        let label = #"^(?:商户全称|交易对方|收款方|商家名称|店铺名称|收款商户|商户名称|商户|商家|店名|merchant)\s*[:：]?\s*"#
        let datePattern = #"20[0-9]{2}[-/年.][0-9]{1,2}[-/月.][0-9]{1,2}日?(?:\s+[0-9]{1,2}:[0-9]{2}(?::[0-9]{2})?)?"#
        func safeName(_ text: String) -> String? {
            guard (2...40).contains(text.count), text.contains(where: \.isLetter),
                  match(#"[0-9]{5}|[¥￥$@]|订单|支付|金额|银行|账户|交易|账单|付款|微信|零钱|商家|收款|完成|发票|优惠|合计|时间|收据|电话|total|receipt|https?://"#, text) == nil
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
            }
        }
        id = UUID()
        merchant = vendor ?? rows.prefix(5).compactMap(safeName).first ?? ""
        price = value
        date = occurred
        currency = has(["USD", "$"]) ? "USD" : has(["€","EUR"]) ? "EUR" : has(["CNY", "人民币","元","￥","微信","支付宝"]) ? "CNY" : nil
        payment = ReceiptPayment.method(in: rows)
        category = Self.categoryHint(content)
    }

    init(message: PaymentMessage) {
        id = UUID()
        merchant = message.merchant
        price = NSDecimalNumber(decimal: Decimal(message.amount.minorUnits) / Decimal(Money.scale(for: message.amount.currencyCode))).stringValue
        date = message.occurredAt
        category = message.category
        payment = message.payment
        currency = message.amount.currencyCode
    }

    static func categoryHint(_ content: String) -> String {
        func has(_ terms: [String]) -> Bool { terms.contains { content.localizedCaseInsensitiveContains($0) } }
        if has(["滴滴", "出行", "地铁", "打车", "taxi"]) { return "transport" }
        else if has(["美团", "饿了么", "餐", "咖啡", "食堂", "外卖", "coffee", "cafe"]) { return "dining" }
        else if has(["京东", "淘宝", "天猫", "拼多多", "超市", "便利店", "购物"]) { return "shopping" }
        else { return "other" }
    }

    public func isDuplicate(of row: Transaction, ledger: UUID, amount: Money, at day: Date,
                            calendar: Calendar = .current) -> Bool {
        row.ledgerID == ledger && row.loanID == nil && row.type == .expense && row.amount == amount &&
            (calendar.isDate(day, inSameDayAs: row.occurredAt) || abs(day.timeIntervalSince(row.occurredAt)) <= 300)
    }
}
