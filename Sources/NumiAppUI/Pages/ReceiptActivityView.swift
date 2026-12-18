import SwiftUI
import NumiCore

/// Bind actions to the live app store without importing persistence into the UI package.
public struct ReceiptActions {
    let revision: Int
    let record: (UUID) -> NumiCore.Transaction?
    let load: () throws -> [ReceiptEntry]
    let history: () async throws -> [NumiCore.Transaction]
    let accept: (ReceiptEntry, NumiCore.Transaction, Int) throws -> Void
    let edit: (NumiCore.Transaction) -> Void
    let remove: (ReceiptEntry, NumiCore.Transaction?) throws -> Void

    public init(revision: Int, record: @escaping (UUID) -> NumiCore.Transaction?, load: @escaping () throws -> [ReceiptEntry],
                history: @escaping () async throws -> [NumiCore.Transaction],
                accept: @escaping (ReceiptEntry, NumiCore.Transaction, Int) throws -> Void,
                edit: @escaping (NumiCore.Transaction) -> Void,
                remove: @escaping (ReceiptEntry, NumiCore.Transaction?) throws -> Void) {
        self.revision = revision
        self.record = record
        self.load = load
        self.history = history
        self.accept = accept
        self.edit = edit
        self.remove = remove
    }
}

struct ReceiptActivityLink: View {
    let ledger: Ledger
    let actions: ReceiptActions
    let categories: [NumiCore.Category]
    let accounts: [Account]
    let messages: Bool
    @AppStorage("app.privacy.lockEnabled") private var locked = false
    @AppStorage private var mode: String
    @State private var authorize = false
    @State private var entries: [ReceiptEntry] = []
    @State private var failed = false

    init(ledger: Ledger, actions: ReceiptActions, categories: [NumiCore.Category], accounts: [Account], messages: Bool) {
        self.messages = messages
        self.ledger = ledger
        self.actions = actions
        self.categories = categories
        self.accounts = accounts
        _mode = AppStorage(wrappedValue: ReceiptSaveMode.confirm.rawValue, ReceiptSaveMode.key(ledger.id))
    }

    private var selected: Binding<ReceiptSaveMode> {
        Binding(get: { ReceiptSaveMode(rawValue: mode) ?? .confirm }, set: {
            if $0 == .smart { authorize = true }
            else { mode = $0.rawValue }
        })
    }

    var body: some View {
        NumiFormGroup {
            if !messages {
                NumiMenuRow(title: label("preference"), icon: "slider.horizontal.3", selection: selected,
                            values: ReceiptSaveMode.allCases, id: "receipt.mode") { label($0.rawValue) }
                    .disabled(locked)
                Text(label(locked ? "locked" : selected.wrappedValue.rawValue + "Hint"))
                    .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true).padding(.bottom, 10)
                Divider()
            }
            NavigationLink {
                ReceiptActivityView(ledger: ledger, actions: actions, categories: categories, accounts: accounts,
                                    entries: $entries, failed: $failed, reload: reload)
            } label: {
                NumiValueRow(title: label("history"), icon: "clock") {
                    HStack {
                        let count = entries.filter { $0.reason != .saved }.count
                        if count > 0 { Text(NumiLocalized.string("receiptLog.count", count)) }
                        NumiSymbol(systemName: "chevron.right", size: 15)
                    }
                }
            }
            .buttonStyle(NumiPressStyle()).accessibilityIdentifier("receipt.history")
        }
        .onAppear(perform: reload)
        .onChange(of: actions.revision) { _,_ in reload() }
        .onReceive(NotificationCenter.default.publisher(for: .receiptActivityChanged)) { _ in reload() }
        .numiPrompt(label("authorize"), isPresented: $authorize,
                    message: ledger.localizedDisplayName + "\n" + label("smartHint"),
                    confirm: label("enable"), icon: "shield", action: {
            if !locked { mode = ReceiptSaveMode.smart.rawValue }
        })
    }

    private func reload() {
        do {
            entries = try actions.load().filter { $0.ledgerID == ledger.id }
            failed = false
        } catch { entries = []; failed = true }
    }
}

private func label(_ key: String) -> String { NumiLocalized.string("receiptLog." + key) }

private struct ReceiptActivityView: View {
    let ledger: Ledger
    let actions: ReceiptActions
    let categories: [NumiCore.Category]
    let accounts: [Account]
    @Binding var entries: [ReceiptEntry]
    @Binding var failed: Bool
    let reload: () -> Void
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @ObservedObject private var theme = NumiThemeController.shared
    @State private var review: ReceiptEntry?
    @State private var removal: (ReceiptEntry, NumiCore.Transaction?)?
    @State private var confirming = false
    @State private var changed = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: NumiSpacing.s3) {
                Text(ledger.localizedDisplayName + " · " + label("retention"))
                    .font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                if failed {
                    Button(label("retry"), action: reload).buttonStyle(NumiActionStyle(primary: false))
                } else if entries.isEmpty {
                    VStack(spacing: NumiSpacing.s3) {
                        NumiCompanion(.searching, size: 88)
                        Text(label("empty")).font(NumiFont.body)
                    }.frame(maxWidth: .infinity).padding(24).numiCard().accessibilityIdentifier("receipt.empty")
                } else {
                    group(saved: false)
                    group(saved: true)
                }
            }.padding(NumiSpacing.s4).padding(.bottom, 120)
        }
        .background(NumiColor.surfacePage).foregroundStyle(NumiColor.textPrimary)
        .navigationTitle(label("history")).modifier(LargeTitleNavigationChrome())
        .onAppear(perform: reload)
        .onReceive(NotificationCenter.default.publisher(for: .receiptActivityChanged)) { _ in reload() }
        .numiPrompt(label(removal?.1 == nil ? "discard" : "undo"), isPresented: $confirming,
                    message: label(removal?.1 == nil ? "discardHint" : "undoHint"),
                    confirm: label(removal?.1 == nil ? "discard" : "undo"), destructive: true, action: {
            guard let (entry, tx) = removal else { return }
            do { try actions.remove(entry, tx) } catch { changed = true }
            reload()
        })
        .numiPrompt(label("changed"), isPresented: $changed)
        #if os(iOS)
        .numiSheet(item: $review, onDismiss: reload) { entry in
            if let item = entry.capture {
                ReceiptReview(item: item, capturedAt: entry.created,
                              requiresAccountChoice: entry.source != nil && item.payment != .wechat && item.payment != .alipay,
                              ledger: ledger, categories: categories,
                              accounts: accounts.filter { $0.balance.currencyCode == ledger.currencyCode },
                              revision: actions.revision, history: actions.history, save: { amount, category, account, date, note in
                    let tx = NumiCore.Transaction(id: entry.id, type: .expense, amount: amount, occurredAt: date,
                                                  categoryID: category.id, accountID: account.id, ledgerID: ledger.id, note: note)
                    do {
                        try actions.accept(entry, tx, actions.revision)
                        reload()
                        return true
                    } catch { return false }
                }, cloud: nil)
            }
        }
        #endif
    }

    @ViewBuilder private func group(saved: Bool) -> some View {
        let items = entries.filter { ($0.reason == .saved) == saved }
        if !items.isEmpty {
            Text(label(saved ? "saved" : "waiting")).numiSectionHeading()
            // The same transaction moves from pending to saved. Give each state a separate
            // identity so LazyVStack cannot recycle the pending actions after a save.
            ForEach(items, id: \.activityIdentity) { item in
                let row = saved ? actions.record(item.id) : nil
                let money = row?.amount ?? item.capture.flatMap { try? Money(decimalString: $0.price, currencyCode: $0.currency ?? ledger.currencyCode) }
                VStack(alignment: .leading, spacing: NumiSpacing.s2) {
                    HStack {
                        PicnicIcon(name: saved ? "done" : "receipt", size: 24)
                        let name = row?.note ?? item.capture?.merchant ?? ""
                        Text(name.isEmpty || privacy.isHidden ? label(item.reason.rawValue) : name)
                            .font(NumiFont.bodyStrong).lineLimit(2)
                        Spacer()
                        if let money { Text(privacy.display(money)).font(NumiFont.bodyStrong) }
                    }
                    let channel = item.source.map { NumiLocalized.string("payments." + $0.rawValue) } ?? NumiLocalized.string("quickSetup.screen")
                    Text(channel + " · " + item.created.formatted(.dateTime.month().day().hour().minute().locale(NumiLocalized.currentLocale)))
                        .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                    if !saved { Text(label(item.reason.rawValue + "Hint")).font(NumiFont.bodySmall) }
                    Divider()
                    HStack {
                        Button(label(saved ? "undo" : "discard")) {
                            removal = (item, row)
                            confirming = true
                        }.foregroundStyle(NumiColor.negativeText)
                            .disabled(saved && row == nil).accessibilityIdentifier("receipt.remove")
                        Spacer()
                        if let row {
                            Button(label("edit")) { actions.edit(row) }.accessibilityIdentifier("receipt.edit")
                        } else if item.capture != nil {
                            Button(label("review")) { review = item }.accessibilityIdentifier("receipt.review")
                        }
                    }.buttonStyle(NumiPressStyle()).font(NumiFont.bodyStrong).frame(minHeight: 44)
                }.padding(NumiSpacing.s4).numiCard()
            }
        }
    }
}


private extension ReceiptEntry {
    var activityIdentity: String { id.uuidString + reason.rawValue }
}
