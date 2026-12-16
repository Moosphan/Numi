import SwiftUI
import NumiCore

public struct MonthlyReceipt {
    let category: String
    let before: Money
    let after: Money
    let rows: [NumiCore.Transaction]

    init?(previous: [NumiCore.Transaction], current: [NumiCore.Transaction],
          categories: [NumiCore.Category], currency: String, history: ExchangeRateHistory) {
        guard !previous.isEmpty, !current.isEmpty else { return nil }
        let ids = Set((previous + current).filter { $0.reportingType == .expense }.compactMap(\.reportingCategory))
        func sums(_ records: [NumiCore.Transaction]) throws -> [UUID: Money] {
            var result: [UUID: Money] = [:]
            for row in records where row.reportingType == .expense {
                guard let key = row.reportingCategory else { continue }
                let value = try TransactionSummary.monthly(transactions: [row], currencyCode: currency,
                                                           exchangeRateHistory: history).expense
                result[key] = try (result[key] ?? .zero(currencyCode: currency)).adding(value)
            }
            return result
        }
        guard let old = try? sums(previous), let new = try? sums(current), !old.isEmpty, !new.isEmpty else { return nil }
        func difference(_ id: UUID) -> Decimal {
            abs(Decimal(new[id]?.minorUnits ?? 0) - Decimal(old[id]?.minorUnits ?? 0))
        }
        guard let id = ids.sorted(by: { $0.uuidString < $1.uuidString }).max(by: { difference($0) < difference($1) }),
              difference(id) > 0 else { return nil }
        category = categories.first { $0.id == id }?.localizedDisplayName ?? NumiLocalized.string("other.fallback")
        before = old[id] ?? .zero(currencyCode: currency)
        after = new[id] ?? .zero(currencyCode: currency)
        rows = (current + previous).filter { $0.reportingType == .expense && $0.reportingCategory == id }
            .sorted { $0.occurredAt > $1.occurredAt }
    }
}

struct MonthlyReceiptView: View {
    let model: MonthlyReceipt
    let budget: () -> Void
    @Environment(\.growth) private var growth
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            HStack {
                NumiCompanion(.report, size: 42)
                Text(NumiLocalized.string("nm.receipt")).font(NumiFont.bodyStrong)
                Spacer()
            }
            DisclosureGroup(isExpanded: $expanded) {
                LazyVStack(spacing: NumiSpacing.s2) {
                    ForEach(model.rows) { row in
                        HStack {
                            Text(row.occurredAt.formatted(date: .numeric, time: .omitted))
                            Text(row.note).lineLimit(1)
                            Spacer()
                            Text((row.isRefundReceipt ? "−" : "") + row.amount.formatted())
                        }
                    }
                }.font(NumiFont.footnote).padding(.vertical, NumiSpacing.s3)
            } label: {
                Text(NumiLocalized.string("nm.delta", model.category,
                    InsightsReportFormatter.deltaText(current: model.after, previous: model.before)))
            }
            .onChange(of: expanded) { _, value in if value { growth?.send(.reviewed) } }
            Text(model.before.formatted() + " → " + model.after.formatted()).font(NumiFont.bodyStrong)
            Button(NumiLocalized.string(model.after.minorUnits > model.before.minorUnits ? "nm.setBudget" : "nm.saveMore"),
                   action: budget).buttonStyle(NumiPressStyle())
        }.font(NumiFont.bodySmall).tint(NumiColor.accentDeep).padding(NumiSpacing.s4).numiCard()
    }
}
