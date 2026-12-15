import Foundation

/// Amount included in ledger reports and how that value was obtained.
public enum LedgerConversion: Equatable, Sendable {
    case original(Money)
    case fixed(Money)
    case historical(Money, effectiveDate: Date)
    case unavailable

    public var amount: Money? {
        switch self {
        case .original(let money), .fixed(let money), .historical(let money, _): money
        case .unavailable: nil
        }
    }

    public init(_ transaction: Transaction, currencyCode: String, history: ExchangeRateHistory?) {
        let code = currencyCode.uppercased()
        if transaction.amount.currencyCode == code {
            self = .original(transaction.amount)
        } else if let fixed = transaction.convertedAmountAtRecord, fixed.currencyCode == code {
            self = .fixed(fixed)
        } else if let table = history?.quote(from: transaction.amount.currencyCode, to: code, on: transaction.occurredAt),
                  let converted = table.convert(transaction.amount, to: code) {
            self = .historical(converted, effectiveDate: table.effectiveDate)
        } else {
            self = .unavailable
        }
    }
}
