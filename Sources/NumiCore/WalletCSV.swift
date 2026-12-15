import Foundation
import CryptoKit

/// Normalize exported wallet CSV locally. Keep unsupported rows visible for review.
struct WalletCSV {
    let headers = ["id", "type", "amount", "currency", "date", "note", "account"]
    var rows: [CSVImportRow] = []
    var skipped: [CSVImportError] = []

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
            let price = value("金额", "金额(元)", "金额（元）")
                .replacingOccurrences(of: "¥", with: "").replacingOccurrences(of: "￥", with: "")
                .replacingOccurrences(of: ",", with: "")
            guard ["支付成功","交易成功","已收钱","已转账","对方已收钱","收款成功"].contains(status),
                  !["转账","退款","提现","充值","还款"].contains(where: { kind.contains($0) }),
                  direction == "收入" || direction == "支出", !order.isEmpty,
                  !((order.contains("e") || order.contains("E")) && Double(order) != nil),
                  let date = formatter.date(from: value("交易时间")),
                  let amount = try? Money(decimalString: price, currencyCode: "CNY"), amount.minorUnits > 0 else {
                skipped.append(.init(lineNumber: row.lineNumber, message: [kind, status, direction, merchant].joined(separator: " · "), code: .walletReview))
                continue
            }
            let hash = SHA256.hash(data: Data(((wechat ? "wx:" : "alipay:") + order).utf8))
            let uuid = Array(hash.prefix(16)).withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) }
            rows.append(.init(lineNumber: row.lineNumber, values: [uuid.uuidString, direction, price, "CNY", iso.string(from: date), merchant, ""]))
        }
    }
}
