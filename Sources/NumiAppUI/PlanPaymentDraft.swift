import Foundation
import NumiCore

/// A single calculation drives the preview and the values written to the plan.
struct PlanPaymentDraft {
    let total: Money
    let fee: Money
    let count: Int
    let fees: Money
    let repayment: Money

    enum Issue: String, Error {
        case amount = "plan.invalidAmount"
        case count = "plan.invalidCount"
        case fee = "plan.invalidFee"
        case overflow = "goal.outOfRange"
    }

    static func parse(_ text: String, currency: String) -> Money? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains(where: \.isNumber), !trimmed.hasPrefix("-") else { return nil }
        return try? Money(decimalString: trimmed, currencyCode: currency)
    }

    static func validate(total: String, fee: String, count: String, currency: String) -> Result<Self, Issue> {
        guard let amount = parse(total, currency: currency), amount.minorUnits > 0 else { return .failure(.amount) }
        // Saving materializes a row per month. Bound even pasted values to 100 years.
        guard let periods = Int(count), (1...1200).contains(periods) else { return .failure(.count) }
        let input = fee.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let charge = parse(input.isEmpty ? "0" : input, currency: currency) else { return .failure(.fee) }
        let (units, overflow) = charge.minorUnits.multipliedReportingOverflow(by: Int64(periods))
        let fees = Money(minorUnits: units, currencyCode: currency)
        guard !overflow, let repayment = try? amount.adding(fees) else { return .failure(.overflow) }
        return .success(Self(total: amount, fee: charge, count: periods, fees: fees, repayment: repayment))
    }
}
