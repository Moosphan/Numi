import SwiftUI
import NumiCore

struct SplitExpenseView: View {
    private struct Line: Identifiable {
        let id = UUID()
        var amount = ""
        var account: UUID?
        var category: UUID?
        var collect = false
    }

    let ledger: Ledger
    let categories: [NumiCore.Category]
    let accounts: [Account]
    let initial: TransactionDraft
    let save: (SplitExpense) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @State private var date = Date()
    @State private var note = ""
    @State private var total = ""
    @State private var lines: [Line] = []
    @State private var failed = false
    @State private var submitted = false
    private var code: String { ledger.currencyCode }
    private var money: Money? { try? Money(decimalString: total, currencyCode: code) }

    private var split: SplitExpense? {
        guard let money else { return nil }
        var parts = [SplitExpense.Part]()
        for line in lines {
            guard let account = line.account, let category = line.category else { return nil }
            let value = line.id == lines.last?.id ? nil : try? Money(decimalString: line.amount, currencyCode: code)
            parts.append(.init(accountID: account, categoryID: category, amount: value, collect: line.collect))
        }
        return SplitExpense(ledgerID: ledger.id, total: money, date: date,
                            note: note.trimmingCharacters(in: .whitespacesAndNewlines), parts: parts)
    }

    var body: some View {
        let preview = split
        NavigationStack {
            NumiEditorContent {
                NumiFormGroup {
                    NumiEntryRow(title: NumiLocalized.string("split.total"), text: $total, id: "split.total", currency: code)
                    Divider()
                    NumiDayRow(title: NumiLocalized.string("record.date"), date: $date)
                    Divider()
                    NumiEntryRow(title: NumiLocalized.string("record.note"), text: $note, id: "split.note")
                }
                HStack {
                    Text(NumiLocalized.string("split.parts")).numiSectionHeading()
                    Spacer()
                    Button(NumiLocalized.string("split.equal")) { divide() }
                        .disabled((money?.minorUnits ?? 0) < Int64(lines.count) || privacy.isHidden)
                        .accessibilityIdentifier("split.equal")
                    Button { add() } label: {
                        NumiSymbol(systemName: "plus", size: 22).frame(width: 44, height: 44)
                    }.accessibilityLabel(NumiLocalized.string("split.add")).accessibilityIdentifier("split.add")
                }.buttonStyle(NumiPressStyle())
                ForEach($lines) { $line in
                    let index = lines.firstIndex { $0.id == line.id } ?? 0
                    part($line, index: index, remainder: preview?.rows.last?.amount)
                }
                if let preview {
                    NumiFormGroup {
                        NumiValueRow(title: NumiLocalized.string("split.mine")) { Text(privacy.display(preview.personal)) }
                        if let left = try? preview.total.subtracting(preview.personal), left.minorUnits > 0 {
                            NumiValueRow(title: NumiLocalized.string("split.owed")) { Text(privacy.display(left)) }
                        }
                    }
                } else {
                    Text(NumiLocalized.string("split.hint")).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                }
                if failed { Text(NumiLocalized.string("error.record.save.failed")).foregroundStyle(NumiColor.negativeText) }
                Text(NumiLocalized.string("split.help")).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
            }
            .navigationTitle(NumiLocalized.string("split.title"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NumiLocalized.string("common.cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(NumiLocalized.string("common.save")) {
                        guard let preview, !submitted else { return }
                        do { try save(preview); submitted = true; dismiss() } catch { failed = true }
                    }.disabled(preview == nil || submitted).accessibilityIdentifier("split.save")
                }
            }
            .onAppear {
                if lines.isEmpty {
                    total = initial.amount.map(AccountDraft.decimalText(for:)) ?? ""
                    note = initial.note ?? ""
                    date = initial.occurredAt ?? Date()
                    let first = Line(account: initial.accountID ?? accounts.first?.id,
                                     category: initial.categoryID ?? categories.first?.id)
                    lines = [first, Line(account: first.account, category: first.category)]
                }
            }
        }
    }

    private func part(_ item: Binding<Line>, index: Int, remainder: Money?) -> some View {
        let prefix = "split.\(index)."
        return NumiFormGroup {
            HStack {
                Text("#\(index + 1)").font(NumiFont.bodyStrong)
                NumiTabs(selection: item.collect, values: [false, true], prefix: prefix) {
                    NumiLocalized.string($0 ? "split.advance" : "split.mine")
                }
                if lines.count > 2 {
                    Button {
                        let id = item.wrappedValue.id
                        withAnimation(NumiMotion.feedback(reduce: reduce)) { lines.removeAll { $0.id == id } }
                    } label: { NumiSymbol(systemName: "trash", size: 19).frame(width: 44, height: 44) }
                    .buttonStyle(NumiPressStyle()).accessibilityLabel(NumiLocalized.string("common.delete"))
                }
            }.padding(.vertical, 8)
            PlanAccountField(accounts: accounts, selection: item.account, id: prefix + "account")
            NumiMenuRow(title: NumiLocalized.string("record.category"), icon: "tag.fill",
                        selection: item.category, values: categories.map { Optional($0.id) }, id: prefix + "category") { id in
                categories.first { $0.id == id }?.localizedDisplayName ?? NumiLocalized.string("empty.no.category")
            }
            Divider()
            if index == lines.count - 1 {
                NumiValueRow(title: NumiLocalized.string("split.remainder")) {
                    Text(remainder.map { privacy.display($0) } ?? "—").accessibilityIdentifier("split.remainder")
                }
            } else {
                NumiEntryRow(title: NumiLocalized.string("record.amount"), text: item.amount, id: prefix + "amount", currency: code)
            }
        }
    }

    private func add() {
        let next = Line(account: lines.last?.account, category: lines.last?.category)
        withAnimation(NumiMotion.feedback(reduce: reduce)) { lines.append(next) }
    }

    private func divide() {
        guard let money, !lines.isEmpty else { return }
        let each = money.minorUnits / Int64(lines.count)
        var extra = money.minorUnits % Int64(lines.count)
        for index in lines.indices.dropLast() {
            let value = Money(minorUnits: each + (extra > 0 ? 1 : 0), currencyCode: code)
            lines[index].amount = AccountDraft.decimalText(for: value)
            extra -= 1
        }
    }
}

struct SplitBreakdown: View {
    let rows: [NumiCore.Transaction]
    let accounts: [Account]
    let categories: [NumiCore.Category]
    @Environment(\.privacyAmountDisplayPolicy) private var privacy

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(NumiLocalized.string("split.title")).numiSectionHeading()
                Spacer()
                if let first = rows.first,
                   let total = try? rows.dropFirst().reduce(first.amount, { try $0.adding($1.amount) }) {
                    Text(privacy.display(total)).font(NumiFont.bodyStrong)
                }
            }
            ForEach(rows) { row in
                HStack {
                    let name = categories.first { $0.id == row.categoryID }?.localizedDisplayName ?? "—"
                    let account = accounts.first { $0.id == row.accountID }?.localizedDisplayName ?? "—"
                    VStack(alignment: .leading, spacing: 3) {
                        Text(name + " · " + account).font(NumiFont.bodyStrong)
                        Text(NumiLocalized.string(row.reimbursementID == nil ? "split.mine" : "split.advance"))
                            .foregroundStyle(NumiColor.textSecondary).font(NumiFont.footnote)
                    }
                    Spacer()
                    Text(privacy.display(row.amount)).font(NumiFont.bodyStrong)
                }
            }
        }.padding(16)
    }
}
