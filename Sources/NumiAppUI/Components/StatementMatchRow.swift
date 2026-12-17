import SwiftUI
import NumiCore

struct StatementMatchRow: View {
    let row: CSVImportCandidate
    let options: [WalletResolution]
    @Binding var selection: StatementSelection
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let tx = row.transaction
        let kind = options.first?.kind ?? .payment
        VStack(alignment: .leading, spacing: 6) {
            Text(NumiLocalized.string(kind == .payment ? "reconcile.payment" :
                (kind == .refund ? "reconcile.refund" : "reconcile.transfer"))).numiBadge()
            HStack {
                Text(tx.note.isEmpty ? NumiLocalized.string("record." + tx.type.rawValue) : tx.note)
                Spacer()
                Text(privacy.display(tx.amount)).monospacedDigit()
            }.font(NumiFont.bodyStrong)
            Text("#" + String(row.line) + " · " + tx.occurredAt.numiFormatted(.dateTime.year().month().day().hour().minute()))
                .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
            ForEach(options, id: \.existing.id) { option in
                let prior = option.existing
                let label = NumiLocalized.string(kind == .refund ? "reconcile.acceptRefund" : "reconcile.link")
                let detail = [prior.note, prior.occurredAt.numiFormatted(.dateTime.year().month().day().hour().minute()),
                              privacy.display(prior.amount)].filter { !$0.isEmpty }.joined(separator: " · ")
                choice(label, detail: detail, selected: selection.links[row.line] == option,
                       id: "statement.link." + String(row.line)) { selection.link(option, line: row.line) }
            }
            if kind == .payment {
                choice(NumiLocalized.string("reconcile.separate"), detail: nil, selected: selection.includes(row),
                       id: "statement.row." + String(row.line)) { selection.toggle(row) }
            }
        }.padding(14)
    }

    private func choice(_ title: String, detail: String?, selected: Bool, id: String,
                        perform: @escaping () -> Void) -> some View {
        Button {
            withAnimation(NumiMotion.press(reduce: reduce), perform)
        } label: {
            HStack(spacing: 10) {
                NumiCheck(selected: selected)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(NumiFont.bodySmall.weight(.bold))
                    if let detail {
                        Text(detail).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                    }
                }.multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).padding(.vertical, 7).frame(minHeight: 44)
            .background(NumiPaper(fill: selected ? NumiColor.iconBackground : NumiColor.surfaceCardSubtle, radius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityIdentifier(id).accessibilityAddTraits(selected ? .isSelected : [])
    }
}
