import SwiftUI
import NumiCore

public struct CSVImportReviewSheet: View {
    @ObservedObject private var themeController = NumiThemeController.shared
    @AppStorage(LedgerBackup.rulesKey) private var rulesData = Data()
    @AppStorage(MerchantStorage.key) private var profiles = Data()
    @State private var accounts: [String: UUID] = [:]
    private var rules: [String: UUID] {
        (try? JSONDecoder().decode([String: UUID].self, from: rulesData)) ?? [:]
    }
    @State private var selection = StatementSelection()
    @State private var prepared: StatementPreview?
    @State private var tab = StatementTab.available
    @State private var filter = StatementPreview.SkipFilter.all
    @State private var showMapping = false
    @State private var submitted = false
    private let existing: [NumiCore.Transaction]
    private let deletedIDs: Set<UUID>
    private let subscriptions: [Subscription]
    private let document: CSVImportDocument
    private let context: CSVImportContext
    private let onImport: (StatementBatch) -> Void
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
        snapshot: BookkeepingSnapshot, deletedIDs: Set<UUID> = [],
        templateStore: CSVImportMappingTemplateStore = .shared,
        onImport: @escaping (StatementBatch) -> Void
    ) {
        self.deletedIDs = deletedIDs
        self.subscriptions = snapshot.subscriptions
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
        let directory = MerchantStorage.rules(profiles, ledger: context.ledger.id)
        let input = StatementPreview.Input(mapping: mapping, accounts: accounts,
            rules: document.wallet ? rules : [:],
            directory: directory)
        let preview = prepared?.input == input ? prepared : nil
        let summary = preview.map { selection.summary(for: $0.candidates) }
        let batch = StatementBatch(transactions: summary?.transactions ?? [], resolutions: summary?.resolutions ?? [])
        let canImport = !submitted && summary?.canImport == true
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: NumiSpacing.s4) {
                    if let summary, let preview {
                        StatementTotals(ledger: context.ledger, sourceLabel: preview.sourceLabel, summary: summary)
                    }
                    if let preview = preview ?? prepared, !preview.merchants.isEmpty || !preview.accountCurrencies.isEmpty {
                        accountSettings(preview)
                    }
                    if !document.wallet {
                        DisclosureGroup(NumiLocalized.string("io.import.csv.mapping"), isExpanded: $showMapping) {
                            mappingSection
                        }
                        .font(NumiFont.bodyStrong)
                        .padding(NumiSpacing.s3)
                        .numiCard()
                    }
                    if let preview {
                        if summary?.totals.contains(where: { $0.amount.currencyCode != context.ledger.currencyCode.uppercased() }) == true {
                            currencyWarning
                        }
                        StatementRows(preview: preview, selection: $selection, tab: $tab, filter: $filter)
                    } else {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                }
                .padding(NumiSpacing.s4)
            }
            .accessibilityIdentifier("scroll.csvImportReview")
            .background(NumiColor.surfacePage)
            .navigationTitle(NumiLocalized.string("statement.title"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NumiLocalized.string("common.cancel")) { dismiss() }
                        .accessibilityIdentifier("statement.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        guard canImport, !submitted else { return }
                        submitted = true
                        onImport(batch)
                        dismiss()
                    } label: {
                        Text(NumiLocalized.string(batch.resolutions.isEmpty ? "statement.import" : "reconcile.apply", batch.count))
                            .font(NumiFont.bodyStrong)
                            .foregroundStyle(canImport ? NumiColor.accentDeep : NumiColor.textTertiary)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(NumiPressStyle())
                    .disabled(!canImport)
                    .accessibilityIdentifier("io.import.csv.confirm")
                }
            }
        }
        .tint(NumiColor.accentDeep)
        .task(id: input) {
            let worker = Task.detached(priority: .userInitiated) { [document, context, existing, subscriptions, deletedIDs] in
                StatementPreview(input: input, document: document, context: context, existing: existing, subscriptions: subscriptions, deletedIDs: deletedIDs)
            }
            let output = await withTaskCancellationHandler(operation: { await worker.value }, onCancel: { worker.cancel() })
            guard !Task.isCancelled else { return }
            if prepared == nil && !document.wallet && output.candidates.isEmpty { showMapping = true }
            if output.candidates.isEmpty { tab = .skipped }
            else if output.skipped.isEmpty || prepared?.candidates.isEmpty == true { tab = .available }
            if output.rows(for: filter).isEmpty { filter = .all }
            prepared = output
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
        .onChange(of: accounts) { _, _ in selection.clearLinks() }
        .onChange(of: mapping) { _, _ in selection.reset() }
        .task { await membership.start() }
        .membershipPaywall(context: $membershipPaywallContext)
    }

    private func accountSettings(_ preview: StatementPreview) -> some View {
        let options = context.categories.filter { !$0.isHidden && $0.kind == .expense }
        let assignments = preview.assignments
        return VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            ForEach(preview.accountCurrencies, id: \.self) { code in
                let choices = context.accounts.filter { !$0.isHidden && $0.balance.currencyCode == code }
                let chosen = choices.first { $0.id == accounts[code] }
                HStack {
                    Label(NumiLocalized.string("statement.account"), picnicSymbol: "creditcard")
                        .font(NumiFont.bodyStrong)
                    Text(code).font(NumiFont.caption).foregroundStyle(NumiColor.textSecondary)
                    Spacer(minLength: 0)
                    if !choices.isEmpty {
                        Menu {
                            ForEach(choices) { choice in
                                Button(choice.localizedDisplayName) { accounts[code] = choice.id }
                            }
                        } label: {
                            HStack(spacing: NumiSpacing.s1) {
                                Text(chosen?.localizedDisplayName ?? NumiLocalized.string("statement.choose"))
                                NumiSymbol(systemName: "chevron.down", size: 14)
                            }
                            .frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("statement.account." + code)
                    }
                }
                if choices.isEmpty {
                    Text(NumiLocalized.string("statement.missing", code)).foregroundStyle(NumiColor.negativeText)
                } else if !document.wallet {
                    Text(NumiLocalized.string("statement.unassigned")).foregroundStyle(NumiColor.textSecondary)
                }
            }
            if !preview.merchants.isEmpty {
                if !preview.accountCurrencies.isEmpty { NumiInsetDivider(leadingInset: 0) }
                DisclosureGroup(NumiLocalized.string("nm.rules")) {
                    LazyVStack(alignment: .leading) {
                        ForEach(preview.merchants, id: \.self) { merchant in
                            HStack {
                                Text(merchant).lineLimit(2)
                                Spacer()
                                Menu {
                                    Button(NumiLocalized.string("common.delete")) { setRule(merchant, nil) }
                                    ForEach(options) { category in
                                        Button(category.localizedDisplayName) { setRule(merchant, category.id) }
                                    }
                                } label: {
                                    Text(options.first { $0.id == assignments[merchant] }?.localizedDisplayName ??
                                         (assignments[merchant] == nil ? "＋" : NumiLocalized.string("nm.invalidRule")))
                                        .frame(minWidth: 44, minHeight: 44)
                                }
                            }
                        }
                    }
                }
            }
        }.font(NumiFont.bodySmall).tint(NumiColor.accentDeep).padding(NumiSpacing.s3).numiCard()
    }

    private func setRule(_ merchant: String, _ category: UUID?) {
        guard let list = try? MerchantStorage.read(profiles) else { return }
        let index = MerchantIndex(list, ledger: context.ledger.id)
        if let rule = index.rule(merchant), let position = list.firstIndex(where: { $0.id == rule.id }) {
            var updated = list
            updated[position].categoryID = category
            if let data = try? JSONEncoder().encode(updated) { profiles = data }
            return
        }
        if let category {
            let rule = MerchantRule(ledgerID: context.ledger.id, name: merchant, categoryID: category)
            if rule.valid, let data = try? JSONEncoder().encode(list + [rule]) { profiles = data }
            return
        }
        var next = rules
        next[merchant] = nil
        if let data = try? JSONEncoder().encode(next) { rulesData = data }
    }

    private var mappingSection: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            let missing = [CSVImportField.type, .amount].filter { field in
                !document.headers.contains { mapping.field(for: $0) == field }
            }
            if !missing.isEmpty {
                let names = missing.map { NumiLocalized.string("io.import.csv.field." + $0.rawValue) }
                Text(NumiLocalized.string("map.required", names.joined(separator: " / ")))
                    .font(NumiFont.bodySmall).foregroundStyle(NumiColor.negativeText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 0) {
                ForEach(document.headers, id: \.self) { header in
                    NumiMenuRow(title: header, selection: mappingBinding(for: header),
                                values: CSVImportField.allCases, id: "csv.map." + header) { field in
                        NumiLocalized.string("io.import.csv.field." + field.rawValue)
                    }
                    if header != document.headers.last {
                        NumiInsetDivider(leadingInset: 0, trailingInset: 0)
                    }
                }
            }
            mappingTemplateMenu
        }.padding(.top, 8)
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

    private var currencyWarning: some View {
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
}
