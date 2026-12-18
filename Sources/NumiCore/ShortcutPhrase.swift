import Foundation

/// Small, anchored rewrites for dictated text. Keep the single-amount validation
/// in ShortcutRequest and never infer an account from an unmatched prefix.
struct ShortcutPhrase {
    let text: String
    let account: String?

    init(_ raw: String) throws {
        guard raw.count <= 256, !raw.contains(where: \.isNewline) else { throw ShortcutRequest.Failure.invalidInput }
        var value = raw.folding(options: .widthInsensitive, locale: nil).lowercased()
            .trimmingCharacters(in: .whitespaces)
        if value.hasSuffix("。") || value.hasSuffix(".") { value.removeLast() }
        value = value.replacing(#/^(?:帮我记一笔|幫我記一筆|记一笔|記一筆|今天|今日|today )\s*/#, with: "")
        var day = ""
        if let prefix = value.prefixMatch(of: #/^(?:昨天|昨日|yesterday )\s*/#) {
            day = "昨天 "
            value.removeSubrange(prefix.range)
        }

        // A transfer names both accounts in its own grammar.
        let transfer = value.contains(#/转|轉|から| to |→/#)
        var source: String?
        if !transfer, let suffix = value.firstMatch(of: #/[, ]+(微信支付|微信|支付宝|支付寶|现金|現金|银行卡|銀行卡|信用卡)$/#) {
            source = String(suffix.1)
            value.removeSubrange(suffix.range)
        } else if !transfer, let suffix = value.firstMatch(of: #/(?:[, ]*用| with | using )([^0-9,]{1,30})$/#),
                  value[..<suffix.range.lowerBound].contains(where: { $0.isNumber }) {
            source = String(suffix.1)
            value.removeSubrange(suffix.range)
        } else if !transfer, let prefix = value.prefixMatch(of: #/^(?:我用|用|使用)?(微信支付|微信|支付宝|支付寶|银行卡|銀行卡|信用卡|现金|現金|零钱|零錢)(?:支付|付款|で)?[, ]*/#) {
            source = String(prefix.1)
            value.removeSubrange(prefix.range)
        } else if !transfer, let prefix = value.prefixMatch(of: #/^(?:我用|用|使用|using )([^0-9,]+?)(?:[, ]+|在|买了|買了)/#) {
            source = String(prefix.1)
            value.removeSubrange(prefix.range)
        }
        if let source {
            let name = source.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { throw ShortcutDraft.ValidationError.account }
            account = name
        } else {
            account = nil
        }

        // Normalize one spoken yuan amount, e.g. 十八块五 or 18块5.
        if let price = value.firstMatch(of: #/([零一二两兩三四五六七八九十]+|[0-9]+)(?:块|塊|元)(?:钱|錢|([一二三四五六七八九0-9])(?:毛|角)?)?$/#) {
            // Mixed numeral systems must not join into a larger amount (e.g. 2十元).
            guard value[..<price.range.lowerBound].last?.isNumber != true else {
                throw ShortcutRequest.Failure.invalidInput
            }
            func digit(_ c: Character) -> Int? {
                if c == "两" || c == "兩" { return 2 }
                return c.wholeNumberValue
            }
            func whole(_ token: Substring) -> Int? {
                if let number = Int(token) { return number }
                let parts = token.split(separator: "十", omittingEmptySubsequences: false)
                if parts.count == 1 { return token.count == 1 ? token.first.flatMap(digit) : nil }
                guard parts.count == 2, parts.allSatisfy({ $0.count <= 1 }),
                      let tens = parts[0].isEmpty ? 1 : parts[0].first.flatMap(digit),
                      let units = parts[1].isEmpty ? 0 : parts[1].first.flatMap(digit) else { return nil }
                guard tens > 0, parts[1].isEmpty || units > 0 else { return nil }
                return tens * 10 + units
            }
            guard let number = whole(price.1) else { throw ShortcutRequest.Failure.invalidInput }
            let fraction = price.2?.first.flatMap(digit).map { "." + String($0) } ?? ""
            let digits = price.1.allSatisfy { $0.isASCII } ? String(price.1) : String(number)
            value.replaceSubrange(price.range, with: digits + fraction + "元")
        }
        // Do not turn the last number in two spoken purchases into the only amount.
        guard !value.contains(#/[一二两兩三四五六七八九十百千万萬](?:块|塊|元|角|毛)|[百千万萬][0-9]/#) else {
            throw ShortcutRequest.Failure.invalidInput
        }
        if let english = value.wholeMatch(of: #/(?:i )?(?:spent|paid) ([$£€¥]?[0-9.]+) (?:on|for|at) ([^0-9]+)/#) {
            value = String(english.2) + " " + String(english.1)
        }
        text = day + value
    }

    static func cleaned(_ label: String) -> String {
        label.replacing(#/^(?:在|买了|買了|吃了|喝了|花在|paid for |bought )\s*/#, with: "")
            .replacing(#/^(?:一杯|杯|一份)/#, with: "")
            .replacing(#/[, ]*(?:花了|消费了|消費了|花费|花費|付了|支付了|花| for|を購入)$/#, with: "")
            .trimmingCharacters(in: .whitespaces)
    }

    static let brands: [String: String] = {
        var result = [String: String]()
        for (category, names) in [
            ("dining", ["瑞幸", "瑞幸咖啡", "星巴克", "星冰乐", "麦当劳", "麥當勞", "麦当当", "肯德基", "kfc",
                        "喜茶", "奈雪", "蜜雪", "美团外卖", "饿了么", "luckin", "starbucks", "スタバ", "マック"]),
            ("transport", ["滴滴", "滴滴打车", "高德打车", "uber", "ウーバー"]),
            ("shopping", ["京东", "京東", "淘宝", "淘寶", "拼多多", "盒马", "全家", "罗森", "ファミマ", "amazon"])
        ] {
            for name in names { result[name] = "category.default.expense." + category }
        }
        return result
    }()

    static func accountType(_ word: String) -> AccountType? {
        switch MerchantRule.key(word) {
        case "微信", "微信支付", "零钱", "零錢", "wechat", "wechat pay": return .wechat
        case "支付宝", "支付寶", "alipay": return .alipay
        case "现金", "現金", "cash": return .cash
        case "信用卡", "credit card": return .creditCard
        default: return nil
        }
    }
}
