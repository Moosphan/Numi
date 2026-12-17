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
    @State private var splitting = false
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
    @FocusState private var searching: Bool
    @State private var query = ""
    @State private var editingPins = false
    @State private var showingTemplates = false
    @State private var selectedType: TransactionType
    @State private var selectedDraft: TransactionDraft?
    @State private var savedContext: SavedRecordContext?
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
        _selectedType = State(initialValue: initialDraft?.type ?? .expense)
        _selectedDraft = State(initialValue: initialDraft)
    }

    public var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                categorySelectionPage
                    .disabled(scanning)
                    .scaleEffect(selectedDraft == nil || reduceMotion ? 1 : 0.985, anchor: .top)
                    .accessibilityHidden(selectedDraft != nil)
                    .allowsHitTesting(selectedDraft == nil)
                    .overlay {
                        if selectedDraft != nil {
                            NumiColor.modalScrim
                                .ignoresSafeArea()
                                .transition(.opacity)
                        }
                    }

                if let draft = selectedDraft {
                    AddRecordEditorOverlay(
                        draft: draft,
                        categories: categories,
                        accounts: accounts,
                        currencyOptions: currencyOptions,
                        reviewMessage: savedContext == nil ? reviewMessage : nil,
                        savedContext: savedContext,
                        onBack: {
                            withAnimation(NumiMotion.feedback(reduce: reduceMotion)) {
                                selectedDraft = nil
                            }
                        },
                        onSave: { type, money, category, account, targetAccount, occurredAt, note in
                            let didSave = onSave(type, money, category, account, targetAccount, occurredAt, note)
                            if didSave {
                                savedContext = SavedRecordContext(
                                    accountID: account?.id,
                                    targetAccountID: targetAccount?.id,
                                    occurredAt: occurredAt,
                                    currencyCode: money.currencyCode
                                )
                            }
                            return didSave
                        },
                        onDone: {
                            dismiss()
                        },
                        onAddAnother: {
                            // 回到分类选择页，保留上下文
                            withAnimation(NumiMotion.feedback(reduce: reduceMotion)) {
                                selectedDraft = nil
                            }
                        }
                    )
                    .transition(reduceMotion ? .identity : .offset(y: 32).combined(with: .opacity))
                }
            }
            .background(NumiColor.surfacePage.ignoresSafeArea())
            .animation(NumiMotion.feedback(reduce: reduceMotion), value: selectedDraft != nil)
        }
        .interactiveDismissDisabled(selectedDraft != nil)
        .numiSheet(isPresented: $splitting, onDismiss: { if splitSaved { dismiss() } }) {
            if let onSplit, let ledger = receiptLedger {
                SplitExpenseView(ledger: ledger, categories: categories.filter { !$0.isHidden && $0.kind == .expense },
                                 accounts: accounts.filter { !$0.isHidden && $0.balance.currencyCode == ledger.currencyCode }) {
                    try onSplit($0)
                    splitSaved = true
                }
            }
        }
        #if os(iOS)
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
        .numiSheet(isPresented: $showingTemplates) {
            RecordTemplatesView(ledgerID: ledgerID, type: selectedType, history: history, categories: categories, accounts: accounts,
                                loading: loadedRevision != historyRevision, failed: historyFailed) { draft in
                showingTemplates = false
                selectedDraft = draft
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

    private var categorySelectionPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NumiSpacing.s3) {
                NumiTabs(selection: $selectedType, values: [.expense, .income, .transfer], prefix: "transactionType.") {
                    NumiLocalized.string("record." + $0.rawValue)
                }.accessibilityElement(children: .contain)
                .accessibilityIdentifier("picker.transactionType")

                if editingPins {
                    Text(NumiLocalized.string("record.category.pinHint"))
                        .font(NumiFont.bodySmall)
                        .foregroundStyle(NumiColor.textSecondary)
                } else {
                    shortcuts
                    #if os(iOS)
                    if selectedType == .expense && receiptLedger != nil {
                        HStack(spacing: NumiSpacing.s2) {
                            PhotosPicker(selection: $photo, matching: .images) {
                                quickAction(scanning ? "scan.working" : "split.scan", icon: "receipt",
                                            color: NumiColor.iconBackground, busy: scanning)
                            }
                            .accessibilityLabel(NumiLocalized.string("scan.photo"))
                            .accessibilityIdentifier("scan.photo")
                            if onSplit != nil {
                                Button { searching = false; splitting = true } label: {
                                    quickAction("split.open", icon: "card", color: NumiColor.iconBackground)
                                }.accessibilityIdentifier("split.open")
                            }
                        }
                        .disabled(scanning)
                        .buttonStyle(NumiPressStyle())
                    }
                    #endif
                }

                if selectedType == .transfer {
                    transferCard
                } else {
                    categorySearch
                    if categoryOrder != .standard && loadedRevision != historyRevision {
                        if historyFailed {
                            Text(NumiLocalized.string("search.load.failed")).font(NumiFont.footnote)
                        } else {
                            ProgressView().controlSize(.small)
                        }
                    }
                    let results = categoryOrder.categories(
                        categories, type: selectedType, usage: usage, pins: categoryPins, query: query
                    )
                    if results.isEmpty {
                        Text(NumiLocalized.string("record.category.noMatch"))
                            .foregroundStyle(NumiColor.textSecondary)
                            .frame(maxWidth: .infinity)
                    }
                    NumiCategoryGrid(categories: results, pinnedIDs: Set(categoryPins.ids), editingPins: editingPins) { category in
                        searching = false
                        if editingPins {
                            categoryPins.toggle(category.id)
                        } else {
                            withAnimation(NumiMotion.feedback(reduce: reduceMotion)) {
                                selectedDraft = TransactionDraft(type: selectedType, categoryID: category.id)
                            }
                        }
                    }
                }
            }
            .padding(NumiSpacing.s5)
            .padding(.bottom, 40)
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: selectedType) { _, _ in
            query = ""
            searching = false
            editingPins = false
        }
        .accessibilityIdentifier("sheet.addRecord")
        .navigationTitle(NumiLocalized.string("record.select.category"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if selectedDraft == nil {
                    if editingPins {
                        Button(NumiLocalized.string("common.done")) { editingPins = false }
                            .accessibilityIdentifier("action.finishCategoryPins")
                    } else if selectedType != .transfer || onAIQuickRecord != nil {
                        categoryOptions
                    }
                }
            }
            ToolbarItem(placement: .cancellationAction) {
                Button(NumiLocalized.string("common.cancel")) {
                    dismiss()
                }
                .tint(NumiColor.accentDeep)
                .accessibilityIdentifier("action.closeAddRecordSelection")
            }
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .tint(NumiColor.accentDeep)
    }

    private var categorySearch: some View {
        HStack(spacing: NumiSpacing.s2) {
            NumiSymbol(systemName: "magnifyingglass", size: 21)
                .foregroundStyle(NumiColor.textSecondary)
            TextField(NumiLocalized.string("record.category.search"), text: $query)
                .focused($searching)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .accessibilityIdentifier("input.categorySearch")
            if !query.isEmpty {
                NumiClearFieldButton(text: $query)
                    .accessibilityIdentifier("action.clearCategorySearch")
            }
        }
        .padding(.horizontal, NumiSpacing.s3)
        .frame(minHeight: 44)
        .numiField(active: searching)
    }

    private var categoryOptions: some View {
        Menu {
            if selectedType != .transfer {
                Picker(NumiLocalized.string("record.category.order"), selection: $categoryOrder) {
                    ForEach(RecordCategoryOrder.allCases, id: \.self) { order in
                        Text(NumiLocalized.string("record.category.order." + order.rawValue)).tag(order)
                    }
                }
                .pickerStyle(.inline)
                Button {
                    editingPins = true
                    searching = false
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

    private var transferCard: some View {
        Button {
            withAnimation(NumiMotion.feedback(reduce: reduceMotion)) {
                selectedDraft = TransactionDraft(type: .transfer, categoryID: nil)
            }
        } label: {
            VStack(alignment: .leading, spacing: NumiSpacing.s4) {
                HStack(spacing: NumiSpacing.s3) {
                    NumiSymbol(systemName: "arrow.left.arrow.right.circle.fill", size: 30)
                        .foregroundStyle(NumiColor.accentDeep)
                    Text(NumiLocalized.string("record.new.transfer"))
                        .font(NumiFont.bodyStrong)
                        .foregroundStyle(NumiColor.textPrimary)
                }
                Text(NumiLocalized.string("addRecordFlow.transfer.description"))
                    .font(NumiFont.bodySmall)
                    .foregroundStyle(NumiColor.textTertiary)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(NumiSpacing.s5)
            .numiCard()
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityIdentifier("category.transfer")
    }

    private func quickAction(_ title: String, icon: String, color: Color, busy: Bool = false) -> some View {
        HStack(spacing: 6) {
            if busy { ProgressView() } else { PicnicIcon(name: icon, size: 22) }
            Text(NumiLocalized.string(title)).font(NumiFont.bodySmall.weight(.semibold))
                .minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: 44)
        .foregroundStyle(NumiColor.textPrimary)
        .background(NumiPaper(fill: color, radius: 16))
        .contentShape(Rectangle())
    }

    private var shortcuts: some View {
        HStack(spacing: NumiSpacing.s2) {
            if onAIQuickRecord != nil && showAI {
                Button {
                    searching = false
                    isAIQuickRecordComposerPresented = true
                } label: {
                    quickAction("ai.quickRecord.title", icon: "sticker21", color: NumiColor.sky)
                }
                .accessibilityHint(NumiLocalized.string("ai.quickRecord.entry.detail"))
                .accessibilityIdentifier("action.aiQuickRecord")
            }
            Button {
                searching = false
                showingTemplates = true
            } label: {
                quickAction("record.templates.title", icon: "sticker28", color: NumiColor.controlFill)
            }
            .accessibilityIdentifier("action.recordTemplates")
        }
        .font(NumiFont.bodySmall.weight(.semibold))
        .foregroundStyle(NumiColor.textPrimary)
        .buttonStyle(NumiPressStyle())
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

/// 保存上下文，用于"再记一笔"保留日期/账户/币种
struct SavedRecordContext {
    let accountID: UUID?
    let targetAccountID: UUID?
    let occurredAt: Date
    let currencyCode: String

    /// 只保留日期部分，时间用当前时间，避免多笔记录时间戳相同导致排序问题
    func nextDate(now: Date = Date(), calendar: Calendar = .current) -> Date {
        if calendar.isDate(occurredAt, inSameDayAs: now) { return now }
        let time = calendar.dateComponents([.hour, .minute, .second], from: now)
        guard let date = calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0,
                                       second: time.second ?? 0, of: occurredAt),
              calendar.isDate(date, inSameDayAs: occurredAt) else { return occurredAt }
        return date.addingTimeInterval(now.timeIntervalSince1970.truncatingRemainder(dividingBy: 1))
    }
}

public struct TransactionDraft: Hashable, Identifiable {
    public let type: TransactionType
    public let categoryID: UUID?
    public let amount: Money?
    public let accountID: UUID?
    public let targetAccountID: UUID?
    public let occurredAt: Date?
    public let note: String?

    public var id: String {
        "\(type.rawValue)-\(categoryID?.uuidString ?? "transfer")"
    }

    public init(
        type: TransactionType,
        categoryID: UUID?,
        amount: Money? = nil,
        accountID: UUID? = nil,
        targetAccountID: UUID? = nil,
        occurredAt: Date? = nil,
        note: String? = nil
    ) {
        self.type = type
        self.categoryID = categoryID
        self.amount = amount
        self.accountID = accountID
        self.targetAccountID = targetAccountID
        self.occurredAt = occurredAt
        self.note = note
    }
}

private struct AddRecordEditorOverlay: View {
    let draft: TransactionDraft
    let categories: [NumiCore.Category]
    let accounts: [Account]
    let currencyOptions: [NumiCurrencyOption]
    let reviewMessage: String?
    let savedContext: SavedRecordContext?
    let onBack: () -> Void
    let onSave: (TransactionType, Money, NumiCore.Category?, Account?, Account?, Date, String) -> Bool
    let onDone: () -> Void
    let onAddAnother: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragOffset: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            let bottomInset = proxy.safeAreaInsets.bottom
            let panel = UnevenRoundedRectangle(topLeadingRadius: NumiRadius.sheet, topTrailingRadius: NumiRadius.sheet)

            VStack(spacing: 0) {
                Spacer(minLength: 0)

                ZStack(alignment: .bottom) {
                    Rectangle()
                        .fill(NumiColor.surfacePage)
                        .frame(height: bottomInset + 40)

                    VStack(spacing: 0) {
                        Capsule()
                            .fill(NumiColor.textTertiary.opacity(0.28))
                            .frame(width: 38, height: 5)
                            .padding(.top, 10)
                            .padding(.bottom, 8)

                        HStack(spacing: NumiSpacing.s3) {
                            Button(NumiLocalized.string("common.back"), action: onBack)
                                .font(NumiFont.body)
                                .foregroundStyle(NumiColor.textSecondary)
                                .accessibilityIdentifier("sheet.addRecordEditor.back")

                            Spacer(minLength: NumiSpacing.s2)

                            Text(title)
                                .font(NumiFont.bodyStrong)
                                .foregroundStyle(NumiColor.textPrimary)
                                .accessibilityIdentifier("sheet.addRecordEditor.title")

                            Spacer(minLength: NumiSpacing.s2)

                            Color.clear
                                .frame(width: 44, height: 28)
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, NumiSpacing.s4)
                        .padding(.bottom, NumiSpacing.s2)

                        AddRecordEntryContent(
                            draft: draft,
                            categories: categories,
                            accounts: accounts,
                            currencyOptions: currencyOptions,
                            bottomSafeAreaInset: bottomInset,
                            reviewMessage: reviewMessage,
                            savedContext: savedContext,
                            onSave: onSave,
                            onDone: onDone,
                            onAddAnother: onAddAnother
                        )
                    }
                    .background(NumiColor.surfacePage)
                    .clipShape(panel)
                    .overlay(panel.strokeBorder(NumiColor.paperStroke, lineWidth: 1).allowsHitTesting(false))
                }
                .offset(y: dragOffset)
                .contentShape(Rectangle())
                .highPriorityGesture(dismissGesture)
                .shadow(color: NumiColor.floatingShadow, radius: 18, y: -2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea(edges: .bottom)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sheet.addRecordEditor")
    }

    private var title: String {
        switch draft.type {
        case .expense:
            return NumiLocalized.string( "record.new.expense")
        case .income:
            return NumiLocalized.string( "record.new.income")
        case .transfer:
            return NumiLocalized.string( "record.new.transfer")
        }
    }

    private var dismissGesture: some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .local)
            .onChanged { value in
                dragOffset = max(0, value.translation.height)
            }
            .onEnded { value in
                let shouldDismiss = value.translation.height > 120 || value.predictedEndTranslation.height > 180
                withAnimation(NumiMotion.feedback(reduce: reduceMotion)) {
                    dragOffset = 0
                }
                if shouldDismiss {
                    onBack()
                }
            }
    }
}

private struct AddRecordEntryContent: View {
    let draft: TransactionDraft
    let categories: [NumiCore.Category]
    let accounts: [Account]
    let currencyOptions: [NumiCurrencyOption]
    let bottomSafeAreaInset: CGFloat
    let reviewMessage: String?
    private var isReview: Bool { reviewMessage != nil }
    let savedContext: SavedRecordContext?
    let onSave: (TransactionType, Money, NumiCore.Category?, Account?, Account?, Date, String) -> Bool
    let onDone: () -> Void
    let onAddAnother: () -> Void

    @State private var selectedAccountID: UUID?
    @State private var selectedTargetAccountID: UUID?
    @State private var selectedDate = Date()
    @State private var inputState: MoneyInputState
    @State private var note = ""
    @State private var selectedCurrencyCode: String
    @State private var isDatePickerPresented = false
    @State private var pendingDate = Date()
    @FocusState private var isNoteFocused: Bool

    init(
        draft: TransactionDraft,
        categories: [NumiCore.Category],
        accounts: [Account],
        currencyOptions: [NumiCurrencyOption],
        bottomSafeAreaInset: CGFloat = 0,
        reviewMessage: String? = nil,
        savedContext: SavedRecordContext? = nil,
        onSave: @escaping (TransactionType, Money, NumiCore.Category?, Account?, Account?, Date, String) -> Bool,
        onDone: @escaping () -> Void = {},
        onAddAnother: @escaping () -> Void = {}
    ) {
        self.draft = draft
        self.categories = categories
        self.accounts = accounts
        self.currencyOptions = currencyOptions
        self.bottomSafeAreaInset = bottomSafeAreaInset
        self.reviewMessage = reviewMessage
        self.savedContext = savedContext
        self.onSave = onSave
        self.onDone = onDone
        self.onAddAnother = onAddAnother
        let initialCurrency = draft.amount?.currencyCode ?? savedContext?.currencyCode ?? currencyOptions.first?.code ?? "CNY"
        _selectedCurrencyCode = State(initialValue: initialCurrency)
        _inputState = State(initialValue: draft.amount.map(MoneyInputState.init(money:)) ?? MoneyInputState(currencyCode: initialCurrency))
        _selectedDate = State(initialValue: draft.occurredAt ?? savedContext?.nextDate() ?? Date())
        _selectedAccountID = State(initialValue: draft.accountID ?? savedContext?.accountID)
        _selectedTargetAccountID = State(initialValue: draft.targetAccountID ?? savedContext?.targetAccountID)
        _note = State(initialValue: draft.note ?? "")
    }

    var body: some View {
        VStack(spacing: NumiSpacing.s2) {
            categorySummaryCard
            amountCard
        }
        .padding(.horizontal, NumiSpacing.s4)
        .padding(.bottom, max(NumiSpacing.s4, bottomSafeAreaInset + 6))
        .background(NumiColor.surfacePage)
        .onAppear(perform: ensureSelectedAccounts)
        .onChange(of: selectedCurrencyCode) { _, newValue in
            inputState.updateCurrencyCode(newValue)
            ensureSelectedAccounts()
        }
        .onChange(of: selectedAccountID) { _, _ in
            ensureSelectedAccounts()
        }
        .numiSheet(isPresented: $isDatePickerPresented) {
            datePickerSheet
                .presentationDetents([.height(490), .large])
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Button(NumiLocalized.string( "common.collapse")) {
                    isNoteFocused = false
                }
                Spacer()
                Button(NumiLocalized.string( "addRecordFlow.action.saveAndAddAnother")) {
                    if save() {
                        onAddAnother()
                    }
                }
                .disabled(!canSubmit)
                Button(draft.type == .transfer ? NumiLocalized.string( "addRecordFlow.action.saveTransfer") : NumiLocalized.string( "addRecordFlow.action.saveRecord")) {
                    if save() {
                        onDone()
                    }
                }
                .disabled(!canSubmit)
                .accessibilityIdentifier("action.keyboardSubmitRecord")
            }
        }
    }

    private var categorySummaryCard: some View {
        HStack(spacing: NumiSpacing.s3) {
            CategoryIconView(iconName: categoryIconName, size: 38)
                .foregroundStyle(NumiColor.accentDeep)
                .numiCard()

            VStack(alignment: .leading, spacing: 2) {
                Text(categoryTitle)
                    .font(NumiFont.bodyStrong)
                    .foregroundStyle(NumiColor.textPrimary)
                if let reviewMessage {
                    Label(reviewMessage, picnicSymbol: "sparkles")
                        .font(NumiFont.footnote)
                        .foregroundStyle(NumiColor.accentDeep)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("aiRecord.reviewNotice")
                } else {
                    Text(summarySubtitle)
                        .font(NumiFont.bodySmall)
                        .foregroundStyle(NumiColor.textTertiary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, NumiSpacing.s4)
        .padding(.vertical, NumiSpacing.s2)
        .numiCard()
    }

    private var amountCard: some View {
        VStack(spacing: NumiSpacing.s2) {
            amountHeader
            inlineMetaBar
            NumiAmountKeypad(
                state: $inputState,
                dateShortcutTitle: currentDateShortcutTitle,
                dateShortcutAccessibilityKey: currentDateShortcutAccessibilityKey,
                dateAccessorySystemImage: "calendar.badge.clock",
                onDateShortcut: presentDatePicker
            )
            HStack(spacing: NumiSpacing.s2) {
                Button {
                    if save() {
                        onAddAnother()
                    }
                } label: {
                    Text(NumiLocalized.string("addRecordFlow.action.saveAndAddAnother"))
                }
                .buttonStyle(NumiActionStyle(primary: false, icon: "again"))
                .disabled(!canSubmit)
                .opacity(isNoteFocused ? 0.001 : 1)
                .allowsHitTesting(!isNoteFocused)
                .accessibilityIdentifier("action.saveAndAddAnother")
                .accessibilityValue("style.dateAccent")

                Button {
                    if save() {
                        onDone()
                    }
                } label: {
                    Text(NumiLocalized.string(draft.type == .transfer ? "addRecordFlow.action.saveTransfer" : "addRecordFlow.action.saveRecord"))
                }
                .buttonStyle(NumiActionStyle(icon: "flower"))
                .disabled(!canSubmit)
                .opacity(isNoteFocused ? 0.001 : 1)
                .allowsHitTesting(!isNoteFocused)
                .accessibilityIdentifier("action.submitRecord")
                .accessibilityValue("style.accent")
            }
        }
        .padding(.horizontal, NumiSpacing.s4)
        .padding(.top, NumiSpacing.s2)
        .padding(.bottom, NumiSpacing.s3)
        .numiCard()
    }

    private var amountHeader: some View {
        HStack(alignment: .firstTextBaseline, spacing: NumiSpacing.s3) {
            Text(NumiLocalized.string("record.amount"))
                .font(NumiFont.bodySmall)
                .foregroundStyle(NumiColor.textTertiary)
            Spacer(minLength: NumiSpacing.s2)
            Menu {
                ForEach(currencyOptions) { option in
                    Button {
                        selectedCurrencyCode = option.code
                    } label: {
                        Label("\(option.symbol) \(option.code)", picnicSymbol: selectedCurrencyCode == option.code ? "checkmark.circle.fill" : "circle")
                    }
                    .accessibilityIdentifier("currency.\(option.code)")
                }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(isReview ? selectedCurrencyCode : selectedCurrencySymbol)
                        .font(NumiFont.rounded(size: 24, weight: .semibold))
                        .foregroundStyle(NumiColor.textSecondary)
                    Text(inputState.expression)
                        .font(NumiFont.amountLarge)
                        .foregroundStyle(NumiColor.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(inputState.expression.count > 10 ? 0.38 : 0.58)
                    NumiSymbol(systemName: "chevron.up.chevron.down", size: 15)
                        .foregroundStyle(NumiColor.textTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(NumiPressStyle())
            .accessibilityIdentifier("picker.inlineRecordCurrency")
        }
    }

    private var inlineMetaBar: some View {
        let layout = isReview
            ? AnyLayout(VStackLayout(spacing: NumiSpacing.s2))
            : AnyLayout(HStackLayout(spacing: NumiSpacing.s2))
        return VStack(spacing: NumiSpacing.s2) {
            if draft.type == .transfer {
                layout {
                    inlineAccountMenu(
                        title: NumiLocalized.string( "record.transfer.from"),
                        selectedName: selectedAccount?.localizedDisplayName ?? NumiLocalized.string(isReview ? "ai.review.choose" : "empty.no.selection"),
                        accessibilityIdentifier: "picker.transferSourceAccount",
                        accounts: visibleAccounts,
                        selectedID: $selectedAccountID
                    )
                    inlineAccountMenu(
                        title: NumiLocalized.string( "record.transfer.to"),
                        selectedName: selectedTargetAccount?.localizedDisplayName ?? NumiLocalized.string(isReview ? "ai.review.choose" : "empty.no.selection"),
                        accessibilityIdentifier: "picker.transferTargetAccount",
                        accounts: targetAccounts,
                        selectedID: $selectedTargetAccountID
                    )
                }
            } else {
                layout {
                    inlineAccountMenu(
                        title: NumiLocalized.string( "record.account"),
                        selectedName: selectedAccount?.localizedDisplayName ?? NumiLocalized.string(isReview ? "ai.review.choose" : "empty.no.selection"),
                        accessibilityIdentifier: "picker.inlineRecordAccount",
                        accounts: visibleAccounts,
                        selectedID: $selectedAccountID
                    )
                    inlineNoteField
                }
            }

            if visibleAccounts.isEmpty {
                Label(NumiLocalized.string("record.account.currency.unavailable"), picnicSymbol: "exclamationmark.circle.fill")
                    .font(NumiFont.footnote)
                    .foregroundStyle(NumiColor.negativeText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, NumiSpacing.s2)
                    .accessibilityIdentifier("record.accountCurrencyUnavailable")
            }
        }
    }

    private var inlineNoteField: some View {
        HStack(spacing: NumiSpacing.s2) {
            NumiSymbol(systemName: "note.text", size: 22)
                .foregroundStyle(NumiColor.textTertiary)
            TextField(NumiLocalized.string("record.note"), text: $note)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($isNoteFocused)
                .accessibilityIdentifier("input.inlineRecordNote")
            if !note.isEmpty {
                NumiClearFieldButton(text: $note)
                    .accessibilityIdentifier("action.clearInlineRecordNote")
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 44)
        .numiField(active: isNoteFocused)
    }

    private var selectedCategory: NumiCore.Category? {
        categories.first { $0.id == draft.categoryID }
    }

    private var visibleAccounts: [Account] {
        TransactionAccountCurrencyPolicy.compatibleAccounts(accounts, currencyCode: selectedCurrencyCode)
            .filter { !$0.isHidden }
    }

    private var targetAccounts: [Account] {
        visibleAccounts.filter { $0.id != selectedAccountID }
    }

    private var selectedAccount: Account? {
        visibleAccounts.first { $0.id == selectedAccountID } ?? (isReview ? nil : visibleAccounts.first)
    }

    private var selectedTargetAccount: Account? {
        targetAccounts.first { $0.id == selectedTargetAccountID } ?? (isReview ? nil : targetAccounts.first)
    }

    private var categoryTitle: String {
        draft.type == .transfer ? NumiLocalized.string( "record.transfer.title") : (selectedCategory?.localizedDisplayName ?? NumiLocalized.string( "empty.no.category"))
    }

    private var categoryIconName: String {
        draft.type == .transfer ? "arrow.left.arrow.right.circle.fill" : (selectedCategory?.icon ?? "tag.fill")
    }

    private var summarySubtitle: String {
        draft.type == .transfer ? NumiLocalized.string( "addRecordFlow.transfer.subtitle") : NumiLocalized.string( "addRecordFlow.record.subtitle")
    }

    private var selectedCurrencySymbol: String {
        currencyOptions.first { $0.code == selectedCurrencyCode }?.symbol ?? selectedCurrencyCode
    }

    private var currentDateShortcutTitle: String {
        NumiDatePickerRow.displayText(for: selectedDate, includesTime: false)
    }

    private var currentDateShortcutAccessibilityKey: String {
        if Calendar.current.isDateInToday(selectedDate) {
            return "today"
        }
        if Calendar.current.isDateInYesterday(selectedDate) {
            return "yesterday"
        }
        if let dayBeforeYesterday = Calendar.current.date(byAdding: .day, value: -2, to: Date()),
           Calendar.current.isDate(selectedDate, inSameDayAs: dayBeforeYesterday) {
            return "dayBeforeYesterday"
        }
        return "custom"
    }

    private var canSubmit: Bool {
        guard let money = try? inputState.money(), money.minorUnits > 0 else { return false }
        if draft.type == .transfer {
            return selectedAccount?.id != nil && selectedTargetAccount?.id != nil && selectedAccount?.id != selectedTargetAccount?.id
        }
        if draft.categoryID != nil {
            guard let category = selectedCategory, !category.isHidden,
                  category.kind == (draft.type == .expense ? .expense : .income) else { return false }
        }
        return selectedAccount?.id != nil
    }

    private func ensureSelectedAccounts() {
        if !visibleAccounts.contains(where: { $0.id == selectedAccountID }) {
            selectedAccountID = isReview ? nil : visibleAccounts.first?.id
        }
        guard draft.type == .transfer else {
            selectedTargetAccountID = nil
            return
        }
        if !targetAccounts.contains(where: { $0.id == selectedTargetAccountID }) {
            selectedTargetAccountID = isReview ? nil : targetAccounts.first?.id
        }
    }

    @discardableResult
    private func save() -> Bool {
        isNoteFocused = false
        guard let money = try? inputState.money(), canSubmit else { return false }
        if draft.type == .transfer, selectedAccount?.id == selectedTargetAccount?.id {
            return false
        }
        return onSave(
            draft.type,
            money,
            selectedCategory,
            selectedAccount,
            selectedTargetAccount,
            selectedDate,
            note.trimmingCharacters(in: .whitespacesAndNewlines)
        )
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
                selectedDate = pendingDate
                isDatePickerPresented = false
            }
        ) {
            NumiRecordCalendar(date: $pendingDate)
        }
    }

    private func presentDatePicker() {
        isNoteFocused = false
        pendingDate = selectedDate
        isDatePickerPresented = true
    }

    private func inlineAccountMenu(
        title: String,
        selectedName: String,
        accessibilityIdentifier: String,
        accounts: [Account],
        selectedID: Binding<UUID?>
    ) -> some View {
        Menu {
            ForEach(accounts) { account in
                Button {
                    selectedID.wrappedValue = account.id
                } label: {
                    Label(account.localizedDisplayName, picnicSymbol: account.type.picnicSymbol)
                }
                .accessibilityIdentifier("account.\(account.id.uuidString)")
            }
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .font(NumiFont.bodySmall)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(NumiColor.textSecondary)
                Spacer(minLength: 8)
                Text(selectedName)
                    .font(NumiFont.bodyStrong)
                    .foregroundStyle(NumiColor.textPrimary)
                    .lineLimit(1)
                NumiSymbol(systemName: "chevron.up.chevron.down", size: 15)
                    .foregroundStyle(NumiColor.textTertiary)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 42)
            .background(NumiPaper())
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityIdentifier(accessibilityIdentifier)
        .accessibilityValue(isReview ? selectedName : "style.neutral")
    }
}
