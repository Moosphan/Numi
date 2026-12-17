import SwiftUI
import NumiCore

struct SavingsCard: View {
    let ledger: Ledger
    let accounts: [Account]
    @AppStorage private var data: Data
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @State private var editing = false

    init(ledger: Ledger, accounts: [Account]) {
        self.ledger = ledger
        self.accounts = accounts
        _data = AppStorage(wrappedValue: Data(), LedgerBackup.goalKey(ledger.id))
    }

    private var target: SavingsTarget? { try? JSONDecoder().decode(SavingsTarget.self, from: data) }

    var body: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            Button {
                editing = true
            } label: {
                HStack {
                    NumiCompanion(.budget, size: 38)
                    Text(NumiLocalized.string("nm.goal")).font(NumiFont.bodyStrong)
                    Spacer()
                    NumiSymbol(systemName: target == nil ? "plus" : "pencil", size: 18)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(NumiPressStyle())
            .accessibilityLabel(NumiLocalized.string("nm.goal"))
            .accessibilityIdentifier("goal.edit")
            if let target {
                if target.amount.currencyCode == ledger.currencyCode,
                   let status = target.progress(accounts: accounts, today: Date(), calendar: .current) {
                    if !privacy.isHidden && status.saved.minorUnits >= target.amount.minorUnits {
                        Celebration()
                    }
                    Text(privacy.display(status.saved) + " / " + privacy.display(target.amount))
                    if !privacy.isHidden {
                        NumiBudgetTrack(progress: max(0, min(1, Double(status.saved.minorUnits) / Double(target.amount.minorUnits))),
                                        color: NumiColor.accentPrimary, showMarker: false)
                    }
                    Text(target.deadline.numiFormatted(.dateTime.year().month().day()) + " · " +
                         (privacy.isHidden || status.monthly.minorUnits > 0
                            ? NumiLocalized.string("nm.monthly", privacy.display(status.monthly))
                            : NumiLocalized.string("goal.reached")))
                        .foregroundStyle(NumiColor.textSecondary)
                } else { Text(NumiLocalized.string("nm.unavailable")) }
            }
        }.font(NumiFont.bodySmall).padding(NumiSpacing.s4).numiCard()
        .numiSheet(isPresented: $editing) {
            SavingsGoalEditor(target: target, currencyCode: ledger.currencyCode, accounts: accounts) { value in
                if let value {
                    guard let encoded = try? JSONEncoder().encode(value) else { return }
                    data = encoded
                } else {
                    data = Data()
                }
                editing = false
            }
        }
    }
}
