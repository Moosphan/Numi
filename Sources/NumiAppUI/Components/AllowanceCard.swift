import SwiftUI
import NumiCore

struct AllowanceCard: View {
    let model: MonthlyAllowance
    let expenses: [NumiCore.Transaction]
    let link: (UpcomingPlanCashflowItem, UUID) -> Void
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @AppStorage("allowance.home") private var home = true
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s2) {
            if let amount = model.available {
                Text(NumiLocalized.string(amount.minorUnits < 0 ? "nm.short" : "nm.left", privacy.display(amount)))
                    .font(NumiFont.bodyStrong)
                if let daily = model.daily {
                    Text(NumiLocalized.string("pace.allowance", privacy.display(daily)))
                }
            } else {
                Text(NumiLocalized.string("nm.incomplete"))
            }
            DisclosureGroup(isExpanded: $expanded) {
                ForEach(model.items) { item in
                    HStack {
                        Text(item.dueDate.formatted(date: .numeric, time: .omitted))
                        Text(item.title)
                        Spacer()
                        Text(privacy.display(item.amount))
                        let matches = expenses.filter { $0.amount == item.amount && $0.matchedPlan == nil }
                        if !matches.isEmpty {
                            Menu {
                                ForEach(matches) { tx in
                                    Button(tx.note + " · " + tx.occurredAt.formatted()) { link(item, tx.id) }
                                }
                            } label: { NumiSymbol(systemName: "link", size: 20).frame(width: 44, height: 44) }
                                .accessibilityLabel(NumiLocalized.string("nm.link"))
                        }
                    }
                }
                Toggle(NumiLocalized.string("nm.home"), isOn: $home).toggleStyle(NumiSwitchStyle())
            } label: {
                Text(NumiLocalized.string("nm.reserve", model.reserved.map { privacy.display($0) } ?? "—"))
            }
        }
        .font(NumiFont.bodySmall).tint(NumiColor.accentDeep)
        .padding(NumiSpacing.s4).numiCard().accessibilityIdentifier("plans.flexible")
    }
}
