import SwiftUI
import NumiCore

public struct CSVImportReviewSheet: View {
    @ObservedObject private var themeController = NumiThemeController.shared
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @AppStorage(LedgerBackup.rulesKey) private var rulesData = Data()
    @State private var account: UUID?
    private var rules: [String: UUID] {
        (try? JSONDecoder().decode([String: UUID].self, from: rulesData)) ?? [:]
    }
    @State private var keepLines = Set<Int>()
    private let existing: [NumiCore.Transaction]
    private let document: CSVImportDocument
    private let context: CSVImportContext
    private let onImport: ([NumiCore.Transaction]) -> Void
    private let templateStore: CSVImportMappingTemplateStore

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var membership = MembershipController.shared
    @State private var mapping: CSVImportMapping
    @State private var templates: [CSVImportMappingTemplate]
    @State private var templateName = ""
    @State private var showsTemplateNameEditor = false
    @State private var membershipPaywallContext: MembershipPaywallContext?

    public init(
        document: CSVImportDocument,
        ledger: Ledger,
        snapshot: BookkeepingSnapshot,
        templateStore: CSVImportMappingTemplateStore = .shared,
        onImport: @escaping ([NumiCore.Transaction]) -> Void
    ) {
        existing = snapshot.transactions
        self.document = document
        context = CSVImportContext(
            ledger: ledger,
            categories: snapshot.categories,
            accounts: snapshot.accounts
        )
        self.onImport = onImport
        self.templateStore = templateStore
        _mapping = State(initialValue: CSVImportMapping(headers: document.headers))
        _templates = State(initialValue: templateStore.templates)
    }

    public var body: some View {
        let result = preview
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: NumiSpacing.s5) {
                    VStack(alignment: .leading, spacing: NumiSpacing.s2) {
                        Text(context.ledger.localizedDisplayName).font(NumiFont.bodyStrong)
                        Text(NumiLocalized.string("nm.import.totals", result.transactions.count, result.matches.count, result.errors.count))
                            .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    if document.wallet { walletSettings } else { mappingSection }
                    reviewMatches(result)
                    previewSection(result)
                    errorsSection(result)
                }
                .padding(NumiSpacing.s5)
                .padding(.bottom, NumiSpacing.s5)
            }
            .accessibilityIdentifier("scroll.csvImportReview")
            .background(NumiColor.surfacePage)
            .navigationTitle(NumiLocalized.string("io.import.csv"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NumiLocalized.string("common.cancel")) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(NumiLocalized.string("io.import.csv.confirm")) {
                        onImport(result.transactions)
                        dismiss()
                    }
                    .disabled(result.transactions.isEmpty)
                    .accessibilityIdentifier("io.import.csv.confirm")
                }
            }
        }
        .numiSheet(isPresented: $showsTemplateNameEditor) {
            NumiBottomSheet(
                title: NumiLocalized.string("io.import.csv.template.save.title"),
                dismissTitle: NumiLocalized.string("common.cancel"),
                onDismiss: { showsTemplateNameEditor = false }
            ) {
                VStack(spacing: NumiSpacing.s4) {
                    TextField(NumiLocalized.string("io.import.csv.template.save.placeholder"), text: $templateName)
                        .textFieldStyle(NumiTextFieldStyle())
                    Button(NumiLocalized.string("io.import.csv.template.save")) {
                        saveTemplate()
                        showsTemplateNameEditor = false
                    }
                    .buttonStyle(NumiActionStyle())
                    .disabled(templateName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(NumiSpacing.s4)
            }
            .presentationDetents([.height(240), .large])
        }
        .onChange(of: mapping) { _, _ in keepLines.removeAll() }
        .task { await membership.start() }
        .membershipPaywall(context: $membershipPaywallContext)
    }

    private var preview: CSVImportResult {
        NumiCSVImporter.preview(document: document, mapping: mapping, context: context, existing: existing, keepLines: keepLines, walletAccount: account, merchantRules: rules)
    }

    private var walletSettings: some View {
        let merchants = Set(document.rows.filter { $0.values[1] == "支出" }.map { $0.values[5] })
        let options = context.categories.filter { !$0.isHidden && $0.kind == .expense }
        return VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            Text(NumiLocalized.string("nm.wallet")).numiSectionHeading()
            Picker(NumiLocalized.string("account.title"), selection: $account) {
                Text("—").tag(UUID?.none)
                ForEach(context.accounts.filter { !$0.isHidden && $0.balance.currencyCode == "CNY" }) {
                    Text($0.localizedDisplayName).tag(Optional($0.id))
                }
            }
            DisclosureGroup(NumiLocalized.string("nm.rules")) {
                LazyVStack(alignment: .leading) {
                    ForEach(merchants.union(rules.keys).filter { !$0.isEmpty }.sorted(), id: \.self) { merchant in
                        HStack {
                            Text(merchant).lineLimit(2)
                            Spacer()
                            Menu {
                                Button(NumiLocalized.string("common.delete")) { setRule(merchant, nil) }
                                ForEach(options) { category in
                                    Button(category.localizedDisplayName) { setRule(merchant, category.id) }
                                }
                            } label: {
                                Text(options.first { $0.id == rules[merchant] }?.localizedDisplayName ??
                                     (rules[merchant] == nil ? "＋" : NumiLocalized.string("nm.invalidRule")))
                                    .frame(minWidth: 44, minHeight: 44)
                            }
                        }
                    }
                }
            }
        }.font(NumiFont.bodySmall).tint(NumiColor.accentDeep).padding(NumiSpacing.s3).numiCard()
    }

    private func setRule(_ merchant: String, _ category: UUID?) {
        var next = rules
        next[merchant] = category
        if let data = try? JSONEncoder().encode(next) { rulesData = data }
    }

    private var mappingSection: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            HStack {
                Text(NumiLocalized.string("io.import.csv.mapping"))
                    .font(NumiFont.bodySmall)
                    .foregroundStyle(NumiColor.textSecondary)
                Spacer()
                mappingTemplateMenu
            }

            VStack(spacing: 0) {
                ForEach(document.headers, id: \.self) { header in
                    Picker(header, selection: mappingBinding(for: header)) {
                        ForEach(CSVImportField.allCases) { field in
                            Text(NumiLocalized.string("io.import.csv.field.\(field.rawValue)"))
                                .tag(field)
                        }
                    }
                    .padding(.horizontal, NumiSpacing.s4)
                    .padding(.vertical, NumiSpacing.s2)

                    if header != document.headers.last {
                        NumiInsetDivider(leadingInset: NumiSpacing.s4)
                    }
                }
            }
            .numiCard()
        }
    }

    @ViewBuilder
    private var mappingTemplateMenu: some View {
        Menu {
            if !templates.isEmpty {
                Menu(NumiLocalized.string("io.import.csv.template.load")) {
                    ForEach(templates) { template in
                        Button(template.name) {
                            mapping = template.mapping.applying(to: document.headers)
                        }
                    }
                }
                Divider()
            }
            Button(NumiLocalized.string("io.import.csv.template.save")) {
                startSavingTemplate()
            }
            if !templates.isEmpty {
                Menu(NumiLocalized.string("io.import.csv.template.delete")) {
                    ForEach(templates) { template in
                        Button(template.name, role: .destructive) {
                            deleteTemplate(template)
                        }
                    }
                }
            }
        } label: {
            Label(NumiLocalized.string("io.import.csv.template.label"), picnicSymbol: "bookmark")
                .font(NumiFont.footnote)
                .foregroundStyle(NumiColor.accentDeep)
        }
        .accessibilityIdentifier("menu.csvImportMappingTemplate")
    }

    @ViewBuilder
    private func reviewMatches(_ result: CSVImportResult) -> some View {
        if !result.matches.isEmpty {
            LazyVStack(alignment: .leading, spacing: NumiSpacing.s3) {
                ForEach(result.matches, id: \.line) { match in
                    let row = match.transaction
                    let key = match.kind == .similar ? "nm.keep" : (match.kind == .duplicate ? "nm.duplicate" : "nm.conflict")
                    let title = "#\(match.line) · \(row.note) · \(privacy.display(row.amount))"
                    if match.kind == .similar {
                        Toggle(isOn: Binding(get: { keepLines.contains(match.line) }, set: {
                            if $0 { keepLines.insert(match.line) } else { keepLines.remove(match.line) }
                        })) { Text(title + "\n" + NumiLocalized.string(key)) }.toggleStyle(NumiSwitchStyle())
                    } else {
                        Text(title + "\n" + NumiLocalized.string(key))
                    }
                }
            }.font(NumiFont.bodySmall).padding(NumiSpacing.s3).numiCard()
        }
    }

    private func previewSection(_ preview: CSVImportResult) -> some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            Text(NumiLocalized.string("io.import.csv.valid.count", preview.transactions.count))
                .font(NumiFont.bodySmall)
                .foregroundStyle(NumiColor.textSecondary)

            if preview.containsForeignCurrency(comparedTo: context.ledger.currencyCode) {
                HStack(alignment: .top, spacing: NumiSpacing.s3) {
                    NumiSymbol(systemName: "arrow.left.arrow.right.circle.fill", size: 22)
                        .foregroundStyle(NumiColor.expenseText)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(NumiLocalized.string("io.import.csv.currency.warning.title"))
                            .font(NumiFont.bodyStrong)
                            .foregroundStyle(NumiColor.textPrimary)
                        Text(NumiLocalized.string("io.import.csv.currency.warning.message"))
                            .font(NumiFont.footnote)
                            .foregroundStyle(NumiColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(NumiSpacing.s3)
                .background(NumiPaper(fill: NumiColor.expenseBackground))
                .accessibilityIdentifier("io.import.csv.currency.warning")
            }

            VStack(spacing: 0) {
                ForEach(Array(preview.transactions.prefix(20).enumerated()), id: \.element.id) { index, transaction in
                    HStack(spacing: NumiSpacing.s3) {
                        Text("\(index + 1)")
                            .font(NumiFont.footnote)
                            .foregroundStyle(NumiColor.textTertiary)
                            .frame(width: 20, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(transaction.note.isEmpty ? "—" : transaction.note)
                                .font(NumiFont.body)
                                .foregroundStyle(NumiColor.textPrimary)
                                .lineLimit(1)
                            Text(transaction.occurredAt.formatted(date: .abbreviated, time: .omitted))
                                .font(NumiFont.footnote)
                                .foregroundStyle(NumiColor.textTertiary)
                        }
                        Spacer()
                        Text(privacy.display(transaction.amount))
                            .font(NumiFont.body)
                            .foregroundStyle(NumiColor.textPrimary)
                    }
                    .padding(.horizontal, NumiSpacing.s4)
                    .padding(.vertical, NumiSpacing.s3)

                    if index < min(preview.transactions.count, 20) - 1 {
                        NumiInsetDivider(leadingInset: NumiSpacing.s4)
                    }
                }
            }
            .numiCard()
        }
    }

    @ViewBuilder
    private func errorsSection(_ preview: CSVImportResult) -> some View {
        if !preview.errors.isEmpty {
            VStack(alignment: .leading, spacing: NumiSpacing.s3) {
                Text(NumiLocalized.string("io.import.csv.errors"))
                    .font(NumiFont.bodySmall)
                    .foregroundStyle(NumiColor.textSecondary)

                LazyVStack(alignment: .leading, spacing: NumiSpacing.s2) {
                    ForEach(Array(preview.errors.enumerated()), id: \.offset) { _, error in
                        Text("#\(error.lineNumber) · \(localizedMessage(for: error))")
                            .font(NumiFont.footnote)
                            .foregroundStyle(NumiColor.negativeText)
                    }
                }
                .padding(NumiSpacing.s4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .numiCard()
            }
        }
    }

    private func mappingBinding(for header: String) -> Binding<CSVImportField> {
        Binding(
            get: { mapping.field(for: header) },
            set: { mapping.assign($0, to: header) }
        )
    }

    private func startSavingTemplate() {
        switch membership.decision(for: .openAdvancedImportExport) {
        case .granted:
            templateName = ""
            showsTemplateNameEditor = true
        case .blocked(let context):
            membershipPaywallContext = context
        }
    }

    private func saveTemplate() {
        let name = templateName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        templateStore.save(CSVImportMappingTemplate(name: name, mapping: mapping))
        templates = templateStore.templates
    }

    private func deleteTemplate(_ template: CSVImportMappingTemplate) {
        templateStore.delete(id: template.id)
        templates = templateStore.templates
    }

    private func localizedMessage(for error: CSVImportError) -> String {
        switch error.code {
        case .walletReview(let reason):
            NumiLocalized.string("statement.skip." + reason.rawValue) + (error.message.isEmpty ? "" : " · " + error.message)
        case .accountCurrencyMismatch:
            NumiLocalized.string("io.import.csv.error.account.currency.mismatch")
        case .convertedAmountCurrencyMismatch:
            NumiLocalized.string("io.import.csv.error.converted.amount.currency.mismatch")
        case nil:
            error.message
        }
    }
}
