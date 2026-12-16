import SwiftUI
import NumiCore

struct SavingsCard: View {
    let ledger: Ledger
    let accounts: [Account]
    @AppStorage private var data: Data
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @State private var editing = false
    @State private var total = ""
    @State private var manual = ""
    @State private var date = Date()
    @State private var accountID: UUID?

    init(ledger: Ledger, accounts: [Account]) {
        self.ledger = ledger
        self.accounts = accounts
        _data = AppStorage(wrappedValue: Data(), LedgerBackup.goalKey(ledger.id))
    }

    private var target: SavingsTarget? { try? JSONDecoder().decode(SavingsTarget.self, from: data) }
    private var draft: SavingsTarget? {
        guard let amount = try? Money(decimalString: total, currencyCode: ledger.currencyCode), amount.minorUnits > 0,
              let saved = try? Money(decimalString: manual.isEmpty ? "0" : manual, currencyCode: ledger.currencyCode),
              saved.minorUnits >= 0 else { return nil }
        return SavingsTarget(amount: amount, deadline: date, accountID: accountID, manual: saved)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            Button {
                total = target.map { AccountDraft.decimalText(for: $0.amount) } ?? ""
                manual = target.map { AccountDraft.decimalText(for: $0.manual) } ?? ""
                date = target?.deadline ?? Date()
                accountID = target?.accountID
                editing = true
            } label: {
                HStack {
                    NumiCompanion(.budget, size: 38)
                    Text(NumiLocalized.string("nm.goal")).font(NumiFont.bodyStrong)
                    Spacer()
                    NumiSymbol(systemName: target == nil ? "plus" : "pencil", size: 18)
                }
            }.buttonStyle(NumiPressStyle())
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
                    Text(target.deadline.formatted(date: .numeric, time: .omitted) + " · " +
                         NumiLocalized.string("nm.monthly", privacy.display(status.monthly)))
                } else { Text(NumiLocalized.string("nm.unavailable")) }
            }
        }.font(NumiFont.bodySmall).padding(NumiSpacing.s4).numiCard()
        .numiSheet(isPresented: $editing) {
            ScrollView {
                VStack(spacing: NumiSpacing.s4) {
                    Text(NumiLocalized.string("nm.goal")).numiSectionHeading()
                    TextField(NumiLocalized.string("nm.amount"), text: $total).textFieldStyle(NumiTextFieldStyle())
                    DatePicker(NumiLocalized.string("nm.date"), selection: $date, displayedComponents: .date)
                    Picker(NumiLocalized.string("account.title"), selection: $accountID) {
                        Text(NumiLocalized.string("nm.manual")).tag(UUID?.none)
                        ForEach(accounts.filter { !$0.isHidden && $0.balance.currencyCode == ledger.currencyCode }) {
                            Text($0.localizedDisplayName).tag(Optional($0.id))
                        }
                    }
                    if accountID == nil {
                        TextField(NumiLocalized.string("nm.saved"), text: $manual).textFieldStyle(NumiTextFieldStyle())
                    }
                    Button(NumiLocalized.string("common.save")) {
                        if let draft, let encoded = try? JSONEncoder().encode(draft) { data = encoded; editing = false }
                    }.buttonStyle(NumiActionStyle()).disabled(draft == nil)
                    if target != nil {
                        Button(NumiLocalized.string("common.delete"), role: .destructive) { data = Data(); editing = false }
                    }
                }.padding(NumiSpacing.s5)
            }.presentationDetents([.medium, .large])
        }
    }
}
