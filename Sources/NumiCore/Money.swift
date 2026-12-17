import Foundation

public struct Money: Codable, Equatable, Hashable, Sendable {
    public enum ParseError: Error, Equatable {
        case empty
        case invalidCharacters
        case tooManyFractionDigits(maximum: Int)
    }

    public enum ArithmeticError: Error, Equatable {
        case currencyMismatch(left: String, right: String)
        case overflow
    }

    public let minorUnits: Int64
    public let currencyCode: String

    public init(minorUnits: Int64, currencyCode: String) {
        self.minorUnits = minorUnits
        self.currencyCode = currencyCode.uppercased()
    }

    public init(decimalString: String, currencyCode: String) throws {
        let code = currencyCode.uppercased()
        let fractionDigits = Self.fractionDigits(for: code)
        let trimmed = decimalString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ParseError.empty }

        let isNegative = trimmed.hasPrefix("-")
        let unsigned = isNegative ? String(trimmed.dropFirst()) : trimmed
        let parts = unsigned.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2,
              parts.allSatisfy({ $0.allSatisfy(\.isNumber) }),
              let whole = Int64(parts[0].isEmpty ? "0" : String(parts[0]))
        else {
            throw ParseError.invalidCharacters
        }

        let fraction = parts.count == 2 ? String(parts[1]) : ""
        guard fraction.count <= fractionDigits else {
            throw ParseError.tooManyFractionDigits(maximum: fractionDigits)
        }

        let paddedFraction = fraction.padding(toLength: fractionDigits, withPad: "0", startingAt: 0)
        guard let fractionUnits = Int64(paddedFraction.isEmpty ? "0" : paddedFraction) else {
            throw ParseError.invalidCharacters
        }
        let scale = Self.scale(for: code)
        let (scaled, scaleOverflow) = whole.multipliedReportingOverflow(by: scale)
        let (units, sumOverflow) = scaled.addingReportingOverflow(fractionUnits)
        guard !scaleOverflow, !sumOverflow else { throw ParseError.invalidCharacters }
        self.minorUnits = isNegative ? -units : units
        self.currencyCode = code
    }

    public func adding(_ other: Money) throws -> Money {
        guard currencyCode == other.currencyCode else {
            throw ArithmeticError.currencyMismatch(left: currencyCode, right: other.currencyCode)
        }
        let (units, overflow) = minorUnits.addingReportingOverflow(other.minorUnits)
        guard !overflow else { throw ArithmeticError.overflow }
        return Money(minorUnits: units, currencyCode: currencyCode)
    }

    public func subtracting(_ other: Money) throws -> Money {
        guard currencyCode == other.currencyCode else {
            throw ArithmeticError.currencyMismatch(left: currencyCode, right: other.currencyCode)
        }
        let (units, overflow) = minorUnits.subtractingReportingOverflow(other.minorUnits)
        guard !overflow else { throw ArithmeticError.overflow }
        return Money(minorUnits: units, currencyCode: currencyCode)
    }

    public func formatted(locale: Locale = NumiLocalized.currentLocale) -> String {
        formatted(using: makeFormatter(locale: locale))
    }

    private func makeFormatter(locale: Locale) -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .currency
        formatter.currencyCode = currencyCode
        formatter.minimumFractionDigits = Money.fractionDigits(for: currencyCode)
        formatter.maximumFractionDigits = formatter.minimumFractionDigits
        return formatter
    }

    private func formatted(using formatter: NumberFormatter) -> String {
        let decimal = Decimal(minorUnits) / Decimal(Self.scale(for: currencyCode))
        return formatter.string(from: decimal as NSDecimalNumber) ?? "\(currencyCode) \(decimal)"
    }

    /// Reuse within a single formatting pass, never across concurrent tasks.
    public final class DisplayFormatter {
        private let locale: Locale
        private var formatters: [String: NumberFormatter] = [:]

        public init(locale: Locale) { self.locale = locale }

        public func string(for amount: Money) -> String {
            let code = amount.currencyCode
            if let formatter = formatters[code] { return amount.formatted(using: formatter) }
            let formatter = amount.makeFormatter(locale: locale)
            formatters[code] = formatter
            return amount.formatted(using: formatter)
        }
    }

    public static func zero(currencyCode: String) -> Money {
        Money(minorUnits: 0, currencyCode: currencyCode)
    }

    public static func fractionDigits(for currencyCode: String) -> Int {
        switch currencyCode.uppercased() {
        case "JPY", "KRW":
            return 0
        default:
            return 2
        }
    }

    public static func scale(for currencyCode: String) -> Int64 {
        let digits = fractionDigits(for: currencyCode)
        return Int64(pow(10.0, Double(digits)))
    }
}
