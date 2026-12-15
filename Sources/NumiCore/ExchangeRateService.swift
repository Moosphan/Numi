import Foundation

// MARK: - Exchange Rate Model

public struct ExchangeRateData: Codable, Equatable {
    public let baseCode: String
    public let rates: [String: Double]
    public let lastUpdated: Date

    public init(baseCode: String, rates: [String: Double], lastUpdated: Date) {
        self.baseCode = baseCode
        self.rates = rates
        self.lastUpdated = lastUpdated
    }
}

public struct ExchangeRateSnapshot: Codable, Equatable, Sendable {
    public let baseCode: String
    public let rates: [String: Double]
    public let effectiveDate: Date

    public init(baseCode: String, rates: [String: Double], effectiveDate: Date) {
        self.baseCode = baseCode.uppercased()
        self.rates = rates.reduce(into: [:]) { result, item in
            result[item.key.uppercased()] = item.value
        }
        self.effectiveDate = effectiveDate
    }

    public func rate(from: String, to: String) -> Double? {
        let sourceCode = from.uppercased()
        let targetCode = to.uppercased()
        guard sourceCode != targetCode else { return 1 }
        guard let sourceRate = rates[sourceCode], let targetRate = rates[targetCode],
              sourceRate.isFinite, targetRate.isFinite, sourceRate > 0, targetRate > 0 else { return nil }
        let ratio = targetRate / sourceRate
        return ratio.isFinite && ratio > 0 ? ratio : nil
    }

    public func convert(_ amount: Money, to targetCode: String) -> Money? {
        let normalizedTarget = targetCode.uppercased()
        guard amount.currencyCode != normalizedTarget else { return amount }
        // Divide only after scaling. A binary floating-point ratio can shift
        // a half-cent to the wrong side of the rounding boundary.
        guard rate(from: amount.currencyCode, to: normalizedTarget) != nil,
              let source = rates[amount.currencyCode].flatMap({ Decimal(string: String($0)) }),
              let target = rates[normalizedTarget].flatMap({ Decimal(string: String($0)) }),
              source > 0, target > 0 else { return nil }
        var convertedMinorUnits = Decimal(amount.minorUnits)
            * target * Decimal(Money.scale(for: normalizedTarget))
            / (source * Decimal(Money.scale(for: amount.currencyCode)))
        guard !convertedMinorUnits.isNaN else { return nil }
        var roundedMinorUnits = Decimal()
        NSDecimalRound(&roundedMinorUnits, &convertedMinorUnits, 0, .plain)
        guard let units = Int64(NSDecimalNumber(decimal: roundedMinorUnits).stringValue) else { return nil }
        return Money(minorUnits: units, currencyCode: normalizedTarget)
    }
}

public struct ExchangeRateHistory: Codable, Equatable, Sendable {
    public private(set) var snapshots: [ExchangeRateSnapshot]

    public init(snapshots: [ExchangeRateSnapshot] = []) {
        self.snapshots = snapshots.sorted { $0.effectiveDate < $1.effectiveDate }
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(snapshots: try values.decode([ExchangeRateSnapshot].self, forKey: .snapshots))
    }

    public mutating func append(_ snapshot: ExchangeRateSnapshot) {
        snapshots.removeAll {
            $0.baseCode == snapshot.baseCode && $0.effectiveDate == snapshot.effectiveDate
        }
        snapshots.append(snapshot)
        snapshots.sort { $0.effectiveDate < $1.effectiveDate }
    }

    public func snapshot(baseCode: String, on date: Date) -> ExchangeRateSnapshot? {
        let normalizedBase = baseCode.uppercased()
        return snapshots.last {
            $0.baseCode == normalizedBase && $0.effectiveDate <= date
        }
    }

    /// Pick the most recent table containing *both* quotes, regardless of
    /// its base. Never combine observations from different points in time.
    public func quote(from source: String, to target: String, on date: Date) -> ExchangeRateSnapshot? {
        guard source.uppercased() != target.uppercased() else { return nil }
        var lower = 0
        var upper = snapshots.count
        while lower < upper {
            let mid = lower + (upper - lower) / 2
            if snapshots[mid].effectiveDate <= date { lower = mid + 1 } else { upper = mid }
        }
        return snapshots[..<lower].last { $0.rate(from: source, to: target) != nil }
    }

    public func convert(_ amount: Money, to targetCode: String, on date: Date) -> Money? {
        guard amount.currencyCode != targetCode.uppercased() else { return amount }
        return quote(from: amount.currencyCode, to: targetCode, on: date)?.convert(amount, to: targetCode)
    }
}

// MARK: - Fetch Result

public enum FetchRateResult {
    case success
    case superseded
    case failure(FetchRateFailure)
}

public enum FetchRateFailure: Equatable {
    case invalidURL
    case invalidResponse
    case httpStatus(Int)
    case network(String)

    public var displayMessage: String {
        switch self {
        case .invalidResponse:
            return NumiLocalized.string("error.exchangeRate.invalidResponse")
        case .invalidURL:
            return NumiLocalized.string("error.exchangeRate.invalidURL")
        case .httpStatus(let statusCode):
            return NumiLocalized.string("error.exchangeRate.httpStatus", statusCode)
        case .network(let description):
            return description
        }
    }
}

// MARK: - Exchange Rate Service

public final class ExchangeRateService: ObservableObject {
    public static let shared: ExchangeRateService = {
        #if DEBUG
        if let id = ProcessInfo.processInfo.environment["NUMI_UI_TEST_STORE_ID"], !id.isEmpty,
           let defaults = UserDefaults(suiteName: "Numi.UITests.Rates." + id) {
            return ExchangeRateService(defaults: defaults)
        }
        #endif
        return ExchangeRateService()
    }()

    private let cacheKey = "app.currency.exchangeRates"
    private let historyCacheKey = "app.currency.exchangeRateHistory"
    private let manualRateCacheKey = "app.currency.exchangeRates.isManual"
    private let defaults: UserDefaults
    private let load: @MainActor (URL) async throws -> (Data, URLResponse)
    private var pendingRequest: UUID?

    @Published public private(set) var rateData: ExchangeRateData?
    @Published public private(set) var history: ExchangeRateHistory
    @Published public private(set) var usesManualRate: Bool

    public convenience init(defaults: UserDefaults = .standard) {
        self.init(defaults: defaults) { try await URLSession.shared.data(from: $0) }
    }

    init(defaults: UserDefaults, load: @escaping @MainActor (URL) async throws -> (Data, URLResponse)) {
        self.load = load
        self.defaults = defaults
        self.history = ExchangeRateHistory()
        self.usesManualRate = false
        loadCached()
    }

    // MARK: - Public API

    @MainActor public func invalidatePendingRequest() {
        pendingRequest = nil
    }

    @MainActor public func fetchRatesIfNeeded(base: String = "CNY") async {
        if !usesManualRate, let cached = rateData, cached.baseCode == base.uppercased(),
           (0..<3600).contains(Date().timeIntervalSince(cached.lastUpdated)) {
            return
        }
        _ = await fetchRates(base: base)
    }

    @MainActor
    @discardableResult
    public func fetchRates(base: String = "CNY") async -> FetchRateResult {
        let code = base.uppercased()
        guard Self.validCode(code),
              let url = URL(string: "https://api.frankfurter.dev/v2/rates?base=\(code)") else {
            return .failure(.invalidURL)
        }
        let request = UUID()
        pendingRequest = request
        defer { if pendingRequest == request { pendingRequest = nil } }
        do {
            let (data, response) = try await load(url)
            guard pendingRequest == request, !Task.isCancelled else { return .superseded }
            guard let http = response as? HTTPURLResponse else { return .failure(.invalidResponse) }
            guard http.statusCode == 200 else { return .failure(.httpStatus(http.statusCode)) }
            let now = Date()
            guard let items = try? JSONDecoder().decode([FrankfurterRateItem].self, from: data),
                  !items.isEmpty else { return .failure(.invalidResponse) }

            // Different markets may have different closing dates. Publish the
            // batch only after every row and its effective date are valid.
            var tables: [String: [String: Double]] = [:]
            var rates = [code: 1.0]
            for item in items {
                guard item.base == code, Self.validCode(item.quote), rates[item.quote] == nil,
                      item.rate.isFinite, item.rate > 0 else { return .failure(.invalidResponse) }
                rates[item.quote] = item.rate
                tables[item.date, default: [code: 1]][item.quote] = item.rate
            }
            var updated = history
            for (date, table) in tables {
                guard let effective = Self.effectiveDate(from: date), effective <= now else {
                    return .failure(.invalidResponse)
                }
                updated.append(.init(baseCode: code, rates: table, effectiveDate: effective))
            }
            let current = ExchangeRateData(baseCode: code, rates: rates, lastUpdated: now)
            history = updated
            rateData = current
            usesManualRate = false
            saveCache(current)
            return .success
        } catch {
            guard pendingRequest == request, !Task.isCancelled else { return .superseded }
            return .failure(.network(error.localizedDescription))
        }
    }

    private static func validCode(_ code: String) -> Bool {
        code.utf8.count == 3 && code.utf8.allSatisfy { (65...90).contains($0) }
    }

    public func rate(from: String, to: String) -> Double? {
        guard let data = rateData else { return nil }
        if from.uppercased() == to.uppercased() { return 1 }
        return history.quote(from: from, to: to, on: data.lastUpdated)?.rate(from: from, to: to)
    }

    /// 金额转换
    public func convert(_ amount: Double, from: String, to: String) -> Double? {
        guard let rate = rate(from: from, to: to) else { return nil }
        let value = amount * rate
        return value.isFinite ? value : nil
    }

    /// Saves a locally entered current exchange rate without requesting an
    /// external provider. This remains available when automatic updates are off.
    @MainActor
    @discardableResult
    public func setManualRate(
        base: String,
        quote: String,
        rate: Double,
        effectiveDate: Date = Date()
    ) -> Bool {
        let normalizedBase = base.uppercased()
        let normalizedQuote = quote.uppercased()
        guard Self.validCode(normalizedBase), Self.validCode(normalizedQuote), normalizedBase != normalizedQuote,
              effectiveDate <= Date(), rate.isFinite, rate > 0 else { return false }

        invalidatePendingRequest()
        // A manual observation must not give unrelated older quotes a new date.
        var rates = history.snapshots.last {
            $0.baseCode == normalizedBase && $0.effectiveDate == effectiveDate
        }?.rates ?? [:]
        rates[normalizedBase] = 1
        rates[normalizedQuote] = rate

        let snapshot = ExchangeRateSnapshot(
            baseCode: normalizedBase,
            rates: rates,
            effectiveDate: effectiveDate
        )
        history.append(snapshot)
        let data = ExchangeRateData(
            baseCode: normalizedBase,
            rates: rates,
            lastUpdated: effectiveDate
        )
        rateData = data
        usesManualRate = true
        saveCache(data)
        return true
    }

    /// Removes the active manual rate from the current-rate display. Historical
    /// snapshots remain intact so records already saved with that rate stay stable.
    @MainActor
    public func clearManualRate() {
        invalidatePendingRequest()
        usesManualRate = false
        rateData = nil
        defaults.removeObject(forKey: cacheKey)
        defaults.set(false, forKey: manualRateCacheKey)
    }

    @MainActor public func replaceHistory(_ history: ExchangeRateHistory) {
        invalidatePendingRequest()
        self.history = history
        usesManualRate = false
        rateData = history.snapshots.last { $0.effectiveDate <= Date() }.map {
            ExchangeRateData(baseCode: $0.baseCode, rates: $0.rates, lastUpdated: $0.effectiveDate)
        }
        if let rateData {
            saveCache(rateData)
        } else {
            defaults.removeObject(forKey: cacheKey)
            defaults.removeObject(forKey: manualRateCacheKey)
            defaults.set(try? JSONEncoder().encode(history), forKey: historyCacheKey)
        }
    }

    // MARK: - Persistence

    private func loadCached() {
        usesManualRate = defaults.bool(forKey: manualRateCacheKey)
        if let historyData = defaults.data(forKey: historyCacheKey),
           let decodedHistory = try? JSONDecoder().decode(ExchangeRateHistory.self, from: historyData) {
            history = decodedHistory
        }
        guard let data = defaults.data(forKey: cacheKey),
              let decoded = try? JSONDecoder().decode(ExchangeRateData.self, from: data) else { return }
        rateData = decoded
        if history.snapshots.isEmpty {
            history.append(ExchangeRateSnapshot(baseCode: decoded.baseCode, rates: decoded.rates, effectiveDate: decoded.lastUpdated))
        }
    }

    private func saveCache(_ data: ExchangeRateData) {
        guard let encoded = try? JSONEncoder().encode(data) else { return }
        defaults.set(encoded, forKey: cacheKey)
        if let historyData = try? JSONEncoder().encode(history) {
            defaults.set(historyData, forKey: historyCacheKey)
        }
        defaults.set(usesManualRate, forKey: manualRateCacheKey)
    }

    private static func effectiveDate(from value: String?) -> Date? {
        guard let value else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        guard let date = formatter.date(from: value), formatter.string(from: date) == value else { return nil }
        return date
    }
}

// MARK: - API Response

private struct FrankfurterRateItem: Decodable {
    let date: String
    let base: String
    let quote: String
    let rate: Double
}
