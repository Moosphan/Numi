import NumiCore
import SwiftUI

/// Resolve through persisted IDs only. Legacy subscriptions may have no owner
/// until their first payment, so they are safe only in a single-ledger store.
public struct PlanReceipt {
    let name: String
    let logo: PlanLogo?
    let occurrence: Date?
    let period: Int?
    let records: [NumiCore.Transaction]

    public init?(record: NumiCore.Transaction, subscriptions: [Subscription], plans: [InstallmentPlan],
                 periods: [InstallmentPeriod], ledgers: [Ledger], records: [NumiCore.Transaction]) {
        guard record.type == .expense else { return nil }
        func owns(_ ledgerID: UUID?) -> Bool {
            (ledgerID ?? (ledgers.count == 1 ? ledgers[0].id : nil)) == record.ledgerID
        }
        let ledger = records.lazy.filter { $0.ledgerID == record.ledgerID && $0.type == .expense }
        if let id = record.matchedPlan, let sub = subscriptions.first(where: { $0.id == id && owns($0.ledgerID) }) {
            name = sub.name
            logo = sub.logo
            period = nil
            occurrence = record.planDueDate
            self.records = Array(ledger.filter { $0.matchedPlan == id })
        } else if let item = periods.first(where: { $0.transactionID == record.id }),
                  let plan = plans.first(where: { $0.id == item.planID && owns($0.ledgerID) }) {
            name = plan.name
            logo = plan.logo
            period = item.periodIndex + 1
            occurrence = record.planDueDate ?? item.dueDate
            let ids = Set(periods.lazy.filter { $0.planID == plan.id }.compactMap(\.transactionID))
            self.records = Array(ledger.filter { ids.contains($0.id) })
        } else { return nil }
    }
}

struct PlanReceiptLink: View {
    let receipt: PlanReceipt

    var body: some View {
        NavigationLink {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    label.padding(16).numiCard()
                    PlanChargeHistory(records: receipt.records, open: nil)
                }.padding(16)
            }
            .background(NumiColor.surfacePage)
            .navigationTitle(NumiLocalized.string("plan.linked"))
        } label: {
            HStack {
                label
                Spacer(minLength: 4)
                PicnicIcon(name: "right", size: 16).accessibilityHidden(true)
            }
            .padding(.horizontal, 16).padding(.vertical, 10).contentShape(Rectangle())
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityIdentifier("record.plan")
    }

    private var label: some View {
        HStack(spacing: 12) {
            PlanSymbolBadge(iconName: receipt.period == nil ? "repeat" : "creditcard", logo: receipt.logo)
            VStack(alignment: .leading, spacing: 3) {
                Text(receipt.name).font(NumiFont.bodyStrong)
                let title = receipt.period.map { NumiLocalized.string("installment.period.n", $0) }
                    ?? NumiLocalized.string("plan.linked")
                Text([title, receipt.occurrence?.numiFormatted(.dateTime.year().month().day())]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(NumiColor.textPrimary)
    }
}

struct PlanChargeHistory: View {
    let records: [NumiCore.Transaction]?
    let open: ((NumiCore.Transaction) -> Void)?
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(NumiLocalized.string("plan.charges")).numiSectionHeading()
            if let records, !records.isEmpty {
                LazyVStack(spacing: 0) {
                    ForEach(records.prefix(expanded ? records.count : 3)) { record in
                        if record.id != records.first?.id { NumiInsetDivider(leadingInset: 14) }
                        if let open {
                            Button { open(record) } label: { charge(record) }
                                .buttonStyle(NumiPressStyle())
                                .accessibilityIdentifier("plan.charge." + record.id.uuidString)
                        } else { charge(record) }
                    }
                    if records.count > 3 && !expanded {
                        Button(NumiLocalized.string("plan.moreCharges", records.count)) {
                            withAnimation(NumiMotion.feedback(reduce: reduce)) { expanded = true }
                        }
                        .font(NumiFont.bodyStrong).foregroundStyle(NumiColor.accentDeep)
                        .frame(minHeight: 44)
                    }
                }.numiCard()
            } else {
                Text(NumiLocalized.string(records == nil ? "nm.unavailable" : "plan.emptyCharges"))
                    .font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(16).numiCard()
            }
        }
    }

    private func charge(_ record: NumiCore.Transaction) -> some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                             : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            VStack(alignment: .leading, spacing: 3) {
                let date = record.occurredAt.numiFormatted(.dateTime.year().month().day())
                if let due = record.planDueDate, !Calendar.current.isDate(due, inSameDayAs: record.occurredAt) {
                    Text(due.numiFormatted(.dateTime.year().month().day())).accessibilityLabel(
                        NumiLocalized.string("plan.chargeDate") + " " + due.numiFormatted(.dateTime.year().month().day()))
                    Text(NumiLocalized.string("plan.actualDate", date))
                        .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                } else { Text(date) }
            }
            if !stacked { Spacer(minLength: 0) }
            HStack(spacing: 6) {
                Text(privacy.display(record.amount)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                if open != nil { PicnicIcon(name: "right", size: 14).accessibilityHidden(true) }
            }
        }
        .font(NumiFont.bodyStrong).foregroundStyle(NumiColor.textPrimary)
        .padding(.horizontal, 16).padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).contentShape(Rectangle())
    }
}
