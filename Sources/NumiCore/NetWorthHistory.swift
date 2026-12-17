import Foundation

/// Account balances are shared across ledgers. Undo movements from every ledger, then
/// value each reconstructed balance at that close, never at a later exchange rate.
public struct NetWorthHistory: Sendable {
    public struct Point: Identifiable, Sendable {
        public let date: Date
        public let net: Money?
        public var id: Date { date }
    }

    public let daily: [Point]
    public let monthly: [Point]
    public let debt: Money?
    public let liquid: Money?
    public let coverageMonths: Double?
    public let missingValue: Bool
    public let accountCount: Int

    public init(accounts: [Account], records: [Transaction], currency: String, rates: ExchangeRateHistory,
                now: Date, calendar: Calendar) throws {
        let included = accounts.filter(\.isIncludedInAssets)
        accountCount = included.count
        let today = calendar.startOfDay(for: now)
        func closes(_ component: Calendar.Component, count: Int) -> [Date] {
            // Anchor at a boundary so that the end of a short month doesn't shift the next one.
            guard let start = calendar.dateInterval(of: component, for: now)?.start else { return [now] }
            return (0..<(count - 1)).reversed().compactMap { offset in
                calendar.date(byAdding: component, value: -offset, to: start).map {
                    Date(timeIntervalSinceReferenceDate: $0.timeIntervalSinceReferenceDate.nextDown)
                }
            } + [now]
        }
        let days = closes(.day, count: 30), months = closes(.month, count: 12)
        var balances = Dictionary(uniqueKeysWithValues: included.map { ($0.id, $0.balance) })
        let rows = records.filter { row in
            row.accountID.map { balances[$0] != nil } == true || row.targetAccountID.map { balances[$0] != nil } == true
        }.sorted { $0.occurredAt > $1.occurredAt }
        var checks = included.flatMap { account in (account.checks ?? []).map { (account.id, $0) } }
            .sorted { $0.1.date < $1.1.date }
        let earliest = min(rows.last?.occurredAt ?? now, checks.first?.1.date ?? now, now)
        // A principal receipt creates a payable. A disbursement creates a receivable.
        // Include the whole loan when the originating account participates in assets.
        let loans = Dictionary(grouping: records.filter { $0.loanID != nil }, by: \.loanID)
        var positions: [UUID: Money] = [:]
        var loanEvents: [Transaction] = []
        for group in loans.values {
            guard let head = group.first(where: { $0.loanID == $0.id }),
                  let account = head.accountID, balances[account] != nil else { continue }
            guard let loan = Settlement.loan(group) else { throw CocoaError(.coderInvalidValue) }
            positions[loan.id] = loan.kind == .borrowed
                ? try Money.zero(currencyCode: loan.remaining.currencyCode).subtracting(loan.remaining) : loan.remaining
            loanEvents.append(contentsOf: group)
        }
        loanEvents.sort { $0.occurredAt < $1.occurredAt }
        var index = 0
        var history: [Date: Money] = [:]
        var currentDebt: Money?, cash: Money?
        var missing = false
        let zero = Money.zero(currencyCode: currency)
        for date in Set(days + months).sorted(by: >) where date >= earliest && !included.isEmpty {
            while index < rows.count, rows[index].occurredAt > date {
                let row = rows[index]
                if let id = row.accountID, let balance = balances[id] {
                    balances[id] = try row.type == .income ? balance.subtracting(row.amount) : balance.adding(row.amount)
                }
                if row.type == .transfer, let target = row.targetAccountID, let balance = balances[target] {
                    balances[target] = try balance.subtracting(row.amount)
                }
                index += 1
            }
            while let (id, check) = checks.last, check.date > date {
                balances[id] = try balances[id]?.subtracting(check.after.subtracting(check.before))
                checks.removeLast()
            }
            while let event = loanEvents.last, event.occurredAt > date, let id = event.loanID, let position = positions[id] {
                positions[id] = try event.type == .income ? position.adding(event.amount) : position.subtracting(event.amount)
                loanEvents.removeLast()
            }
            var net = zero, owing = zero, available = zero
            func include(_ amount: Money, liquid: Bool) throws {
                guard amount.minorUnits != 0 else { return }
                guard let value = rates.convert(amount, to: currency, on: date) else {
                    throw TransactionSummaryError.missingExchangeRate(sourceCurrencyCode: amount.currencyCode, targetCurrencyCode: currency)
                }
                net = try net.adding(value)
                if value.minorUnits < 0 { owing = try owing.subtracting(value) }
                else if liquid { available = try available.adding(value) }
            }
            do {
                for account in included {
                    if let value = balances[account.id] {
                        try include(value, liquid: [.cash, .debitCard, .wechat, .alipay].contains(account.type))
                    }
                }
                for value in positions.values { try include(value, liquid: false) }
                history[date] = net
                if date == now { currentDebt = owing; cash = available }
            } catch { missing = true }
        }
        // Date.FormatStyle rounds sub-millisecond closes up to the next midnight.
        // Keep the precise cut-off for valuation, but publish its local calendar day.
        func point(_ close: Date) -> Point {
            Point(date: calendar.startOfDay(for: close), net: history[close])
        }
        daily = days.map(point)
        monthly = months.map(point)
        missingValue = missing
        debt = currentDebt
        liquid = cash
        if let cash, let start = calendar.date(byAdding: .day, value: -89, to: today),
           let oldest = records.filter({ $0.reportingType == .expense }).map(\.occurredAt).min(),
           calendar.startOfDay(for: oldest) <= start,
           let spent = try? BudgetSpendingCalculator.spending(from: records, currencyCode: currency,
               exchangeRateHistory: rates, interval: DateInterval(start: start, end: calendar.dateInterval(of: .day, for: now)?.end ?? now),
               through: now), spent.minorUnits > 0 {
            coverageMonths = Double(cash.minorUnits) * 3 / Double(spent.minorUnits)
        } else { coverageMonths = nil }
    }
}
