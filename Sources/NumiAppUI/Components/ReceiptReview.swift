#if os(iOS)
import SwiftUI
import PhotosUI
import NumiCore

struct ReceiptReview: View {
    let item: ReceiptCapture
    var capturedAt: Date? = nil
    var requiresAccountChoice = false
    let ledger: Ledger
    let categories: [NumiCore.Category]
    let accounts: [Account]
    let revision: Int
    let history: () async throws -> [NumiCore.Transaction]
    let save: (Money, NumiCore.Category, Account, Date, String) -> Bool
    let cloud: ((String) -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var price = ""
    @State private var note = ""
    @State private var date = Date()
    @State private var category: UUID?
    @State private var account: UUID?
    @State private var code = ""
    @State private var rows: [NumiCore.Transaction]?
    @State private var loaded: Int?
    @State private var failed = false
    @State private var saveFailed = false
    @State private var confirm = false
    @State private var consent = false
    @State private var initialized = false

    private var visible: [Account] { accounts.filter { !$0.isHidden && $0.balance.currencyCode == code } }
    private var compatible: [String] {
        Set(accounts.filter { !$0.isHidden }.map(\.balance.currencyCode) + [code]).sorted()
    }
    private var amount: Money? { PlanPaymentDraft.parse(price, currency: code) }
    private var selected: NumiCore.Category? {
        categories.first { $0.id == category && $0.kind == .expense && !$0.isHidden }
    }
    private var source: Account? { visible.first { $0.id == account } }
    private var valid: Bool {
        loaded == revision && selected != nil && source != nil && (amount?.minorUnits ?? 0) > 0
    }
    private var duplicate: Bool {
        guard let amount, let rows else { return false }
        let tx = NumiCore.Transaction(type: .expense, amount: amount, occurredAt: date,
                                      accountID: account, ledgerID: ledger.id, note: note)
        return PaymentOverlap.possible(tx, records: rows)
    }

    var body: some View {
        NavigationStack {
            NumiEditorContent {
                HStack {
                    PicnicIcon(name: "receipt", size: 42)
                    VStack(alignment: .leading) {
                        Text(ledger.localizedDisplayName).font(NumiFont.bodyStrong)
                        Text(NumiLocalized.string(item.date == nil ? "scan.noTime" : "scan.local"))
                            .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                    }
                    Spacer()
                }
                NumiFormGroup {
                    NumiEntryRow(title: NumiLocalized.string("scan.merchant"), text: $note, id: "scan.merchant")
                    Divider()
                    NumiEntryRow(title: NumiLocalized.string("record.amount"), text: $price, id: "scan.amount", currency: code)
                    Divider()
                    NumiMenuRow(title: NumiLocalized.string("scan.currency"), selection: $code, values: compatible, id: "scan.currency") { $0 }
                    Divider()
                    DatePicker(NumiLocalized.string("scan.date"), selection: $date)
                        .font(NumiFont.bodySmall).frame(minHeight: 50)
                    Divider()
                    PlanCategoryField(categories: categories, suggestion: nil, selection: $category, id: "scan.category")
                    Divider()
                    PlanAccountField(accounts: visible, selection: $account, id: "scan.account")
                }
                if failed || duplicate {
                    Text(NumiLocalized.string(failed ? "search.load.failed" : "scan.duplicate")).font(NumiFont.bodyStrong)
                        .foregroundStyle(NumiColor.negativeText).accessibilityIdentifier("scan.warning")
                }
                if cloud != nil {
                    Button(NumiLocalized.string("scan.cloud")) { consent = true }
                        .font(NumiFont.bodySmall).buttonStyle(NumiPressStyle()).frame(minHeight: 44)
                        .accessibilityIdentifier("scan.cloud")
                }
            }
            .navigationTitle(NumiLocalized.string("scan.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NumiLocalized.string("common.cancel")) { dismiss() }.accessibilityIdentifier("scan.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(NumiLocalized.string("common.save")) {
                        if duplicate { confirm = true } else { commit() }
                    }.disabled(!valid).accessibilityIdentifier("scan.save")
                }
            }
            .numiPrompt(NumiLocalized.string("scan.duplicate"), isPresented: $confirm,
                        message: NumiLocalized.string("scan.check"), confirm: NumiLocalized.string("scan.keep"), action: commit)
            .numiPrompt(NumiLocalized.string("scan.cloud"), isPresented: $consent,
                        message: NumiLocalized.string("scan.disclosure"), confirm: NumiLocalized.string("scan.allow")) {
                cloud?([note, price, code, date.ISO8601Format()].joined(separator: " "))
            }
            .numiPrompt(NumiLocalized.string("error.record.save.failed"), isPresented: $saveFailed)
            .onAppear {
                guard !initialized else { return }
                initialized = true
                price = item.price
                note = item.merchant
                date = item.date ?? capturedAt ?? Date()
                code = item.currency ?? ledger.currencyCode
                category = categories.first { !$0.isHidden && $0.kind == .expense &&
                    $0.builtInKey == "category.default.expense." + item.category }?.id
                selectAccount()
            }
            .onChange(of: code) { _,_ in selectAccount() }
            .task(id: revision) {
                failed = false
                let version = revision
                do {
                    let records = try await history()
                    try Task.checkCancellation()
                    rows = records.filter { $0.type == .expense && $0.ledgerID == ledger.id }
                    loaded = version
                } catch { if !Task.isCancelled { failed = true } }
            }
        }
    }

    private func selectAccount() {
        guard !requiresAccountChoice else { account = nil; return }
        let matches = visible.filter { $0.type == item.payment }
        account = matches.count == 1 ? matches.first?.id : item.payment == nil && visible.count == 1 ? visible.first?.id : nil
    }

    private func commit() {
        guard valid, let selected, let source, let amount else { return }
        if save(amount, selected, source, date, note) { dismiss() }
        else { saveFailed = true }
    }
}
#endif
