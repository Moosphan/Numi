import SwiftUI
import NumiCore

struct CollectionCard: View {
    let record: NumiCore.Transaction
    let records: [NumiCore.Transaction]
    let update: (CollectionAction) throws -> Void
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @State private var failed = false

    var body: some View {
        let collection = CollectionState(expense: record, records: records)
        VStack(alignment: .leading, spacing: NumiSpacing.s2) {
            if let kind = collection.kind {
                Text(NumiLocalized.string(kind == .refund ? "nm.refund" : "nm.reimburse"))
                Text(NumiLocalized.string("nm.outstanding", privacy.display(collection.remaining)))
                    .font(NumiFont.bodyStrong)
                ForEach(collection.linked) { income in
                    HStack {
                        Text(income.occurredAt.formatted(date: .numeric, time: .omitted))
                        Text(privacy.display(income.amount))
                        Spacer()
                        Button(NumiLocalized.string("nm.unlink")) { perform(.unlink(income.id)) }
                    }
                }
                if collection.remaining.minorUnits > 0 {
                    Menu {
                        ForEach(collection.candidates) { tx in
                            Button(tx.note + " · " + tx.occurredAt.formatted() + " · " + privacy.display(tx.amount)) {
                                perform(.link(tx.id))
                            }
                        }
                    } label: { Text(NumiLocalized.string(collection.candidates.isEmpty ? "nm.noIncome" : "nm.linkIncome")) }
                        .disabled(collection.candidates.isEmpty)
                }
                if collection.linked.isEmpty {
                    Button(NumiLocalized.string("common.cancel")) { perform(.clear) }
                }
            } else {
                HStack {
                    Button(NumiLocalized.string("nm.reimburse")) { perform(.start(.reimbursement)) }
                    Spacer()
                    Button(NumiLocalized.string("nm.refund")) { perform(.start(.refund)) }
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
