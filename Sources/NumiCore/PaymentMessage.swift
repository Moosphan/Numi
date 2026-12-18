import Foundation
import CryptoKit

/// The user selects a matching system trigger. The action cannot attest the sender.
public enum PaymentSource: String, Codable, CaseIterable, Sendable {
    case sms, wechat, alipay, bank

    public var isBank: Bool { self == .sms || self == .bank }
    public var available: Bool {
        if self == .sms { return true }
        #if os(iOS)
        if #available(iOS 27, *) { return true }
        #endif
        return false
    }

    public func key(_ ledger: UUID) -> String { "payments." + ledger.uuidString + "." + rawValue }
}

public enum ForwardingMode: String, CaseIterable, Sendable {
    case off, diagnose, draft, smart
}

/// Contains only allow-listed fields. Neither the body nor card digits enter the journal.
public struct PaymentMessage: Sendable {
    public let source: PaymentSource
    public let amount: Money
    public let merchant: String
    public let occurredAt: Date?
    public let lastFour: String?
    public let payment: AccountType?
    public let category: String

    public var canMatchAccount: Bool {
        lastFour != nil || payment == .wechat || payment == .alipay
    }

    public init?(_ body: String, source: PaymentSource, receivedAt: Date? = nil,
                 now: Date = Date(), calendar: Calendar = .current) {
        guard body.utf8.count <= 2048 else { return nil }
        var text = body.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: .widthInsensitive, locale: nil)
            .replacing(#/\s+(?=商户名称|商户|商家|交易对方|付款方式|支付方式|交易时间|付款时间|支付时间)/#, with: ",")
            .replacing(#/\s+/#, with: " ")
        guard !text.isEmpty, !text.lowercased().contains(
            #/验证码|校验码|动态码|验证|密码|口令|安全码|otp|登录|授权|取现|提现|还款|还贷|转账|分期|退款|退回|冲正|撤销|取消|失败|拒绝|未成功|待付|待支|即将|申请|收款成功|收入|入账|到账|奖励|优惠|红包|返现|积分|活动|点击|领取|回复|https?:|www\.|[0-9]{9}/#
        ) else { return nil }
        self.source = source

        // A timestamp in the message takes precedence over delivery. Never silently replace
        // an invalid date with the current time. Infer the previous year at New Year.
        let stamps = text.matches(of: #/(?:(?:交易时间|付款时间|支付时间)[: ]*)?(?:(20[0-9]{2})[年\/.\-])?([0-9]{1,2})[月\/.\-]([0-9]{1,2})日?\s*([0-9]{1,2}):([0-9]{2})(?::([0-9]{2}))?/#)
        guard stamps.count <= 1 else { return nil }
        if let stamp = stamps.first {
            // Removing an embedded date must never splice two fragments of a price.
            guard text[..<stamp.range.lowerBound].last?.isNumber != true,
                  text[stamp.range.upperBound...].first?.isNumber != true else { return nil }
            let reference = receivedAt ?? now
            var parts = DateComponents(year: stamp.1.flatMap { Int($0) } ?? calendar.component(.year, from: reference),
                                       month: Int(stamp.2), day: Int(stamp.3), hour: Int(stamp.4), minute: Int(stamp.5),
                                       second: stamp.6.flatMap { Int($0) } ?? 0)
            if stamp.1 == nil, parts.month == 12, calendar.component(.month, from: reference) == 1 {
                parts.year = calendar.component(.year, from: reference) - 1
            }
            guard parts.isValidDate(in: calendar), let date = calendar.date(from: parts) else { return nil }
            occurredAt = date
            text.removeSubrange(stamp.range)
        } else {
            occurredAt = receivedAt
        }

        let delimiters = CharacterSet(charactersIn: " ,，。;；:：")
        text = text.trimmingCharacters(in: delimiters)
        var name = ""
        var tail: String?
        var method: AccountType?
        if source.isBank {
            let signature = #/【[\p{Han}]{1,12}银行】/#
            guard let bank = text.firstMatch(of: signature),
                  bank.range.lowerBound == text.startIndex || bank.range.upperBound == text.endIndex else { return nil }
            text.removeSubrange(bank.range)
            text = text.trimmingCharacters(in: delimiters)
            // Strip the trailing balance only. A bare balance is never an expense.
            if let tail = text.firstMatch(of: #/[,; ](?:可用|账户|活期|当前)?余额[:为 ]*(?:人民币|CNY|¥)?[0-9,.]+元?。?$/#) {
                text.removeSubrange(tail.range)
            }
            guard let card = text.prefixMatch(of: #/^(?:您|你的|您的|本人)?(?:的)?(?:尾号(?:为)?|末四位|卡号尾数|尾数)\s*([0-9]{4})(?:的)?(信用卡|贷记卡|借记卡|储蓄卡|银行卡|卡|账户)?\s*于?\s*/#) else { return nil }
            tail = String(card.1)
            if let type = card.2 {
                if type == "信用卡" || type == "贷记卡" { method = .creditCard }
                if type == "借记卡" || type == "储蓄卡" { method = .debitCard }
            }
            text.removeSubrange(card.range)
            if let vendor = text.prefixMatch(of: #/^在(.{2,32}?)(?=消费|支付|支出|快捷支付)/#) {
                name = String(vendor.1)
                text.removeSubrange(vendor.range)
            }
        } else {
            let prefix = source == .wechat ? "微信支付" : "支付宝"
            guard text.hasPrefix(prefix) else { return nil }
            text = String(text.dropFirst(prefix.count)).trimmingCharacters(in: delimiters)
            if let vendor = text.prefixMatch(of: #/^(?:你|您)?已向(.{2,32}?)(?=付款|支付)/#) {
                name = String(vendor.1)
                text.removeSubrange(vendor.range)
            } else if !text.contains(#/^(?:支付|付款|扣款|交易)成功/#) {
                return nil
            }
        }

        let amountPattern = #/^(?:消费|支出|快捷支付|扣款|支付|付款|交易成功)(?:成功)?(?:金额)?[: ]*(人民币|CNY|¥|美元|USD|\$|欧元|EUR|€)?\s*([0-9]{1,3}(?:,[0-9]{3})+|[0-9]{1,8})(\.[0-9]{1,2})?\s*(美元|欧元|元|CNY|USD|EUR)?(?=[ ,;。]|$)/#
        guard let charge = text.prefixMatch(of: amountPattern) else { return nil }
        func currency(_ token: Substring?) -> String? {
            guard let token else { return nil }
            switch token {
            case "美元", "USD", "$": return "USD"
            case "欧元", "EUR", "€": return "EUR"
            default: return "CNY"
            }
        }
        let codes = Set([currency(charge.1), currency(charge.4)].compactMap { $0 })
        let digits = String(charge.2).replacingOccurrences(of: ",", with: "") + String(charge.3 ?? "")
        guard codes.count == 1, let code = codes.first, digits.prefix(while: { $0 != "." }).count <= 8,
              let money = try? Money(decimalString: digits, currencyCode: code),
              money.minorUnits > 0 else { return nil }
        amount = money
        text.removeSubrange(charge.range)
        text = text.trimmingCharacters(in: delimiters)
        var hasFunding = false
        for part in text.split(whereSeparator: { ",;。".contains($0) }) {
            let field = part.trimmingCharacters(in: .whitespaces)
            if let merchant = field.wholeMatch(of: #/(?:商户名称|商户|商家|交易对方)[: ]*(.{2,32})/#), name.isEmpty {
                name = String(merchant.1)
            } else if let channel = field.wholeMatch(of: #/(?:支付方式|付款方式)[: ]*(.+)/#), !source.isBank, !hasFunding {
                hasFunding = true
                let funding = String(channel.1)
                if funding == "零钱", source == .wechat { method = .wechat }
                else if funding == "余额", source == .alipay { method = .alipay }
                else if funding == "花呗", source == .alipay { method = nil } // Review only. Never infer a card.
                else if let card = funding.wholeMatch(of: #/[\p{Han}]{0,16}(储蓄卡|借记卡|信用卡|贷记卡)\(([0-9]{4})\)/#) {
                    tail = String(card.2)
                    method = card.1 == "信用卡" || card.1 == "贷记卡" ? .creditCard : .debitCard
                } else { return nil }
            } else { return nil }
        }
        name = name.trimmingCharacters(in: .whitespaces)
        guard name.isEmpty || (name.wholeMatch(of: #/[\p{Han}a-zA-Z0-9 ·&()\-]{2,32}/#) != nil &&
            name.contains(where: \.isLetter) && !name.contains(#/[0-9]{4}|[0-9] *元|实付|支付|消费|尾号|余额|付款|扣款|元整/#)) else { return nil }
        merchant = name
        payment = method
        lastFour = tail
        category = ReceiptCapture.categoryHint(name)
    }

    // Used only to count likely repeats during a diagnostic run, never as a transaction ID.
    public var diagnosticDigest: String {
        let fields = [source.rawValue, amount.currencyCode, String(amount.minorUnits), merchant,
                      String(occurredAt.map { Int($0.timeIntervalSince1970 / 60) } ?? 0)]
        return SHA256.hash(data: Data(fields.joined(separator: "|").utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
    }
}

/// Counts deliveries, not real-world payments. Keep a bounded window of opaque signatures.
public struct ForwardingDiagnostics: Codable, Equatable {
    public private(set) var received = 0
    public private(set) var recognized = 0
    public private(set) var repeated = 0
    private var recent = [String: Date]()

    public init() {}

    public mutating func observe(_ payment: PaymentMessage?, now: Date) {
        received += 1
        guard let payment else { return }
        recognized += 1
        recent = recent.filter { abs(now.timeIntervalSince($0.value)) <= 300 }
        let key = payment.diagnosticDigest
        if recent[key] != nil { repeated += 1 }
        if recent.count >= 64, let oldest = recent.min(by: { $0.value < $1.value }) { recent.removeValue(forKey: oldest.key) }
        recent[key] = now
    }

    public static func read(_ data: Data) -> Self {
        (try? JSONDecoder().decode(Self.self, from: data)) ?? Self()
    }
}
