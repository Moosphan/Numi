import SwiftUI
import PhotosUI
import NumiCore

public struct AddRecordFlowView: View {
    @ObservedObject private var themeController = NumiThemeController.shared
    @Environment(\.dismiss) private var dismiss

    private let categories: [NumiCore.Category]
    private let accounts: [Account]
    private let currencyOptions: [NumiCurrencyOption]
    private let loadHistory: () async throws -> [NumiCore.Transaction]
    private let ledgerID: UUID?
    private let receiptLedger: Ledger?
    private let sharedReceipt: ReceiptCapture?
    private let onSplit: ((SplitExpense) throws -> Void)?
    @State private var splitDraft: TransactionDraft?
    @State private var choosingPhoto = false
    @State private var showingModes = false
    @State private var showingCategories = false
    @State private var discarding = false
    @State private var pendingMode: RecordModePicker.Mode?
    @State private var replacing = false
    @State private var replacement: TransactionDraft?
    @State private var entry: RecordEntryState
    @State private var isDatePickerPresented = false
    @State private var pendingDate = Date()
    @FocusState private var isNoteFocused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var splitSaved = false
    @State private var photo: PhotosPickerItem?
    @State private var scanning = false
    @State private var scanFailed = false
    @State private var reviewed: ReceiptCapture?
    @State private var receiptSaved = false
    @State private var cloudInput: String?
    private let historyRevision: Int
    @State private var history: [NumiCore.Transaction] = []
    @State private var usage = RecordCategoryUsage()
    @State private var loadedRevision: Int?
    @State private var historyFailed = false
    private let reviewMessage: String?
    private let onAIQuickRecord: ((String) -> Void)?
    private let initialAIQuickRecordPrompt: String?
    private let opensAIQuickRecordOnAppear: Bool
    private let onSave: (TransactionType, Money, NumiCore.Category?, Account?, Account?, Date, String) -> Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("record.showAI") private var showAI = true
    @AppStorage("record.categoryOrder") private var categoryOrder = RecordCategoryOrder.standard
    @AppStorage("record.categoryPins") private var categoryPins = RecordPins()
    @State private var editingPins = false
    @State private var showingTemplates = false
    @State private var isAIQuickRecordComposerPresented = false
    @State private var pendingQuickRecord: String?
    @State private var didPresentInitialAIQuickRecord = false

    public init(
        categories: [NumiCore.Category],
        accounts: [Account],
        currencyOptions: [NumiCurrencyOption],
        history: [NumiCore.Transaction] = [],
        ledgerID: UUID? = nil,
        receiptLedger: Ledger? = nil,
        sharedReceipt: ReceiptCapture? = nil,
        onSplit: ((SplitExpense) throws -> Void)? = nil,
        openTemplates: Bool = false,
        historyRevision: Int = 0,
        loadHistory: (() async throws -> [NumiCore.Transaction])? = nil,
        initialDraft: TransactionDraft? = nil,
        reviewMessage: String? = nil,
        onAIQuickRecord: ((String) -> Void)? = nil,
        initialAIQuickRecordPrompt: String? = nil,
        opensAIQuickRecordOnAppear: Bool = false,
        onSave: @escaping (TransactionType, Money, NumiCore.Category?, Account?, Account?, Date, String) -> Bool
    ) {
        self.categories = categories
        self.accounts = accounts
        self.currencyOptions = currencyOptions
        self.loadHistory = loadHistory ?? { history }
        _showingTemplates = State(initialValue: openTemplates)
        self.ledgerID = ledgerID
        self.receiptLedger = receiptLedger
        self.sharedReceipt = sharedReceipt
        self.onSplit = onSplit
        self.historyRevision = historyRevision
        self.reviewMessage = reviewMessage
        self.onAIQuickRecord = onAIQuickRecord
        self.initialAIQuickRecordPrompt = initialAIQuickRecordPrompt
        self.opensAIQuickRecordOnAppear = opensAIQuickRecordOnAppear
        self.onSave = onSave
        let code = receiptLedger?.currencyCode ?? currencyOptions.first?.code ?? "CNY"
        _entry = State(initialValue: RecordEntryState(initialDraft, currency: code))
    }

    private var isReview: Bool { reviewMessage != nil }

    public var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                VStack(spacing: 0) {
                    header
                    form(height: max(0, proxy.size.height - 56))
                        .accessibilityHidden(showingModes || showingCategories)
                        .overlay(alignment: .top) {
                            if showingModes { modeOverlay }
                        }
                }
                .foregroundStyle(NumiColor.textPrimary)
                .background(NumiColor.surfacePage.ignoresSafeArea())
                .disabled(scanning)
            }
            #if os(iOS)
            .toolbar(.hidden, for: .navigationBar)
            #endif
            .toolbar { noteToolbar }
        }
        .interactiveDismissDisabled(entry.hasContent || showingModes)
        .onAppear(perform: ensureAccounts)
        .onChange(of: entry.type) { _, _ in
            ensureAccounts()
            keepCurrentCategory()
        }
        .onChange(of: entry.hasContent, initial: true) { _, _ in keepCurrentCategory() }
        .onChange(of: entry.input.currencyCode) { _, _ in ensureAccounts() }
        .onChange(of: entry.accountID) { _, _ in ensureAccounts() }
        .onChange(of: accounts) { _, _ in ensureAccounts() }
        .numiSheet(isPresented: $showingCategories) {
            RecordCategoryPicker(categories: orderedCategories, selectedID: selectedCategory?.id,
                                 editingPins: editingPins, pins: $categoryPins) { id in
                entry.categoryID = id
            }
        }
        .numiSheet(isPresented: $isDatePickerPresented) {
            datePickerSheet.presentationDetents([.height(490), .large])
        }
        .numiPrompt(NumiLocalized.string("entry.discard"), isPresented: $discarding,
                    confirm: NumiLocalized.string("entry.drop"), cancelTitle: NumiLocalized.string("entry.keep"),
                    destructive: true, onCancel: { pendingMode = nil }) {
            if let pendingMode {
                self.pendingMode = nil
                openMode(pendingMode)
            } else {
                dismiss()
            }
        }
        .numiPrompt(NumiLocalized.string("entry.replace"), isPresented: $replacing,
                    confirm: NumiLocalized.string("entry.use"), onCancel: { replacement = nil }) {
            applyTemplate()
        }
        .numiSheet(item: $splitDraft, onDismiss: { if splitSaved { dismiss() } }) { draft in
            if let onSplit, let ledger = receiptLedger {
                SplitExpenseView(ledger: ledger, categories: orderedCategories,
                                 accounts: visibleAccounts, initial: draft) {
                    try onSplit($0)
                    splitSaved = true
                }
            }
        }
        #if os(iOS)
        .photosPicker(isPresented: $choosingPhoto, selection: $photo, matching: .images)
        .task(id: photo) {
            guard let photo else { return }
            scanning = true
            defer { scanning = false; self.photo = nil }
            do {
                guard let data = try await photo.loadTransferable(type: Data.self) else { throw ReceiptReader.Failure.image }
                reviewed = try await ReceiptReader.scan(data)
            } catch { if !Task.isCancelled { scanFailed = true } }
        }
        .numiPrompt(NumiLocalized.string("scan.failed"), isPresented: $scanFailed,
                    message: NumiLocalized.string("scan.retry"), confirm: NumiLocalized.string("common.done"))
        .onAppear { if let sharedReceipt { reviewed = sharedReceipt } }
        .numiSheet(item: $reviewed, onDismiss: {
            if let sharedReceipt { ReceiptInbox.remove(sharedReceipt) }
            if let cloudInput {
                self.cloudInput = nil
                onAIQuickRecord?(cloudInput)
            } else if receiptSaved || sharedReceipt != nil { dismiss() }
        }) { capture in
            if let ledger = receiptLedger {
                ReceiptReview(item: capture, ledger: ledger, categories: categories, accounts: accounts,
                              revision: historyRevision, history: loadHistory, save: { money, category, source, date, note in
                    receiptSaved = onSave(.expense, money, category, source, nil, date, note)
                    return receiptSaved
                }, cloud: onAIQuickRecord == nil ? nil : { text in
                    cloudInput = text
                    reviewed = nil
                })
            }
        }
        #endif
        .task(id: (showingTemplates || categoryOrder != .standard) ? historyRevision : nil) {
            guard showingTemplates || categoryOrder != .standard, loadedRevision != historyRevision else { return }
            historyFailed = false
            do {
                let records = try await loadHistory()
                let summary = try await RecordCategoryUsage.build(records)
                try Task.checkCancellation()
                usage = summary
                history = records
                loadedRevision = historyRevision
            } catch {
                if !Task.isCancelled { historyFailed = true }
            }
        }
        .numiSheet(isPresented: $showingTemplates, onDismiss: {
            guard replacement != nil else { return }
            if entry.hasContent { replacing = true } else { applyTemplate() }
        }) {
            RecordTemplatesView(ledgerID: ledgerID, type: entry.type, history: history, categories: categories, accounts: accounts,
                                loading: loadedRevision != historyRevision, failed: historyFailed) { draft in
                showingTemplates = false
                replacement = draft
            }
        }
        .numiSheet(isPresented: $isAIQuickRecordComposerPresented, onDismiss: {
            guard let prompt = pendingQuickRecord else { return }
            pendingQuickRecord = nil
            onAIQuickRecord?(prompt)
        }) {
            AIQuickRecordComposer(initialPrompt: initialAIQuickRecordPrompt ?? "") { prompt in
                pendingQuickRecord = prompt
                isAIQuickRecordComposerPresented = false
            } onDismiss: {
                isAIQuickRecordComposerPresented = false
            }
        }
        .onAppear {
            guard opensAIQuickRecordOnAppear, !didPresentInitialAIQuickRecord else { return }
            didPresentInitialAIQuickRecord = true
            DispatchQueue.main.async {
                isAIQuickRecordComposerPresented = true
            }
        }
    }

    private var orderedCategories: [NumiCore.Category] {
        categoryOrder.categories(categories, type: entry.type, usage: usage, pins: categoryPins, query: "")
    }

    // History may still be loading when typing begins. Keep the category the user saw.
    private func keepCurrentCategory() {
        guard !isReview, entry.hasContent, entry.type != .transfer, entry.categoryID == nil else { return }
        entry.categoryID = orderedCategories.first?.id
    }

    private var selectedCategory: NumiCore.Category? {
        guard entry.type != .transfer else { return nil }
        if let id = entry.categoryID {
            return categories.first { $0.id == id && !$0.isHidden && $0.kind == (entry.type == .income ? .income : .expense) }
        }
        return isReview ? nil : orderedCategories.first
    }

    private var header: some View {
        ZStack {
            HStack {
                Button(NumiLocalized.string("common.cancel")) {
                    isNoteFocused = false
                    showingModes = false
                    if entry.hasContent { discarding = true } else { dismiss() }
                }
                .font(NumiFont.body).frame(minHeight: 44).contentShape(Rectangle())
                .accessibilityIdentifier("action.closeAddRecordSelection")
                Spacer()
                if !isReview && (entry.type != .transfer || onAIQuickRecord != nil) {
                    categoryOptions.disabled(showingModes)
                }
            }
            if isReview {
                Text(NumiLocalized.string("record." + entry.type.rawValue)).font(NumiFont.bodyStrong)
            } else {
                Button {
                    isNoteFocused = false
                    withAnimation(NumiMotion.tab(reduce: reduceMotion)) { showingModes.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Text(NumiLocalized.string("entry.manual")).font(NumiFont.rounded(size: 19, weight: .bold))
                            .lineLimit(1).minimumScaleFactor(0.75)
                        if scanning {
                            ProgressView().controlSize(.small)
                        } else {
                            PicnicIcon(name: "next", size: 13)
                                .rotationEffect(.degrees(showingModes ? -90 : 90))
                                .frame(width: 23, height: 23)
                                .background(NumiPaper(fill: NumiColor.tabMark, radius: 8))
                        }
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.padding(.horizontal, 64).accessibilityIdentifier("entry.modes")
            }
        }
        .buttonStyle(NumiPressStyle()).padding(.leading, 18).padding(.trailing, 10)
        .padding(.top, 8).frame(height: 56)
    }

    private var modeOverlay: some View {
        ZStack(alignment: .top) {
            NumiColor.modalScrim.opacity(0.55).ignoresSafeArea(edges: .bottom)
                .onTapGesture { chooseMode(.manual) }
            RecordModePicker(receipt: entry.type == .expense && receiptLedger != nil,
                             ai: onAIQuickRecord != nil && showAI, choose: chooseMode)
                .padding(.top, 3)
                .transition(reduceMotion ? .opacity : .scale(scale: 0.93, anchor: .top).combined(with: .opacity))
        }
    }

    private func chooseMode(_ mode: RecordModePicker.Mode) {
        withAnimation(NumiMotion.tab(reduce: reduceMotion)) { showingModes = false }
        if entry.hasContent && (mode == .ai || mode == .receipt) {
            pendingMode = mode
            discarding = true
        } else {
            openMode(mode)
        }
    }

    private func openMode(_ mode: RecordModePicker.Mode) {
        switch mode {
        case .manual: break
        case .templates: showingTemplates = true
        case .receipt: choosingPhoto = true
        case .ai: isAIQuickRecordComposerPresented = true
        }
    }

    private func applyTemplate() {
        guard let replacement else { return }
        entry = RecordEntryState(replacement, currency: entry.input.currencyCode)
        self.replacement = nil
        ensureAccounts()
    }

    private func form(height: CGFloat) -> some View {
        let compact = height < 680 || isReview
        return ScrollView {
            VStack(spacing: 0) {
                if let reviewMessage {
                    Label(reviewMessage, picnicSymbol: "sparkles")
                        .font(NumiFont.bodySmall).foregroundStyle(NumiColor.accentDeep)
                        .accessibilityIdentifier("aiRecord.reviewNotice")
                } else {
                    NumiTabs(selection: $entry.type, values: [.expense, .income, .transfer], prefix: "transactionType.") {
                        NumiLocalized.string("record." + $0.rawValue)
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("picker.transactionType")
                }
                amountHeader.frame(minHeight: compact ? 54 : 74)
                if entry.type == .transfer {
                    transfers
                } else {
                    quickCategories
                }
                Spacer(minLength: compact ? 6 : 12)
                NumiInsetDivider(leadingInset: 0, trailingInset: 0)
                metaBar
                if !isNoteFocused {
                    keypad(height: compact ? 44 : 50)
                }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: height, alignment: .top)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("sheet.addRecordEditor")
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
    }

    @ViewBuilder private var quickCategories: some View {
        let ordered = orderedCategories
        let selection = entry.categoryID ?? (isReview ? nil : ordered.first?.id)
        HStack {
            Text(NumiLocalized.string("entry.common")).font(NumiFont.bodySmall.weight(.bold))
            if categoryOrder != .standard && loadedRevision != historyRevision {
                if historyFailed {
                    NumiSymbol(systemName: "exclamationmark.circle", size: 18)
                        .accessibilityLabel(NumiLocalized.string("search.load.failed"))
                } else { ProgressView().controlSize(.small) }
            }
            Spacer(minLength: 4)
            Button {
                isNoteFocused = false
                editingPins = false
                showingCategories = true
            } label: {
                HStack(spacing: 4) {
                    Text(NumiLocalized.string("entry.all"))
                    NumiSymbol(systemName: "chevron.right", size: 14)
                }
                .font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                .frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("entry.all")
        }
        if ordered.isEmpty {
            Text(NumiLocalized.string("empty.no.category")).font(NumiFont.bodySmall)
                .foregroundStyle(NumiColor.textSecondary)
        } else {
            NumiCategoryGrid(categories: RecordEntryState.visibleCategories(ordered, selected: selection),
                             selectedID: selection, compact: true) { category in
                isNoteFocused = false
                withAnimation(NumiMotion.press(reduce: reduceMotion)) { entry.categoryID = category.id }
            }
            .sensoryFeedback(.selection, trigger: selection) { _, _ in !reduceMotion }
        }
    }

    private var amountHeader: some View {
        HStack(spacing: 6) {
            Menu {
                ForEach(currencyOptions) { option in
                    Button {
                        entry.input.updateCurrencyCode(option.code)
                    } label: {
                        Label("\(option.symbol) \(option.code)", picnicSymbol: entry.input.currencyCode == option.code ? "checkmark.circle.fill" : "circle")
                    }.accessibilityIdentifier("currency.\(option.code)")
                }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(isReview ? entry.input.currencyCode : currencySymbol)
                        .font(NumiFont.rounded(size: 24, weight: .semibold))
                    Text(entry.input.expression).font(NumiFont.rounded(size: 42, weight: .bold))
                        .lineLimit(1).minimumScaleFactor(0.38)
                    NumiSymbol(systemName: "chevron.up.chevron.down", size: 14)
                        .foregroundStyle(NumiColor.textTertiary)
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("picker.inlineRecordCurrency")
            Spacer(minLength: 0)
            if canSplit {
                Button {
                    isNoteFocused = false
                    splitDraft = TransactionDraft(type: .expense, categoryID: selectedCategory?.id, amount: entry.amount,
                                                  accountID: entry.accountID, occurredAt: entry.date, note: entry.note)
                } label: {
                    HStack(spacing: 4) {
                        PicnicIcon(name: "cut", size: 21)
                        Text(NumiLocalized.string("split.open")).font(NumiFont.rounded(size: 14, weight: .bold))
                        NumiSymbol(systemName: "chevron.right", size: 13)
                    }
                    .foregroundStyle(NumiColor.accentDeep).frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(NumiPressStyle()).accessibilityIdentifier("split.open")
                .transition(reduceMotion ? .opacity : .scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .animation(NumiMotion.press(reduce: reduceMotion), value: canSplit)
    }

    private var canSplit: Bool {
        onSplit != nil && entry.canSplit(in: receiptLedger) && selectedCategory != nil && selectedAccount != nil
    }

    private var currencySymbol: String {
        currencyOptions.first { $0.code == entry.input.currencyCode }?.symbol ?? entry.input.currencyCode
    }

    private var visibleAccounts: [Account] {
        TransactionAccountCurrencyPolicy.compatibleAccounts(accounts, currencyCode: entry.input.currencyCode)
            .filter { !$0.isHidden }
    }

    private var selectedAccount: Account? { visibleAccounts.first { $0.id == entry.accountID } }
    private var targetAccounts: [Account] { visibleAccounts.filter { $0.id != entry.accountID } }
    private var selectedTarget: Account? {
        guard entry.type == .transfer else { return nil }
        return targetAccounts.first { $0.id == entry.targetID }
    }

    private func ensureAccounts() {
        if selectedAccount == nil { entry.accountID = isReview ? nil : visibleAccounts.first?.id }
        if entry.type == .transfer && selectedTarget == nil {
            entry.targetID = isReview ? nil : targetAccounts.first?.id
        }
    }

    private var transfers: some View {
        VStack(spacing: 10) {
            accountMenu(target: false)
            NumiSymbol(systemName: "arrow.left.arrow.right", size: 26)
            accountMenu(target: true)
        }
        .padding(14).numiCard()
    }

    private func accountMenu(target: Bool) -> some View {
        let transfer = entry.type == .transfer
        let account = target ? selectedTarget : selectedAccount
        let title = NumiLocalized.string(transfer ? (target ? "record.transfer.to" : "record.transfer.from") : "record.account")
        let name = account?.localizedDisplayName ?? NumiLocalized.string(isReview ? "ai.review.choose" : "empty.no.selection")
        return Menu {
            ForEach(target ? targetAccounts : visibleAccounts) { choice in
                Button {
                    if target { entry.targetID = choice.id } else { entry.accountID = choice.id }
                } label: {
                    Label(choice.localizedDisplayName, picnicSymbol: choice.type.picnicSymbol)
                }.accessibilityIdentifier("account.\(choice.id.uuidString)")
            }
        } label: {
            HStack(spacing: 5) {
                if transfer {
                    Text(title).foregroundStyle(NumiColor.textSecondary)
                    Spacer(minLength: 6)
                }
                NumiSymbol(systemName: (account?.type ?? .other).picnicSymbol, size: 21)
                Text(name).lineLimit(1).minimumScaleFactor(0.8)
                NumiSymbol(systemName: "chevron.down", size: 13)
            }.frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(NumiPressStyle()).font(NumiFont.rounded(size: 14, weight: .bold))
        .accessibilityLabel(title).accessibilityValue(name)
        .accessibilityIdentifier(transfer ? (target ? "picker.transferTargetAccount" : "picker.transferSourceAccount") : "picker.inlineRecordAccount")
    }

    @ViewBuilder private var metaBar: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    accountAndDate
                    noteField
                }
            } else if isReview {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 12) { accountAndDate }
                    noteField
                }
            } else {
                HStack(spacing: 12) {
                    accountAndDate
                    noteField
                }
            }
        }
        .padding(.vertical, 3)
        if visibleAccounts.isEmpty || (entry.type == .transfer && targetAccounts.isEmpty) {
            Label(NumiLocalized.string("record.account.currency.unavailable"), picnicSymbol: "exclamationmark.circle.fill")
                .font(NumiFont.footnote).foregroundStyle(NumiColor.negativeText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("record.accountCurrencyUnavailable")
        }
    }

    @ViewBuilder private var accountAndDate: some View {
        if entry.type != .transfer { accountMenu(target: false) }
        Button {
            isNoteFocused = false
            pendingDate = entry.date
            isDatePickerPresented = true
        } label: {
            HStack(spacing: 4) {
                PicnicIcon(name: "sticker30", size: 21)
                Text(dateTitle).lineLimit(1).minimumScaleFactor(0.75)
                NumiSymbol(systemName: "chevron.down", size: 13)
            }.font(NumiFont.rounded(size: 14, weight: .bold)).frame(minHeight: 44)
        }
        .buttonStyle(NumiPressStyle()).accessibilityLabel(dateTitle)
        .accessibilityIdentifier("keypad.openDatePicker")
    }

    private var noteField: some View {
        HStack(spacing: 2) {
            TextField(NumiLocalized.string("entry.addNote"), text: $entry.note,
                      prompt: Text(NumiLocalized.string("entry.addNote")).foregroundColor(NumiColor.textSecondary))
                .focused($isNoteFocused).autocorrectionDisabled().submitLabel(.done)
                .multilineTextAlignment(isReview ? .leading : .trailing).font(NumiFont.bodySmall)
                .frame(minWidth: 64, minHeight: 44)
                .accessibilityIdentifier("input.inlineRecordNote")
            if !entry.note.isEmpty {
                NumiClearFieldButton(text: $entry.note).accessibilityIdentifier("action.clearInlineRecordNote")
            }
        }
    }

    private var dateTitle: String { NumiDatePickerRow.displayText(for: entry.date, includesTime: false) }

    private func keypad(height: CGFloat) -> some View {
        VStack(spacing: 10) {
            NumiAmountKeypad(state: $entry.input, inlineHeight: height)
            HStack(spacing: 10) {
                if !isReview {
                    Button(NumiLocalized.string("addRecordFlow.action.saveAndAddAnother")) { save(another: true) }
                        .buttonStyle(NumiActionStyle(primary: false))
                        .disabled(!canSubmit)
                        .accessibilityIdentifier("action.saveAndAddAnother")
                }
                Button(saveTitle) { save(another: false) }
                    .buttonStyle(NumiActionStyle(icon: "flower"))
                    .disabled(!canSubmit)
                    .accessibilityIdentifier("action.submitRecord")
            }
        }
        .padding(.top, 12).padding(.bottom, 8)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 23, topTrailingRadius: 23)
                .fill(NumiColor.iconBackground)
                .padding(.horizontal, -16).ignoresSafeArea(edges: .bottom)
        }
    }

    private var noteToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .keyboard) {
            Button(NumiLocalized.string("common.collapse")) { isNoteFocused = false }
            Spacer()
            if !isReview {
                Button(NumiLocalized.string("addRecordFlow.action.saveAndAddAnother")) { save(another: true) }
                    .disabled(!canSubmit)
            }
            Button(saveTitle) { save(another: false) }
                .disabled(!canSubmit).accessibilityIdentifier("action.keyboardSubmitRecord")
        }
    }

    private var saveTitle: String {
        NumiLocalized.string(entry.type == .transfer ? "addRecordFlow.action.saveTransfer" : "common.save")
    }

    private var canSubmit: Bool {
        guard entry.amount != nil, selectedAccount != nil else { return false }
        if entry.type == .transfer { return selectedTarget != nil }
        return selectedCategory != nil || (isReview && entry.categoryID == nil)
    }

    private func save(another: Bool) {
        guard canSubmit, let amount = entry.amount else { return }
        isNoteFocused = false
        guard onSave(entry.type, amount, selectedCategory, selectedAccount, selectedTarget, entry.date,
                     entry.note.trimmingCharacters(in: .whitespacesAndNewlines)) else { return }
        if another {
            withAnimation(NumiMotion.feedback(reduce: reduceMotion)) { entry.resetAfterSave() }
        } else {
            dismiss()
        }
    }

    private var categoryOptions: some View {
        Menu {
            if entry.type != .transfer {
                Picker(NumiLocalized.string("record.category.order"), selection: $categoryOrder) {
                    ForEach(RecordCategoryOrder.allCases, id: \.self) { order in
                        Text(NumiLocalized.string("record.category.order." + order.rawValue)).tag(order)
                    }
                }
                .pickerStyle(.inline)
                Button {
                    editingPins = true
                    isNoteFocused = false
                    showingCategories = true
                } label: {
                    Label(NumiLocalized.string("record.category.pins"), picnicSymbol: "pin")
                }
                .accessibilityIdentifier("action.editCategoryPins")
            }
            if onAIQuickRecord != nil {
                Button { showAI.toggle() } label: {
                    Label(NumiLocalized.string(showAI ? "record.category.hideAI" : "record.category.showAI"),
                          picnicSymbol: showAI ? "eye.slash" : "eye")
                }
                .accessibilityIdentifier("action.toggleAIQuickRecord")
            }
        } label: {
            NumiSymbol(systemName: "ellipsis.circle", size: 23)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel(NumiLocalized.string("record.category.options"))
        .accessibilityIdentifier("menu.categoryOptions")
    }

    private var datePickerSheet: some View {
        NumiBottomSheet(
            title: NumiLocalized.string( "addRecordFlow.datePicker.title"),
            contentMode: .fit,
            accessibilityPrefix: "sheet.datePicker",
            dismissAccessibilitySuffix: "cancel",
            confirmAccessibilitySuffix: "confirm",
            dismissTitle: NumiLocalized.string( "common.cancel"),
            confirmTitle: NumiLocalized.string( "common.done"),
            onDismiss: {
                isDatePickerPresented = false
            },
            onConfirm: {
                entry.date = pendingDate
                isDatePickerPresented = false
            }
        ) {
            NumiRecordCalendar(date: $pendingDate)
        }
    }
}

private struct AIQuickRecordComposer: View {
    @FocusState private var isPromptFocused: Bool
    @State private var prompt: String

    let onSubmit: (String) -> Void
    let onDismiss: () -> Void

    init(initialPrompt: String, onSubmit: @escaping (String) -> Void, onDismiss: @escaping () -> Void) {
        _prompt = State(initialValue: initialPrompt)
        self.onSubmit = onSubmit
        self.onDismiss = onDismiss
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: NumiSpacing.s5) {
                    VStack(alignment: .leading, spacing: NumiSpacing.s2) {
                        Label(NumiLocalized.string("ai.quickRecord.prompt"), picnicSymbol: "sparkles")
                            .font(NumiFont.title)
                            .foregroundStyle(NumiColor.textPrimary)
                        Text(NumiLocalized.string("ai.quickRecord.prompt.hint"))
                            .font(NumiFont.bodySmall)
                            .foregroundStyle(NumiColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(alignment: .leading, spacing: NumiSpacing.s2) {
                        ZStack(alignment: .topLeading) {
                            if prompt.isEmpty {
                                Text(NumiLocalized.string("ai.quickRecord.placeholder"))
                                    .font(NumiFont.body)
                                    .foregroundStyle(NumiColor.textTertiary)
                                    .padding(.horizontal, NumiSpacing.s3)
                                    .padding(.vertical, NumiSpacing.s3 + 2)
                                    .allowsHitTesting(false)
                            }
                            TextEditor(text: $prompt)
                                .font(NumiFont.body)
                                .focused($isPromptFocused)
                                .frame(minHeight: 116)
                                .padding(.horizontal, NumiSpacing.s2)
                                .padding(.vertical, NumiSpacing.s1)
                                .scrollContentBackground(.hidden)
                                .accessibilityLabel(NumiLocalized.string("ai.quickRecord.prompt"))
                                .accessibilityHint(NumiLocalized.string("ai.quickRecord.prompt.hint"))
                                .accessibilityIdentifier("input.aiQuickRecordPrompt")
                        }
                        .numiField(active: isPromptFocused)
                        Label(NumiLocalized.string("ai.review.hint"), picnicSymbol: "text.bubble")
                            .font(NumiFont.footnote)
                            .foregroundStyle(NumiColor.textSecondary)
                    }

                    VStack(alignment: .leading, spacing: NumiSpacing.s2) {
                        if let service = AIRecordService() {
                            Label(NumiLocalized.string("ai.review.send", service.displayName),
                                  picnicSymbol: "lock.fill")
                        } else {
                            Label(NumiLocalized.string("ai.quickRecord.byokey"), picnicSymbol: "key.fill")
                        }
                        Label(NumiLocalized.string("ai.quickRecord.review"), picnicSymbol: "checkmark.shield")
                    }
                    .font(NumiFont.footnote)
                    .foregroundStyle(NumiColor.accentDeep)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(NumiSpacing.s3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(NumiPaper(fill: NumiColor.controlFill))
                }
                .padding(NumiSpacing.s4)
                .padding(.bottom, NumiSpacing.s6)
            }
            .background(NumiColor.surfacePage)
            .navigationTitle(NumiLocalized.string("ai.quickRecord.title"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NumiLocalized.string("common.cancel"), action: onDismiss)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    guard let normalized = AIQuickRecordPrompt.normalized(prompt) else { return }
                    onSubmit(normalized)
                } label: {
                    Text(NumiLocalized.string("ai.quickRecord.start"))
                }
                .buttonStyle(NumiActionStyle(icon: "sticker21"))
                .accessibilityHint(NumiLocalized.string("ai.quickRecord.start.hint"))
                .disabled(AIQuickRecordPrompt.normalized(prompt) == nil)
                .padding(.horizontal, NumiSpacing.s4)
                .padding(.top, NumiSpacing.s2)
                .padding(.bottom, NumiSpacing.s2)
                .background(NumiColor.surfaceFloatingSolid)
                .overlay(alignment: .top) {
                    Divider().overlay(NumiColor.separator)
                }
                .shadow(color: NumiColor.floatingShadow, radius: 8, y: -3)
                .accessibilityIdentifier("action.submitAIQuickRecord")
            }
            .onAppear { isPromptFocused = true }
        }
    }
}
