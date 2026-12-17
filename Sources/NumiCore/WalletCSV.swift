import Foundation
import CryptoKit

public enum WalletReviewReason: String, CaseIterable, Sendable {
    case columns, refund, transfer, status, direction, order, orderConflict, date, amount, category
}

public enum WalletColumn: String, CaseIterable, Sendable {
    case date, merchant, direction, status, order, amount, kind

    init?(header: String) {
        switch header {
        case "交易时间": self = .date
        case "交易对方": self = .merchant
        case "收/支": self = .direction
        case "交易状态", "当前状态": self = .status
        case "交易单号", "交易订单号": self = .order
        case "金额", "金额(元)", "金额（元）": self = .amount
        case "交易分类", "交易类型": self = .kind
        default: return nil
        }
    }
}

public enum WalletHeaderError: Error, Equatable {
    case missing(line: Int, column: WalletColumn)
    case duplicate(line: Int, column: WalletColumn)
    case multiple(line: Int)
}

struct WalletHeader {
    let positions: [WalletColumn: Int]
    let wechat: Bool

    init?(_ values: [String], line: Int) throws {
        // A statement with one missing column must not silently become a generic CSV.
        guard values.count >= 4, values.contains(where: { $0.contains("交易时间") || $0.contains("收/支") }) else {
            return nil
        }
        let fields = values.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        var positions: [WalletColumn: Int] = [:]
        var duplicate: WalletColumn?
        for (index, name) in fields.enumerated() {
            guard let column = WalletColumn(header: name) else { continue }
            if positions.updateValue(index, forKey: column) != nil { duplicate = column }
        }
        let required = WalletColumn.allCases.filter { $0 != .kind }
        let missing = required.filter { positions[$0] == nil }
        let originalSignature = [.date, .merchant, .direction, .order].allSatisfy { positions[$0] != nil }
        guard originalSignature || missing.count <= 1 else { return nil }
        if let duplicate { throw WalletHeaderError.duplicate(line: line, column: duplicate) }
        if let column = missing.first { throw WalletHeaderError.missing(line: line, column: column) }
        self.positions = positions
        wechat = fields.contains("交易单号")
    }
}

public struct WalletReviewPayment: Equatable, Sendable {
    public let line: Int
    public let kind: WalletResolution.Kind
    public let id: UUID
    public let direction: TransactionType
    public let amount: Money
    public let date: Date
    public let merchant: String
}

/// Normalize exported wallet CSV locally. Keep unsupported rows visible for review.
struct WalletCSV {
    let source: CSVImportDocument.WalletSource
    let headers = ["id", "type", "amount", "currency", "date", "note", "account"]
    var rows: [CSVImportRow] = []
    var skipped: [CSVImportError] = []
    var reviewPayments: [WalletReviewPayment] = []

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

    init?(_ records: [(lineNumber: Int, values: [String])], sparseCells: Bool = false) throws {
        func clean(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
        var found: (index: Int, header: WalletHeader)?
        for (index, row) in records.enumerated() {
            guard let header = try WalletHeader(row.values, line: row.lineNumber) else { continue }
            guard found == nil else { throw WalletHeaderError.multiple(line: row.lineNumber) }
            found = (index, header)
        }
        guard let (index, header) = found,
              let lastColumn = records[index].values.lastIndex(where: { !clean($0).isEmpty }) else { return nil }
        source = header.wechat ? .wechat : .alipay
        let width = lastColumn + 1
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let iso = ISO8601DateFormatter()
        // A later row can invalidate the first payment. Keep one differing line per order,
        // so even large groups can point to a contradiction without pairwise comparisons.
        var parsed: [ParsedRow] = []
        var special: [(String, WalletReviewPayment)] = []
        var occurrences: [String: Int] = [:]
        func orderID(_ order: String) -> UUID {
            let hash = SHA256.hash(data: Data(((header.wechat ? "wx:" : "alipay:") + order).utf8))
            return Array(hash.prefix(16)).withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) }
        }
        var first: [String: (line: Int, payment: Payment)] = [:]
        var blocked: [String: Int] = [:]
        for row in records.dropFirst(index + 1) {
            func value(_ column: WalletColumn) -> String {
                guard let position = header.positions[column], row.values.indices.contains(position) else { return "" }
                return clean(row.values[position])
            }
            let status = value(.status)
            let direction = value(.direction)
            let kind = value(.kind)
            let order = value(.order)
            occurrences[order, default: 0] += 1
            let merchant = value(.merchant)
            func skip(_ reason: WalletReviewReason) {
                // Never include raw order numbers, prices or status strings containing refund amounts.
                parsed.append(.skipped(.init(lineNumber: row.lineNumber, message: reason == .columns ? "" : merchant,
                                             code: .walletReview(reason))))
                if !order.isEmpty { blocked[order] = row.lineNumber }
            }
            // CSV exports may have extra empty delimiters. XLSX can omit trailing empty cells.
            // A shifted field could contain a price or ID in the merchant position.
            guard (sparseCells || row.values.count >= width),
                  row.values.dropFirst(width).allSatisfy({ clean($0).isEmpty }) else {
                skip(.columns)
                continue
            }
            let refund = kind.contains("退款") || status.contains("退款") || status.contains("退回")
            let transfer = ["转账", "提现", "充值", "还款"].contains(where: { kind.contains($0) })
            let completed = ["支付成功", "交易成功", "已收钱", "已转账", "对方已收钱", "收款成功"].contains(status)
            // A refund marker on an expense is not evidence of a new cash receipt.
            if refund {
                guard direction == "收入", ["退款成功", "已退款", "已退回", "退款到账"].contains(status)
                else { skip(.refund); continue }
            } else if transfer {
                guard completed, direction == "支出" || direction == "收入" else { skip(.transfer); continue }
            } else if !completed {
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
            guard let date = formatter.date(from: value(.date)) else { skip(.date); continue }
            var price = value(.amount)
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
            if refund || transfer {
                special.append((order, WalletReviewPayment(line: row.lineNumber, kind: refund ? .refund : .transfer,
                    id: orderID(order), direction: direction == "支出" ? .expense : .income,
                    amount: amount, date: date, merchant: merchant)))
                skip(refund ? .refund : .transfer)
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
        // Repeated or disputed order IDs always stay in the skipped list.
        reviewPayments = special.compactMap { occurrences[$0.0] == 1 ? $0.1 : nil }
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
                let uuid = orderID(order)
                rows.append(.init(lineNumber: line, values: [uuid.uuidString, payment.direction, price, "CNY",
                                                             iso.string(from: payment.date), payment.merchant, ""]))
            }
        }
    }
}
