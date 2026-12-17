import SwiftUI
import NumiCore

struct RecurringEditor: View {
    let ledger: Ledger
    let categories: [NumiCore.Category]
    let accounts: [Account]
    let actions: FinancialActions
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var income = true
    @State private var account: UUID?
    @State private var category: UUID?
    @State private var name = ""
    @State private var price = ""
    @State private var variable = false
    @State private var automatic = false
    @State private var first = Date()
    @State private var weekend = RecurringRule.Weekend.unchanged
    @State private var count = ""
    @State private var limit = false
    @State private var end = Date()
    @State private var failed = false
    @State private var id = UUID()

    private var choices: [NumiCore.Category] {
        categories.filter { !$0.isHidden && $0.kind == (income ? .income : .expense) }
    }
    private var sources: [Account] { accounts.filter { !$0.isHidden && $0.balance.currencyCode == ledger.currencyCode } }
    private var rule: RecurringRule? {
        guard let source = sources.first(where: { $0.id == account }),
              let selected = choices.first(where: { $0.id == category }), count.isEmpty || Int(count) != nil else { return nil }
        let value = PlanPaymentDraft.parse(price, currency: ledger.currencyCode)
        guard variable || value != nil else { return nil }
        return RecurringRule(id: id, ledgerID: ledger.id, accountID: source.id, categoryID: selected.id,
            name: name.isEmpty ? selected.localizedDisplayName : name, income: income, amount: variable ? nil : value,
            first: first, weekend: weekend, count: Int(count), end: limit ? end : nil, automatic: automatic)
    }
    var body: some View {
        NavigationStack {
            NumiEditorContent {
                NumiTabs(selection: $income, values: [true, false], prefix: "flow.income.") {
                    NumiLocalized.string($0 ? "record.income" : "record.expense")
                }
                NumiFormGroup {
                    NumiEntryRow(title: NumiLocalized.string("flow.name"), text: $name, id: "flow.name",
                                 hint: choices.first { $0.id == category }?.localizedDisplayName ?? "")
                    Divider()
                    NumiMenuRow(title: NumiLocalized.string("record.category"), selection: $category,
                                values: choices.map { Optional($0.id) }, id: "flow.category") { value in
                        choices.first { $0.id == value }?.localizedDisplayName ?? "—"
                    }
                    Divider()
                    PlanAccountField(accounts: sources, selection: $account, id: "flow.account")
                    Divider()
                    option("flow.variable", $variable)
                    if !variable {
                        NumiEntryRow(title: NumiLocalized.string("record.amount"), text: $price, id: "flow.price",
                                     currency: ledger.currencyCode)
                        option("flow.auto", $automatic)
                    }
                }
                NumiFormGroup(heading: NumiLocalized.string("flow.monthly")) {
                    NumiDayRow(title: NumiLocalized.string("billing.start"), date: $first,
                               earliest: Calendar.current.startOfDay(for: Date()))
                    Divider()
                    NumiMenuRow(title: NumiLocalized.string("flow.weekend"), selection: $weekend,
                                values: RecurringRule.Weekend.allCases, id: "flow.weekend") {
                        NumiLocalized.string("flow." + $0.rawValue)
                    }
                    Divider()
                    NumiEntryRow(title: NumiLocalized.string("flow.count"), text: $count, id: "flow.count",
                                 integer: true, hint: NumiLocalized.string("plan.optional"))
                    Divider()
                    option("renew.limit", $limit)
                    if limit { NumiDayRow(title: NumiLocalized.string("flow.end"), date: $end, earliest: first) }
                }
                if let day = rule?.due() {
                    Text(NumiLocalized.string("flow.first", day.numiFormatted(.dateTime.year().month().day())))
                        .font(NumiFont.bodyStrong)
                    Text(NumiLocalized.string(rule?.automatic == true ? "flow.autoHint" : "flow.manualHint"))
                        .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                } else { Text(NumiLocalized.string("flow.check")).font(NumiFont.footnote) }
                if failed { Text(NumiLocalized.string("nm.unavailable")).foregroundStyle(NumiColor.negativeText) }
            }
            .animation(NumiMotion.tab(reduce: reduce), value: variable)
            .animation(NumiMotion.tab(reduce: reduce), value: limit)
            .onAppear {
                account = sources.first?.id
                category = choices.first { $0.builtInKey == "category.default.income.salary" }?.id ?? choices.first?.id
            }
            .onChange(of: income) { _,_ in category = choices.first?.id }
            .navigationTitle(NumiLocalized.string("flow.add"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(NumiLocalized.string("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(NumiLocalized.string("common.save")) {
                        guard let rule else { return }
                        do { try actions.create(rule); dismiss() } catch { failed = true }
                    }.disabled(rule?.due() == nil).accessibilityIdentifier("flow.save")
                }
            }
        }
    }

    private func option(_ key: String, _ value: Binding<Bool>) -> some View {
        Toggle(NumiLocalized.string(key), isOn: value).toggleStyle(NumiSwitchStyle())
            .font(NumiFont.bodySmall).frame(minHeight: 48).accessibilityIdentifier(key)
    }
}
