import Foundation

/// Resolve the strongest amount evidence across OCR rows before creating an expense draft.
/// A damaged or conflicting explicit net amount must never fall back to a higher gross total.
enum ReceiptPayment {
    static func price(in rows: [String]) -> String? {
        let statuses = #/交易(?:已)?关闭|交易失败|支付失败|付款失败|待付款|等待付款|未支付|未付款|支付中(?!心)|付款中|退款(?:中|成功|完成|处理中|到账)|已退回|交易撤销|已(?:全额|部分)?退款|已取消|已撤销|收款成功|转账收入|收款到账|已收款|已到账|^(?:收入|收款金额)|^(?:交易金额\s*[:：]?\s*)?[+＋]\s*[¥￥$€]?\s*[0-9]/#
        let excluded = #/余额|优惠|找零|折扣|积分|订单号|流水号|卡号|手续费|原价|立减|配送费|subtotal|discount|change|balance/#
        let net = #/^(?:订单实付|实付(?:款金额|金额|款)?|实际支付(?:金额)?|实际付款(?:金额)?|实收|实扣|amount paid)/#
        let paid = #/^(?:付款金额|支付金额|交易金额|扣款金额)/#
        let total = #/^(?:合计|总计|应付(?:金额)?|小计金额|总金额|grand total|total)/#
        let symbol = #/^[\-−]?\s*[¥￥$€]/#
        let successful = #/^(?:微信支付成功|支付宝支付成功|支付成功|付款成功|交易成功)$/#
        let amount = #/^\s*[:：]?\s*[\-−]?\s*(?:[¥￥$€]|cny|usd|eur|人民币)?\s*((?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]{1,8})(?:\.[0-9]{1,2})?)\s*(?:元|cny|usd|eur)?\s*(?:[（(]?(?:已)?(?:优惠|立减|折扣).*)?$/#
        var best = 0
        var candidates = [Int64: String]()
        let lines = rows.map { $0.lowercased() }
        for (index, row) in lines.enumerated() {
            if row.contains(statuses) { return nil }
            let rank: Int
            var value: String
            if let label = row.prefixMatch(of: net) {
                rank = 4
                value = String(row[label.range.upperBound...])
            } else if let label = row.prefixMatch(of: paid) {
                rank = 3
                value = String(row[label.range.upperBound...])
            } else if let label = row.prefixMatch(of: total) {
                rank = 2
                value = String(row[label.range.upperBound...])
            } else {
                let afterSuccess = index > 0 && lines[index - 1].contains(successful)
                guard row.contains(symbol) || row.contains(#/^[\-−]\s*[0-9]+\.[0-9]{2}$/#) ||
                    (afterSuccess && row.contains(#/^[0-9]+\.[0-9]{2}元?$/#)) else { continue }
                // A detached price may belong to a discount, balance or fee on the preceding row.
                if index > 0, lines[index - 1].contains(excluded),
                   !lines[index - 1].contains(where: \.isNumber) { continue }
                rank = 1
                value = row
            }
            guard rank >= best else { continue }
            var next = index + 1
            // Vision can split the label, currency sign and digits into three observations.
            while value.wholeMatch(of: #/\s*[:：]?\s*[\-−]?\s*(?:[¥￥$€]|cny|usd|eur|人民币)?\s*/#) != nil,
                  next < lines.count, next <= index + 2 {
                value += lines[next]
                next += 1
            }
            guard let match = value.wholeMatch(of: amount) else {
                if rank == 4 { return nil }
                continue
            }
            let raw = String(match.1).replacingOccurrences(of: ",", with: "")
            guard let money = try? Money(decimalString: raw, currencyCode: "CNY"), money.minorUnits > 0 else {
                if rank == 4 { return nil }
                continue
            }
            if rank > best {
                best = rank
                candidates.removeAll()
            }
            if candidates[money.minorUnits] == nil { candidates[money.minorUnits] = raw }
        }
        return candidates.count == 1 ? candidates.values.first : nil
    }

    static func method(in rows: [String]) -> AccountType? {
        func classify(_ text: String) -> AccountType? {
            if text.contains(#/信用卡|贷记卡/#) { return .creditCard }
            if text.contains(#/储蓄卡|借记卡|银行卡|银行/#) { return .debitCard }
            if text.contains(#/微信|零钱|wechat/#) { return .wechat }
            if text.contains(#/支付宝|花呗|alipay/#) { return .alipay }
            if text.contains(#/现金|cash/#) { return .cash }
            return nil
        }
        let content = rows.joined(separator: "\n").lowercased()
        for (index, row) in rows.enumerated() {
            guard let label = row.prefixMatch(of: #/^(?:支付方式|付款方式|扣款方式|付款账户)\s*[:：]?\s*/#) else { continue }
            var value = String(row[label.range.upperBound...])
            if value.isEmpty, index + 1 < rows.count { value = rows[index + 1] }
            if value.hasPrefix("余额"), content.contains("支付宝") { return .alipay }
            return classify(value.lowercased())
        }
        let relevant = rows.filter { !$0.contains(#/优惠|推广|广告|立减/#) }
        return classify(relevant.joined(separator: "\n").lowercased())
    }
}
