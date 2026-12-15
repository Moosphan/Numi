import SwiftUI
import NumiCore

struct ReconcileCard: View {
    let account: Account
    let transactions: [NumiCore.Transaction]
    let save: (Money, String) -> Void
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @State private var actual = ""
    @State private var reason = ""
    @State private var open = false

    var body: some View {
        DisclosureGroup(NumiLocalized.string("nm.check"), isExpanded: $open) {
            VStack(alignment: .leading, spacing: NumiSpacing.s3) {
                let last = account.checks?.last?.date ?? .distantPast
                Text(NumiLocalized.string("nm.since", transactions.filter { $0.occurredAt > last }.count))
                TextField(NumiLocalized.string("nm.actual"), text: $actual).textFieldStyle(NumiTextFieldStyle())
                if let value = try? Money(decimalString: actual, currencyCode: account.balance.currencyCode),
                   let delta = try? value.subtracting(account.balance) {
                    Text(NumiLocalized.string("nm.diff", privacy.display(delta))).font(NumiFont.bodyStrong)
                    TextField(NumiLocalized.string("nm.reason"), text: $reason).textFieldStyle(NumiTextFieldStyle())
                    Button(NumiLocalized.string("nm.confirm")) {
                        save(value, reason)
                        actual = ""
                        reason = ""
                    }
                    .buttonStyle(NumiActionStyle())
                    .disabled(delta.minorUnits != 0 && reason.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                ForEach((account.checks ?? []).reversed()) { check in
                    Text(check.date.formatted() + " · " + check.reason)
                    Text(privacy.display(check.before) + " → " + privacy.display(check.after))
                        .foregroundStyle(NumiColor.textSecondary)
                }
            }.font(NumiFont.bodySmall).padding(.top, NumiSpacing.s3)
        }.font(NumiFont.bodyStrong).tint(NumiColor.accentDeep).padding(NumiSpacing.s4).numiCard()
    }
}
