import Foundation
import CryptoKit

public enum WalletReviewReason: String, CaseIterable, Sendable {
    case refund, transfer, status, direction, order, orderConflict, date, amount, category
}

/// Normalize exported wallet CSV locally. Keep unsupported rows visible for review.
struct WalletCSV {
    let headers = ["id", "type", "amount", "currency", "date", "note", "account"]
    var rows: [CSVImportRow] = []
    var skipped: [CSVImportError] = []

    private struct Payment: Equatable {
        let direction: String
        let amount: Money
        let date: Date
        let merchant: String
    }

    private enum ParsedRow {
        case valid(line: Int, order: String, payment: Payment, price: String)
        case skipped(CSVImportError)
    }

    init?(_ records: [(lineNumber: Int, values: [String])]) {
        func clean(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let header = records.firstIndex(where: {
            let fields = Set($0.values.map(clean))
            return fields.isSuperset(of: ["交易时间", "交易对方", "收/支"]) &&
                (fields.contains("交易单号") || fields.contains("交易订单号"))
        }) else { return nil }
        let fields = records[header].values.map(clean)
        let wechat = fields.contains("交易单号")
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let iso = ISO8601DateFormatter()
        // A later row can invalidate the first payment. Keep one differing line per order,
        // so even large groups can point to a contradiction without pairwise comparisons.
        var parsed: [ParsedRow] = []
        var first: [String: (line: Int, payment: Payment)] = [:]
        var blocked: [String: Int] = [:]
        for row in records.dropFirst(header + 1) {
            func value(_ keys: String...) -> String {
                for key in keys {
                    if let index = fields.firstIndex(of: key), row.values.indices.contains(index) {
                        return clean(row.values[index])
                    }
                }
                return ""
            }
            let status = value("交易状态", "当前状态")
            let direction = value("收/支")
            let kind = value("交易分类", "交易类型")
            let order = value("交易单号", "交易订单号")
            let merchant = value("交易对方")
            func skip(_ reason: WalletReviewReason) {
                // Never include raw order numbers, prices or status strings containing refund amounts.
                parsed.append(.skipped(.init(lineNumber: row.lineNumber, message: merchant, code: .walletReview(reason))))
                if !order.isEmpty { blocked[order] = row.lineNumber }
            }
            if kind.contains("退款") || status.contains("退款") || status.contains("退回") {
                skip(.refund)
                continue
            }
            if ["转账", "提现", "充值", "还款"].contains(where: { kind.contains($0) }) {
                skip(.transfer)
                continue
            }
            guard ["支付成功", "交易成功", "已收钱", "已转账", "对方已收钱", "收款成功"].contains(status) else {
                skip(.status)
                continue
            }
            guard direction == "收入" || direction == "支出" else { skip(.direction); continue }
            guard order.contains(where: { $0.isNumber }),
                  order.wholeMatch(of: #/[a-zA-Z0-9_-]+/#) != nil,
                  !((order.contains("e") || order.contains("E")) && Double(order) != nil) else {
                skip(.order)
                continue
            }
            guard let date = formatter.date(from: value("交易时间")) else { skip(.date); continue }
            var price = value("金额", "金额(元)", "金额（元）")
            if price.first == "¥" || price.first == "￥" { price = clean(String(price.dropFirst())) }
            // Removing all punctuation first could change a malformed "1,25" into 125 yuan.
            guard price.wholeMatch(of: #/(?:[0-9]+|[0-9]{1,3}(?:,[0-9]{3})+)(?:\.[0-9]{1,2})?/#) != nil else {
                skip(.amount)
                continue
            }
            price.removeAll { $0 == "," }
            guard let amount = try? Money(decimalString: price, currencyCode: "CNY"), amount.minorUnits > 0 else {
                skip(.amount)
                continue
            }
            let payment = Payment(direction: direction, amount: amount, date: date, merchant: merchant)
            if let original = first[order] {
                if original.payment != payment { blocked[order] = row.lineNumber }
            } else {
                first[order] = (row.lineNumber, payment)
            }
            parsed.append(.valid(line: row.lineNumber, order: order, payment: payment, price: price))
        }
        for row in parsed {
            switch row {
            case .skipped(let error):
                skipped.append(error)
            case let .valid(line, order, payment, price):
                if let other = blocked[order], let original = first[order] {
                    let related = original.payment == payment ? other : original.line
                    skipped.append(.init(lineNumber: line, message: payment.merchant,
                                         code: .walletReview(.orderConflict), relatedLine: related))
                    continue
                }
                let hash = SHA256.hash(data: Data(((wechat ? "wx:" : "alipay:") + order).utf8))
                let uuid = Array(hash.prefix(16)).withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) }
                rows.append(.init(lineNumber: line, values: [uuid.uuidString, payment.direction, price, "CNY",
                                                             iso.string(from: payment.date), payment.merchant, ""]))
            }
        }
    }
}
