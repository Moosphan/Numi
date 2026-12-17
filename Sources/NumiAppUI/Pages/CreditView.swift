import SwiftUI
import NumiCore

struct CreditAccess {
    let revision: Int
    let load: (UUID) throws -> BookkeepingSnapshot
    let configure: (UUID, CreditTerms) throws -> Void
    let pay: (UUID, UUID, Money) throws -> Void
}

private enum CreditKey: EnvironmentKey {
    static let defaultValue: CreditAccess? = nil
}
private extension EnvironmentValues {
    var credit: CreditAccess? {
        get { self[CreditKey.self] }
        set { self[CreditKey.self] = newValue }
    }
}
public extension View {
    func numiCredit(revision: Int, load: @escaping (UUID) throws -> BookkeepingSnapshot,
                    configure: @escaping (UUID, CreditTerms) throws -> Void,
                    pay: @escaping (UUID, UUID, Money) throws -> Void) -> some View {
        environment(\.credit, CreditAccess(revision: revision, load: load, configure: configure, pay: pay))
    }
}

struct CreditEntry: View {
    let account: Account
    @Environment(\.credit) private var access
    var body: some View {
        if account.type.supportsCredit, !account.isHidden, let access {
            NavigationLink {
                CreditView(id: account.id, access: access)
            } label: {
                NumiValueRow(title: NumiLocalized.string("credit.title"), icon: "creditcard") {
                    Text(NumiLocalized.string(account.creditTerms == nil ? "credit.setup" : "credit.view"))
                    NumiSymbol(systemName: "chevron.right", size: 16)
                }.padding(.horizontal, 16).padding(.vertical, 4).numiCard()
            }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("credit.open")
        }
    }
}

private struct CreditView: View {
    let id: UUID
    let access: CreditAccess
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.scenePhase) private var phase
    @State private var source: BookkeepingSnapshot?
    @State private var bill: CreditStatement?
    @State private var plans = [UUID: InstallmentPlan]()
    @State private var pending = false
    @State private var editing = false
    @State private var paying = false
    @ObservedObject private var theme = NumiThemeController.shared

    private func reload() {
        guard let snapshot = try? access.load(id) else { source = nil; return }
        source = snapshot
        if let account = snapshot.accounts.first(where: { $0.id == id }) {
            bill = CreditStatement(account: account, records: snapshot.transactions)
        }
        let directory = Dictionary(snapshot.installmentPlans.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        plans = snapshot.installmentPeriods.reduce(into: [:]) { map, period in
            if let record = period.transactionID { map[record] = directory[period.planID] }
        }
    }

    var body: some View {
        Group {
            if let source, let card = source.accounts.first(where: { $0.id == id }) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        if let bill, let terms = card.creditTerms {
                            summary(card, terms, bill)
                            if bill.used.minorUnits > 0 {
                                Button(NumiLocalized.string("credit.pay")) { paying = true }
                                    .buttonStyle(NumiActionStyle(icon: "card")).accessibilityIdentifier("credit.pay")
                            }
                            statementRows(bill)
                        } else {
                            CreditSetup(card: card, access: access, saved: reload)
                        }
                    }.padding(16).padding(.bottom, 95)
                }
                .scrollDismissesKeyboard(.interactively)
                .numiSheet(isPresented: $editing) {
                    NavigationStack {
                        NumiEditorContent {
                            CreditSetup(card: card, access: access) { editing = false; reload() }
                        }.navigationTitle(NumiLocalized.string("credit.setup"))
                        .toolbar { ToolbarItem(placement: .cancellationAction) {
                            Button(NumiLocalized.string("common.cancel")) { editing = false }
                        } }
                    }
                }
                .numiSheet(isPresented: $paying) {
                    if let bill {
                        Repayment(card: card, bill: bill, accounts: source.accounts.filter {
                            !$0.isHidden && !$0.type.supportsCredit && $0.balance.currencyCode == card.balance.currencyCode
                        }) { from, amount in
                            try access.pay(card.id, from, amount)
                            paying = false
                            reload()
                        }
                    }
                }
            } else { Text(NumiLocalized.string("credit.failed")) }
        }
        .foregroundStyle(NumiColor.textPrimary).background(NumiColor.surfacePage)
        .navigationTitle(NumiLocalized.string("credit.title")).modifier(LargeTitleNavigationChrome())
        .onChange(of: access.revision, initial: true) { _, _ in reload() }
        .onChange(of: phase) { _, value in if value == .active { reload() } }
    }

    private func summary(_ card: Account, _ terms: CreditTerms, _ bill: CreditStatement) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                NumiSymbol(systemName: "creditcard", size: 26).numiIconTile(size: 40)
                Text(card.localizedDisplayName).font(NumiFont.title)
                Spacer()
                Button(NumiLocalized.string("common.edit")) { editing = true }
                    .font(NumiFont.bodySmall).frame(minHeight: 44).buttonStyle(NumiPressStyle())
            }
            Text(NumiLocalized.string("credit.outstanding")).font(NumiFont.footnote)
            Text(privacy.display(bill.billed)).font(NumiFont.amountLarge).minimumScaleFactor(0.55).lineLimit(1)
                .accessibilityIdentifier("credit.outstanding")
            let late = bill.billed.minorUnits > 0 && bill.due < Calendar.current.startOfDay(for: Date())
            Text(NumiLocalized.string(late ? "credit.late" : "credit.due") + " · " + date(bill.due))
                .foregroundStyle(late ? NumiColor.negativeText : NumiColor.textSecondary).font(NumiFont.bodySmall)
            Divider()
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 126), alignment: .leading)], alignment: .leading, spacing: 12) {
                metric("credit.pending", bill.unbilled)
                metric("credit.remaining", bill.minimum)
                metric("credit.used", bill.used)
                metric("credit.available", bill.available)
            }
            NumiValueRow(title: NumiLocalized.string("credit.limit")) { Text(privacy.display(terms.limit)) }
        }.padding(16).numiCard()
    }

    private func metric(_ key: String, _ amount: Money) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(NumiLocalized.string(key)).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
            Text(privacy.display(amount)).font(NumiFont.bodyStrong).lineLimit(1).minimumScaleFactor(0.55)
        }.accessibilityElement(children: .combine)
    }

    private func date(_ value: Date) -> String {
        value.formatted(.dateTime.year().month().day().locale(NumiLocalized.currentLocale))
    }

    @ViewBuilder private func statementRows(_ bill: CreditStatement) -> some View {
        NumiTabs(selection: $pending, values: [false, true], prefix: "credit.tab.") {
            NumiLocalized.string($0 ? "credit.pending" : "credit.issued")
        }
        Text(pending ? NumiLocalized.string("credit.due") + " · " + date(bill.nextDue) :
             date(bill.start) + " – " + date(bill.close)).font(NumiFont.bodyStrong)
        let rows = pending ? bill.pendingRows : bill.issuedRows
        if rows.isEmpty { Text(NumiLocalized.string("credit.empty")).font(NumiFont.bodySmall) }
        ForEach(rows) { row in
            let plan = plans[row.id]
            let incoming = row.type == .income || row.targetAccountID == id
            let kind = NumiLocalized.string("record." + row.type.rawValue)
            HStack {
                PlanSymbolBadge(iconName: plan == nil ? "creditcard" : "calendar", logo: plan?.logo)
                VStack(alignment: .leading, spacing: 4) {
                    Text(plan?.name ?? (row.note.isEmpty ? kind : row.note)).font(NumiFont.bodyStrong)
                    Text(date(row.occurredAt) + " · " + (plan == nil ? kind : NumiLocalized.string("credit.installment")))
                        .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                }
                Spacer()
                Text((privacy.isHidden ? "" : incoming ? "+" : "−") + privacy.display(row.amount))
                    .font(NumiFont.bodyStrong).lineLimit(1).minimumScaleFactor(0.55)
            }.padding(14).numiCard()
        }
        Text(NumiLocalized.string("credit.help")).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
    }
}

private struct CreditSetup: View {
    let card: Account
    let access: CreditAccess
    let saved: () -> Void
    @State private var limit = ""
    @State private var minimum = ""
    @State private var close = 1
    @State private var due = 20
    @State private var remind = false
    @State private var saving = false
    @State private var error = ""
    @Environment(\.privacyAmountDisplayPolicy) private var privacy

    private var masked: String { privacy.isHidden && card.creditTerms != nil ? "••••" : "" }
    private var terms: CreditTerms? {
        let code = card.balance.currencyCode
        let hidden = privacy.isHidden ? card.creditTerms : nil
        let cap = limit.isEmpty ? hidden?.limit : try? Money(decimalString: limit, currencyCode: code)
        let floor = minimum.isEmpty ? (hidden?.minimum ?? .zero(currencyCode: code)) : try? Money(decimalString: minimum, currencyCode: code)
        guard let cap, let floor else { return nil }
        let value = CreditTerms(limit: cap, minimum: floor, closingDay: close, paymentDay: due, remind: remind)
        return value.valid(for: card) ? value : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(card.localizedDisplayName).numiSectionHeading()
            NumiFormGroup {
                NumiEntryRow(title: NumiLocalized.string("credit.limit"), text: $limit, id: "credit.limit", currency: card.balance.currencyCode, hint: masked)
                Divider()
                NumiEntryRow(title: NumiLocalized.string("credit.minimum"), text: $minimum, id: "credit.minimum", currency: card.balance.currencyCode, hint: masked)
                Divider()
                NumiMenuRow(title: NumiLocalized.string("credit.close"), selection: $close, values: Array(1...31), id: "credit.close") { String($0) }
                Divider()
                NumiMenuRow(title: NumiLocalized.string("credit.due"), selection: $due, values: Array(1...31), id: "credit.due") { String($0) }
                Divider()
                Toggle(NumiLocalized.string("credit.remind"), isOn: $remind).toggleStyle(NumiSwitchStyle()).padding(.vertical, 10)
            }
            Text(NumiLocalized.string("credit.help")).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
            if !error.isEmpty { Text(NumiLocalized.string(error)).foregroundStyle(NumiColor.negativeText) }
            Button(NumiLocalized.string("common.save")) {
                guard let terms else { return }
                saving = true
                Task { @MainActor in
                    defer { saving = false }
                    do {
                        if terms.remind {
                            let client = ReminderClients.shared
                            if await client.access() == .undecided { try await client.requestAccess() }
                            guard await client.access() == .allowed else { error = "credit.denied"; return }
                        }
                        try access.configure(card.id, terms)
                        saved()
                    } catch { self.error = "credit.failed" }
                }
            }.buttonStyle(NumiActionStyle()).disabled(terms == nil || saving).accessibilityIdentifier("credit.save")
        }.onAppear {
            guard let terms = card.creditTerms else { return }
            close = terms.closingDay
            due = terms.paymentDay
            remind = terms.remind
            if !privacy.isHidden {
                limit = AccountDraft.decimalText(for: terms.limit)
                minimum = AccountDraft.decimalText(for: terms.minimum)
            }
        }
    }
}

private struct Repayment: View {
    let card: Account
    let bill: CreditStatement
    let accounts: [Account]
    let save: (UUID, Money) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @State private var source: UUID?
    @State private var text = ""
    @State private var failed = false

    var body: some View {
        let amount = try? Money(decimalString: text, currencyCode: bill.used.currencyCode)
        NavigationStack {
            NumiEditorContent {
                NumiFormGroup {
                    PlanAccountField(accounts: accounts, selection: $source, id: "credit.source")
                    Divider()
                    NumiValueRow(title: NumiLocalized.string("record.transfer.to"), icon: "creditcard") { Text(card.localizedDisplayName) }
                    Divider()
                    NumiEntryRow(title: NumiLocalized.string("record.amount"), text: $text, id: "credit.amount", currency: bill.used.currencyCode)
                    NumiValueRow(title: NumiLocalized.string("credit.used")) { Text(privacy.display(bill.used)) }
                }
                Text(NumiLocalized.string("credit.transfer")).font(NumiFont.footnote)
                if failed { Text(NumiLocalized.string("credit.failed")).foregroundStyle(NumiColor.negativeText) }
                Button(NumiLocalized.string("credit.pay")) {
                    guard let source, let amount else { return }
                    do { try save(source, amount) } catch { failed = true }
                }.buttonStyle(NumiActionStyle()).accessibilityIdentifier("credit.confirm")
                    .disabled(source == nil || (amount?.minorUnits ?? 0) <= 0 || (amount?.minorUnits ?? 0) > bill.used.minorUnits)
            }
            .navigationTitle(NumiLocalized.string("credit.pay"))
            .toolbar { ToolbarItem(placement: .cancellationAction) {
                Button(NumiLocalized.string("common.cancel")) { dismiss() }
            } }
            .onAppear { source = accounts.first?.id }
        }
    }
}
