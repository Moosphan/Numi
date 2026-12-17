import SwiftUI
import NumiCore

struct CollectionCard: View {
    let record: NumiCore.Transaction
    let records: [NumiCore.Transaction]
    let accounts: [Account]
    @State private var receiving = false
    let update: (CollectionAction) throws -> Void
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @State private var failed = false

    var body: some View {
        let collection = CollectionState(expense: record, records: records)
        VStack(alignment: .leading, spacing: NumiSpacing.s2) {
            if let kind = collection.kind {
                let advance = record.splitID != nil && kind == .reimbursement
                if advance {
                    let settled = collection.remaining.minorUnits == 0
                    NumiValueRow(title: NumiLocalized.string(settled ? "split.done" : "split.owed"), icon: "creditcard") {
                        Text(privacy.display(settled ? record.amount : collection.remaining))
                    }
                } else {
                    Text(NumiLocalized.string(kind == .refund ? "nm.refund" : "nm.reimburse"))
                    Text(NumiLocalized.string("nm.outstanding", privacy.display(collection.remaining)))
                        .font(NumiFont.bodyStrong)
                }
                ForEach(collection.linked) { income in
                    HStack {
                        Text(income.occurredAt.formatted(date: .numeric, time: .omitted))
                        Text(privacy.display(income.amount))
                        Spacer()
                        Button(NumiLocalized.string("nm.unlink")) { perform(.unlink(income.id)) }
                    }
                }
                if collection.remaining.minorUnits > 0 {
                    Button(NumiLocalized.string(advance ? "split.receive" : "settle.receive")) { receiving = true }
                        .buttonStyle(NumiActionStyle()).accessibilityIdentifier("split.receive")
                        .numiSheet(isPresented: $receiving) {
                            CollectionReceipt(advance: advance, remaining: collection.remaining, accounts: accounts.filter {
                                !$0.isHidden && $0.balance.currencyCode == record.amount.currencyCode
                            }, update: update)
                        }
                    if !advance || !collection.candidates.isEmpty {
                        Menu {
                            ForEach(collection.candidates) { tx in
                                Button(tx.note + " · " + tx.occurredAt.formatted() + " · " + privacy.display(tx.amount)) {
                                    perform(.link(tx.id))
                                }
                            }
                        } label: { Text(NumiLocalized.string(collection.candidates.isEmpty ? "nm.noIncome" : "nm.linkIncome")) }
                            .disabled(collection.candidates.isEmpty)
                    }
                }
                if collection.linked.isEmpty && (record.splitID == nil || kind == .refund) {
                    Button(NumiLocalized.string("common.cancel")) { perform(.clear) }
                }
            } else {
                HStack {
                    if record.splitID == nil {
                        Button(NumiLocalized.string("nm.reimburse")) { perform(.start(.reimbursement)) }
                            .accessibilityIdentifier("settle.start.reimbursement")
                    }
                    Spacer()
                    Button(NumiLocalized.string("nm.refund")) { perform(.start(.refund)) }
                        .accessibilityIdentifier("settle.start.refund")
                }
            }
            if failed { Text(NumiLocalized.string("nm.conflictLink")).foregroundStyle(NumiColor.expenseText) }
        }.font(NumiFont.bodySmall).tint(NumiColor.accentDeep).padding(NumiSpacing.s4)
    }

    private func perform(_ action: CollectionAction) {
        do { try update(action); failed = false }
        catch { failed = true }
    }
}

private struct CollectionReceipt: View {
    let advance: Bool
    let remaining: Money
    let accounts: [Account]
    let update: (CollectionAction) throws -> Void
    @State private var text = ""
    @State private var account: UUID?
    @State private var failed = false
    @State private var saved = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.privacyAmountDisplayPolicy) private var privacy

    var body: some View {
        let value = try? Money(decimalString: text, currencyCode: remaining.currencyCode)
        NavigationStack {
            NumiEditorContent {
                NumiFormGroup {
                    NumiValueRow(title: NumiLocalized.string(advance ? "split.owed" : "settle.pending")) { Text(privacy.display(remaining)) }
                    Divider()
                    PlanAccountField(accounts: accounts, selection: $account, id: "split.receive.account")
                    Divider()
                    NumiEntryRow(title: NumiLocalized.string("record.amount"), text: $text,
                                 id: "split.receive.amount", currency: remaining.currencyCode)
                }
                if failed { Text(NumiLocalized.string("nm.conflictLink")).foregroundStyle(NumiColor.negativeText) }
                Button(NumiLocalized.string(advance ? "split.receive" : "settle.receive")) {
                    guard let value, let account, !saved else { return }
                    do {
                        try update(.receive(account: account, amount: value))
                        saved = true
                        dismiss()
                    } catch { failed = true }
                }.buttonStyle(NumiActionStyle()).accessibilityIdentifier("split.receive.confirm")
                    .disabled(saved || account == nil || (value?.minorUnits ?? 0) <= 0 || (value?.minorUnits ?? 0) > remaining.minorUnits)
            }
            .navigationTitle(NumiLocalized.string(advance ? "split.receive" : "settle.receive"))
            .toolbar { ToolbarItem(placement: .cancellationAction) {
                Button(NumiLocalized.string("common.cancel")) { dismiss() }
            } }
            .onAppear { account = accounts.first?.id }
        }
    }
}
