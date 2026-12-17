import SwiftUI
import NumiCore

public struct SettlementActions {
    let load: (UUID) throws -> [Settlement]
    let post: (UUID, LoanAction, UUID, Money) throws -> Void
    public init(load: @escaping (UUID) throws -> [Settlement],
                post: @escaping (UUID, LoanAction, UUID, Money) throws -> Void) {
        self.load = load
        self.post = post
    }
}

struct SettlementsView: View {
    let ledger: Ledger
    let accounts: [Account]
    let categories: [NumiCore.Category]
    let revision: Int
    let actions: SettlementActions
    let open: (UUID) -> Void
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var phase
    @ObservedObject private var theme = NumiThemeController.shared
    @State private var items: [Settlement] = []
    @State private var failed = false
    @State private var closed = false
    @State private var editor: LoanEditor?
    @State private var expanded = Set<UUID>()

    private func refresh() {
        do {
            items = try actions.load(ledger.id)
            failed = false
        } catch { failed = true }
    }

    var body: some View {
        let visible = items.filter { ($0.status == .settled) == closed }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                NumiTabs(selection: $closed, values: [false, true], prefix: "settle.closed.") {
                    NumiLocalized.string($0 ? "settle.closed" : "settle.open")
                }
                if failed {
                    Button(NumiLocalized.string("settle.retry"), action: refresh)
                        .buttonStyle(NumiActionStyle(primary: false))
                } else if visible.isEmpty {
                    VStack(spacing: 10) {
                        PicnicIcon(name: "receipt", size: 64)
                        Text(NumiLocalized.string(closed ? "settle.noneClosed" : "settle.empty")).font(NumiFont.bodyStrong)
                        Text(NumiLocalized.string("settle.guide")).font(NumiFont.bodySmall)
                            .foregroundStyle(NumiColor.textSecondary).multilineTextAlignment(.center)
                    }.frame(maxWidth: .infinity).padding(24).numiCard()
                } else {
                    ForEach(visible) { item in card(item) }
                }
            }
            .padding(16).padding(.bottom, 92)
            .animation(NumiMotion.tab(reduce: reduce), value: closed)
        }
        .background(NumiColor.surfacePage)
        .foregroundStyle(NumiColor.textPrimary)
        .navigationTitle(NumiLocalized.string("settle.title")).modifier(LargeTitleNavigationChrome())
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { editor = LoanEditor(item: nil) } label: {
                    HStack(spacing: 4) {
                        NumiSymbol(systemName: "plus", size: 18)
                        Text(NumiLocalized.string("loan.new")).font(NumiFont.bodyStrong)
                    }
                }.accessibilityIdentifier("loan.new")
            }
        }
        .onChange(of: revision, initial: true) { _, _ in refresh() }
        .onChange(of: phase) { _, value in if value == .active { refresh() } }
        .numiSheet(item: $editor) { draft in
            let code = draft.item?.remaining.currencyCode ?? ledger.currencyCode
            LoanForm(item: draft.item, code: code, accounts: accounts.filter { !$0.isHidden && $0.balance.currencyCode == code }) {
                action, account, amount in
                try actions.post(ledger.id, action, account, amount)
                refresh()
                if let id = draft.item?.id {
                    closed = items.first { $0.id == id }?.status == .settled
                    expanded.insert(id)
                } else { closed = false }
                editor = nil
            }
        }
    }

    private func card(_ item: Settlement) -> some View {
        let row = item.original
        let isLoan = row.loanID != nil
        let subtitle = row.note.isEmpty ? RuntimeLocalizedDisplay.categoryName(for: row, categories: categories) : row.note
        let status = (isLoan ? "loan." : "settle.") + item.status.rawValue
        let amount = closed ? row.amount : item.remaining
        return VStack(alignment: .leading, spacing: 10) {
            Button { open(row.id) } label: {
                HStack(spacing: 10) {
                    PlanSymbolBadge(iconName: isLoan ? "arrow.left.arrow.right" : "creditcard")
                    VStack(alignment: .leading, spacing: 4) {
                        Text(NumiLocalized.string("settle." + item.kind.rawValue) + " · " + subtitle)
                            .font(NumiFont.bodyStrong).lineLimit(2)
                        Text(row.occurredAt.numiFormatted(.dateTime.year().month().day()) + " · " +
                             RuntimeLocalizedDisplay.accountName(for: row.accountID, accounts: accounts))
                            .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                    }
                    Spacer(minLength: 0)
                    NumiSymbol(systemName: "chevron.right", size: 16)
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("settle.original." + row.id.uuidString)
            Divider()
            if item.status == .partial {
                HStack {
                    Text(NumiLocalized.string("settle.original"))
                    Spacer()
                    Text(privacy.display(row.amount))
                }.font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
            }
            NumiValueRow(title: NumiLocalized.string(status)) {
                Text(privacy.display(amount)).minimumScaleFactor(0.65).lineLimit(1)
                    .accessibilityIdentifier("settle.amount." + item.status.rawValue)
            }
            if let due = row.loanDue, !closed {
                let late = due < Date()
                Text(NumiLocalized.string(late ? "loan.overdue" : "loan.due") + " · " + due.numiFormatted(.dateTime.year().month().day()))
                    .font(NumiFont.footnote).foregroundStyle(late ? NumiColor.negativeText : NumiColor.textSecondary)
            }
            if isLoan && !closed {
                Button(NumiLocalized.string(item.kind == .borrowed ? "loan.pay" : "loan.collect")) {
                    editor = LoanEditor(item: item)
                }.buttonStyle(NumiActionStyle(primary: false)).accessibilityIdentifier("loan.pay")
            }
            if !item.payments.isEmpty {
                Button {
                    withAnimation(NumiMotion.panel(reduce: reduce)) {
                        if !expanded.insert(row.id).inserted { expanded.remove(row.id) }
                    }
                } label: {
                    HStack {
                        Text(NumiLocalized.string("settle.history") + " (\(item.payments.count))")
                        Spacer()
                        NumiSymbol(systemName: "chevron.down", size: 15)
                            .rotationEffect(.degrees(expanded.contains(row.id) ? 180 : 0))
                    }.font(NumiFont.bodySmall).frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("settle.history")
                if expanded.contains(row.id) {
                    ForEach(item.payments) { payment in
                        Button { open(payment.id) } label: {
                            NumiValueRow(title: payment.occurredAt.numiFormatted(.dateTime.month().day()) + " · " +
                                         RuntimeLocalizedDisplay.accountName(for: payment.accountID, accounts: accounts)) {
                                Text(privacy.display(payment.amount))
                                NumiSymbol(systemName: "chevron.right", size: 14)
                            }
                        }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("settle.payment." + payment.id.uuidString)
                    }
                }
            }
        }.padding(14).numiCard()
    }
}

private struct LoanEditor: Identifiable {
    let id = UUID()
    let item: Settlement?
}

private struct LoanForm: View {
    let item: Settlement?
    let code: String
    let accounts: [Account]
    let submit: (LoanAction, UUID, Money) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @State private var account: UUID?
    @State private var borrowed = false
    @State private var name = ""
    @State private var amount = ""
    @State private var hasDue = false
    @State private var due = Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date()
    @State private var remind = false
    @State private var saving = false
    @State private var error: String?

    private var validAmount: Money? {
        guard let money = try? Money(decimalString: amount, currencyCode: code), money.minorUnits > 0,
              money.minorUnits <= (item?.remaining.minorUnits ?? .max) else { return nil }
        return money
    }

    var body: some View {
        let title = item.map { $0.kind == .borrowed ? "loan.pay" : "loan.collect" } ?? "loan.new"
        NavigationStack {
            NumiEditorContent {
                if item == nil {
                    NumiTabs(selection: $borrowed, values: [false, true], prefix: "loan.borrow.") {
                        NumiLocalized.string($0 ? "settle.borrowed" : "settle.lent")
                    }
                }
                NumiFormGroup {
                    if let item {
                        NumiValueRow(title: item.original.note) { Text(privacy.display(item.remaining)) }
                    } else {
                        NumiEntryRow(title: NumiLocalized.string("loan.name"), text: $name, id: "loan.name")
                    }
                    Divider()
                    NumiEntryRow(title: NumiLocalized.string("record.amount"), text: $amount, id: "loan.amount", currency: code)
                    Divider()
                    PlanAccountField(accounts: accounts, selection: $account, id: "loan.account")
                }
                if item == nil {
                    NumiFormGroup {
                        Toggle(NumiLocalized.string("loan.hasDue"), isOn: $hasDue)
                            .toggleStyle(NumiSwitchStyle()).padding(.vertical, 10).accessibilityIdentifier("loan.hasDue")
                        if hasDue {
                            Divider()
                            NumiDayRow(title: NumiLocalized.string("loan.due"), date: $due,
                                       earliest: Calendar.current.startOfDay(for: Date()))
                            Divider()
                            Toggle(NumiLocalized.string("loan.remind"), isOn: $remind)
                                .toggleStyle(NumiSwitchStyle()).padding(.vertical, 10)
                        }
                    }
                }
                Text(NumiLocalized.string("loan.help")).font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                if let error { Text(NumiLocalized.string(error)).foregroundStyle(NumiColor.negativeText) }
            }
            .navigationTitle(NumiLocalized.string(title))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NumiLocalized.string("common.cancel")) { dismiss() }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(NumiLocalized.string("common.save"), action: save)
                        .disabled(saving || account == nil || validAmount == nil ||
                                  (item == nil && name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                        .accessibilityIdentifier("loan.save")
                }
            }
        }.interactiveDismissDisabled(saving)
        .onAppear { if account == nil { account = accounts.first?.id } }
    }

    private func save() {
        guard let account, let validAmount, !saving else { return }
        let notify = item == nil && hasDue && remind
        let action = item.map { LoanAction.repay($0.id) } ??
            .start(borrowed: borrowed, name: name, due: hasDue ? due : nil, remind: notify)
        saving = true
        Task { @MainActor in
            defer { saving = false }
            do {
                if notify {
                    guard let fire = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: due),
                          fire > Date() else { error = "loan.past"; return }
                    let client = ReminderClients.shared
                    if await client.access() == .undecided { try await client.requestAccess() }
                    guard await client.access() == .allowed else { error = "credit.denied"; return }
                }
                try submit(action, account, validAmount)
            } catch { self.error = "settle.failed" }
        }
    }
}
