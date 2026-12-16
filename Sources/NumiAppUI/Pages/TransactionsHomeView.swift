import SwiftUI
import NumiCore

public enum HomePeriod: String, CaseIterable, Identifiable {
    case week
    case month
    case quarter
    case year

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .week: NumiLocalized.string("insight.dim.week")
        case .month: NumiLocalized.string("insight.dim.month")
        case .quarter: NumiLocalized.string("insight.dim.quarter")
        case .year: NumiLocalized.string("insight.dim.year")
        }
    }
}

public struct TransactionHomeRow: Identifiable {
    public let transaction: NumiCore.Transaction
    public let fallbackCategoryName: String
    public let fallbackIconName: String
    public let fallbackSubtitle: String?

    public var id: UUID { transaction.id }

    public init(
        transaction: NumiCore.Transaction,
        fallbackCategoryName: String,
        fallbackIconName: String,
        fallbackSubtitle: String?
    ) {
        self.transaction = transaction
        self.fallbackCategoryName = fallbackCategoryName
        self.fallbackIconName = fallbackIconName
        self.fallbackSubtitle = fallbackSubtitle
    }
}

public struct TransactionHomeSection: Identifiable {
    public let id: String
    public let title: String
    public let rows: [TransactionHomeRow]
    public let dailyExpense: Money?
    public let dailyIncome: Money?
    public let hasUnavailableHistoricalRate: Bool

    public init(
        id: String,
        title: String,
        rows: [TransactionHomeRow],
        dailyExpense: Money? = nil,
        dailyIncome: Money? = nil,
        hasUnavailableHistoricalRate: Bool = false
    ) {
        self.id = id
        self.title = title
        self.rows = rows
        self.dailyExpense = dailyExpense
        self.dailyIncome = dailyIncome
        self.hasUnavailableHistoricalRate = hasUnavailableHistoricalRate
    }
}

public struct TransactionsHomeView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.privacyAmountDisplayPolicy) private var privacyAmountDisplayPolicy
    @AppStorage(LedgerBackup.templatesKey) private var templates = QuickTemplates()
    @AppStorage("allowance.home") private var showAllowance = true
    private let allowance: MonthlyAllowance?
    private let summary: TransactionSummary
    private let hasUnavailableHistoricalRate: Bool
    private let periodTitle: String
    private let selectedPeriod: HomePeriod
    private let isNextPeriodEnabled: Bool
    private let sections: [TransactionHomeSection]
    private let categories: [NumiCore.Category]
    private let accounts: [Account]
    private let currentLedger: Ledger?
    private let ledgers: [Ledger]
    private let scrollRequest: Int
    private let onReuse: (NumiCore.Transaction, Bool) -> Void
    @Environment(\.growth) private var growth
    @AppStorage(NumiCompanion.enabledKey) private var companionEnabled = true
    @State private var collapsed = false
    @State private var direction: Edge = .trailing
    private let onPreviousPeriod: () -> Void
    private let onNextPeriod: () -> Void
    private let onCurrentPeriod: () -> Void
    private let onSelectPeriod: (HomePeriod) -> Void
    private let onSelect: (NumiCore.Transaction) -> Void
    private let onPrimaryAction: () -> Void
    private let onDelete: (NumiCore.Transaction) -> Void
    private let onUndoDelete: () -> Void
    private let onSearch: () -> Void
    private let onEdit: (NumiCore.Transaction) -> Void
    private let onShare: (NumiCore.Transaction) -> Void
    private let onSelectLedger: (Ledger) -> Void
    private let onBatchCategory: (Set<UUID>, UUID) -> Bool
    private let onUndoBatchCategory: () -> Bool
    @ObservedObject private var membership = MembershipController.shared
    @ObservedObject private var themeController = NumiThemeController.shared
    @State private var pendingDelete: NumiCore.Transaction?
    @State private var undoID: UUID?
    @State private var showsUndo = false
    @State private var showsPeriodPicker = false
    @State private var showsLedgerPicker = false
    @State private var isBatchEditing = false
    @State private var selectedBatchTransactionIDs = Set<UUID>()
    @State private var showsBatchCategoryPicker = false
    @State private var pendingBatchCategory: NumiCore.Category?
    @State private var showsBatchUndo = false
    @State private var batchUndoGeneration = 0
    @State private var membershipPaywallContext: MembershipPaywallContext?

    public init(
        summary: TransactionSummary,
        allowance: MonthlyAllowance? = nil,
        hasUnavailableHistoricalRate: Bool = false,
        periodTitle: String,
        selectedPeriod: HomePeriod,
        isNextPeriodEnabled: Bool,
        sections: [TransactionHomeSection],
        categories: [NumiCore.Category] = [],
        accounts: [Account] = [],
        currentLedger: Ledger? = nil,
        ledgers: [Ledger] = [],
        scrollRequest: Int = 0,
        onReuse: @escaping (NumiCore.Transaction, Bool) -> Void = { _, _ in },
        onPreviousPeriod: @escaping () -> Void = {},
        onNextPeriod: @escaping () -> Void = {},
        onCurrentPeriod: @escaping () -> Void,
        onSelectPeriod: @escaping (HomePeriod) -> Void = { _ in },
        onSearch: @escaping () -> Void = {},
        onSelect: @escaping (NumiCore.Transaction) -> Void = { _ in },
        onPrimaryAction: @escaping () -> Void = {},
        onEdit: @escaping (NumiCore.Transaction) -> Void = { _ in },
        onShare: @escaping (NumiCore.Transaction) -> Void = { _ in },
        onDelete: @escaping (NumiCore.Transaction) -> Void = { _ in },
        onUndoDelete: @escaping () -> Void = {},
        onSelectLedger: @escaping (Ledger) -> Void = { _ in },
        onBatchCategory: @escaping (Set<UUID>, UUID) -> Bool = { _, _ in false },
        onUndoBatchCategory: @escaping () -> Bool = { false }
    ) {
        self.allowance = allowance
        self.summary = summary
        self.hasUnavailableHistoricalRate = hasUnavailableHistoricalRate
        self.periodTitle = periodTitle
        self.selectedPeriod = selectedPeriod
        self.isNextPeriodEnabled = isNextPeriodEnabled
        self.sections = sections
        self.categories = categories
        self.accounts = accounts
        self.currentLedger = currentLedger
        self.ledgers = ledgers
        self.scrollRequest = scrollRequest
        self.onReuse = onReuse
        self.onPreviousPeriod = onPreviousPeriod
        self.onNextPeriod = onNextPeriod
        self.onCurrentPeriod = onCurrentPeriod
        self.onSelectPeriod = onSelectPeriod
        self.onSearch = onSearch
        self.onSelect = onSelect
        self.onPrimaryAction = onPrimaryAction
        self.onEdit = onEdit
        self.onShare = onShare
        self.onDelete = onDelete
        self.onUndoDelete = onUndoDelete
        self.onSelectLedger = onSelectLedger
        self.onBatchCategory = onBatchCategory
        self.onUndoBatchCategory = onUndoBatchCategory
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                homeHeader
                ScrollViewReader { reader in
                    contentView
                        .onChange(of: scrollRequest) { _, _ in
                            withAnimation(NumiMotion.feedback(reduce: reduceMotion)) {
                                reader.scrollTo("home.top", anchor: .top)
                            }
                        }
                        .onChange(of: periodTitle) { _, _ in
                            collapsed = false
                            reader.scrollTo("home.top", anchor: .top)
                        }
                }
            }
                .background(NumiColor.surfacePage)
                #if os(iOS)
                .toolbar(.hidden, for: .navigationBar)
                #endif
                .numiPrompt(
                    NumiLocalized.string("record.delete.confirm"),
                    isPresented: deleteConfirmationBinding,
                    message: NumiLocalized.string("record.deleted.msg"),
                    confirm: NumiLocalized.string("common.delete"),
                    destructive: true, identifier: "action.confirmDeleteRecord",
                    action: { [pendingDelete] in
                        guard let transaction = pendingDelete else { return }
                        withAnimation(NumiMotion.feedback(reduce: reduceMotion)) {
                            onDelete(transaction)
                            undoID = transaction.id
                            showsUndo = true
                        }
                    }
                )

            if showsUndo {
                undoBar
                    .task(id: undoID) {
                        do { try await Task.sleep(for: .seconds(5)) } catch { return }
                        withAnimation(NumiMotion.feedback(reduce: reduceMotion)) { showsUndo = false }
                    }
                    .padding(.horizontal, NumiSpacing.s5)
                    .padding(.bottom, 152)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if showsBatchUndo {
                batchUndoBar
                    .padding(.horizontal, NumiSpacing.s5)
                    .padding(.bottom, showsUndo ? 216 : 112)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if isBatchEditing {
                batchSelectionBar
                    .padding(.horizontal, NumiSpacing.s5)
                    .padding(.bottom, 112)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .numiSheet(isPresented: $showsPeriodPicker) {
            homePeriodPickerSheet
                .presentationDetents([.height(450), .large])
        }
        .numiSheet(isPresented: $showsLedgerPicker) {
            ledgerPickerSheet
                .presentationDetents([.medium])
        }
        .numiSheet(isPresented: $showsBatchCategoryPicker, onDismiss: { pendingBatchCategory = nil }) {
            batchCategorySheet
                .presentationDetents([.large])
        }
        .onChange(of: currentLedger?.id) { _, _ in resetBatchContext() }
        .onChange(of: periodTitle) { _, _ in resetBatchContext() }
        .onChange(of: selectedPeriod) { _, _ in resetBatchContext() }
        .task { await membership.start() }
        .membershipPaywall(context: $membershipPaywallContext)
    }

    private var deleteConfirmationBinding: Binding<Bool> {
        Binding(
            get: { pendingDelete != nil },
            set: { isPresented in
                if !isPresented {
                    pendingDelete = nil
                }
            }
        )
    }

    private func changePeriod(_ edge: Edge, _ action: () -> Void) {
        direction = edge
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { action() }
    }

    @MainActor private var homeHeader: some View {
        HStack(spacing: 6) {
            if collapsed {
                periodControl(compact: true).highPriorityGesture(periodSwipe)
            } else if companionEnabled, let growth, growth.failed {
                Button(NumiLocalized.string("grow.retry")) { growth.retry += 1 }
                    .buttonStyle(NumiPressStyle()).frame(minHeight: 44)
                Spacer()
            } else if companionEnabled, let growth, let diary = growth.diary {
                GrowthHomeHeader(model: growth, diary: diary)
            } else {
                ledgerSwitcherChip
                Spacer(minLength: 0)
            }
            searchToolbarButton
        }
        .foregroundStyle(NumiColor.textPrimary)
        .padding(.horizontal, NumiSpacing.s5)
        .padding(.vertical, collapsed ? 0 : 4)
    }

    private func periodControl(compact: Bool) -> some View {
        Button { showsPeriodPicker = true } label: {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(periodTitle)
                        .font(NumiFont.rounded(size: compact ? 14 : 18, weight: .bold))
                        .id(periodTitle)
                        .transition(reduceMotion ? .identity : .asymmetric(
                            insertion: .move(edge: direction).combined(with: .opacity), removal: .opacity))
                    if compact && !hasUnavailableHistoricalRate {
                        Text(NumiLocalized.string("record.expense") + " " + privacyAmountDisplayPolicy.display(summary.expense))
                            .font(NumiFont.caption).foregroundStyle(NumiColor.textSecondary)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.7).clipped()
                PicnicIcon(name: "next", size: 15).rotationEffect(.degrees(90))
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityIdentifier("home.period.title")
        .accessibilityLabel(periodTitle)
        .accessibilityAdjustableAction { adjustment in
            switch adjustment {
            case .decrement: changePeriod(.leading, onPreviousPeriod)
            case .increment where isNextPeriodEnabled: changePeriod(.trailing, onNextPeriod)
            default: break
            }
        }
    }

    private var periodSwipe: some Gesture {
        DragGesture(minimumDistance: 24).onEnded { value in
            let dx = value.translation.width
            guard abs(dx) >= 30, abs(dx) > 1.5 * abs(value.translation.height) else { return }
            if dx > 0 {
                changePeriod(.leading, onPreviousPeriod)
            } else if isNextPeriodEnabled {
                changePeriod(.trailing, onNextPeriod)
            }
        }
    }

    private func returnToCurrentPeriod(inPicker: Bool) -> some View {
        Button {
            showsPeriodPicker = false
            changePeriod(.trailing, onCurrentPeriod)
        } label: {
            HStack(spacing: 6) {
                PicnicIcon(name: "sticker30", size: 21)
                Text(NumiLocalized.string("home.return." + selectedPeriod.rawValue))
                    .font(NumiFont.bodySmall.weight(.semibold))
            }.foregroundStyle(NumiColor.accentDeep).frame(minHeight: 44)
                .padding(.horizontal, 12).contentShape(Rectangle())
        }.buttonStyle(NumiPressStyle()).accessibilityIdentifier(inPicker ? "sheet.homePeriodPicker.current" : "home.period.current")
    }

    @MainActor private var summaryGrid: some View {
        VStack(spacing: NumiSpacing.s2) {
            if companionEnabled, growth?.diary != nil || growth?.failed == true { ledgerSwitcherChip }
            NumiCashflowHeader(summary: summary, analysis: false, amountsUnavailable: hasUnavailableHistoricalRate) {
                periodControl(compact: false).accessibilityHidden(collapsed)
            }
            .contentShape(Rectangle())
            .highPriorityGesture(periodSwipe)
            if isNextPeriodEnabled {
                returnToCurrentPeriod(inPicker: false)
            } else if companionEnabled, let growth, !growth.failed, let diary = growth.diary, !diary.spent {
                QuietButton(model: growth, diary: diary)
            }
            if showAllowance, let available = allowance?.available {
                Text(NumiLocalized.string(available.minorUnits < 0 ? "nm.short" : "nm.left",
                                          privacyAmountDisplayPolicy.display(available)))
                    .font(NumiFont.bodyStrong).foregroundStyle(NumiColor.accentDeep)
            }
        }
    }

    @ViewBuilder
    @MainActor private var contentView: some View {
        if sections.isEmpty {
            GeometryReader { proxy in
                NumiBottomAccessoryTrackingScrollView(accessibilityIdentifier: "scroll.transactionsHome") {
                    VStack(spacing: NumiSpacing.s5) {
                        summaryGrid.id("home.top")
                        if hasUnavailableHistoricalRate { currencySummaryNotice }
                        homeEmptyState
                    }
                    .padding(.horizontal, NumiSpacing.s5)
                    .padding(.top, NumiSpacing.s2)
                    .padding(.bottom, isBatchEditing ? 220 : 120)
                    .frame(minHeight: proxy.size.height)
                }
            }
        } else {
            NumiBottomAccessoryTrackingScrollView(accessibilityIdentifier: "scroll.transactionsHome", onScroll: { offset in
                let next = offset > (collapsed ? 60 : 128)
                if collapsed != next {
                    withAnimation(NumiMotion.feedback(reduce: reduceMotion)) { collapsed = next }
                }
            }) {
                LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                    Color.clear.frame(height: 1).id("home.top")
                    summaryGrid
                        .padding(.top, NumiSpacing.s2)
                        .padding(.horizontal, NumiSpacing.s5)
                        .padding(.bottom, NumiSpacing.s4)

                    if hasUnavailableHistoricalRate {
                        currencySummaryNotice
                            .padding(.horizontal, NumiSpacing.s5)
                            .padding(.bottom, NumiSpacing.s4)
                    }

                    recordsList
                }
                .padding(.bottom, isBatchEditing ? 220 : 120)
            }
        }
    }

    private var recordsList: some View {
        ForEach(sections) { section in
            Section {
                NumiGroupedCard {
                    ForEach(Array(section.rows.enumerated()), id: \.element.id) { index, row in
                        let isLast = index == section.rows.count - 1

                        transactionRow(row)
                            .transition(reduceMotion ? .identity : .opacity.combined(with: .scale(scale: 0.96)))

                        if !isLast {
                            NumiInsetDivider()
                        }
                    }
                }
                .padding(.horizontal, NumiSpacing.s5)
                .padding(.bottom, NumiSpacing.s2)
            } header: {
                HStack {
                    Text(section.title)
                        .font(NumiFont.rounded(size: 16, weight: .semibold))
                        .foregroundStyle(NumiColor.textSecondary.opacity(section.id == "today" || section.id == "yesterday" ? 1 : 0.92))

                    Spacer()

                    HStack(spacing: NumiSpacing.s1) {
                        if section.hasUnavailableHistoricalRate {
                            Text(NumiLocalized.string("currency.summary.unavailable"))
                                .font(NumiFont.caption)
                                .foregroundStyle(NumiColor.textTertiary)
                        } else if let expense = section.dailyExpense, expense.minorUnits > 0 {
                            Text(privacyAmountDisplayPolicy.display(expense, prefix: "-"))
                                .font(NumiFont.caption)
                                .foregroundStyle(NumiColor.expenseText)
                                .monospacedDigit()
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(NumiColor.expenseBackground)
                                .clipShape(NumiPaperShape(radius: 10))
                        }
                        if let income = section.dailyIncome, income.minorUnits > 0 {
                            Text(privacyAmountDisplayPolicy.display(income, prefix: "+"))
                                .font(NumiFont.caption)
                                .foregroundStyle(NumiColor.incomeText)
                                .monospacedDigit()
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(NumiColor.incomeBackground)
                                .clipShape(NumiPaperShape(radius: 10))
                        }
                    }
                }
                .textCase(nil)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, NumiSpacing.s5)
                .padding(.top, NumiSpacing.s4)
                .padding(.bottom, NumiSpacing.s2)
                .background(NumiColor.surfacePage)
                .accessibilityIdentifier("home.sectionDate.\(section.id)")
            }
        }
    }

    private var currencySummaryNotice: some View {
        Label(NumiLocalized.string("currency.summary.unavailable"), picnicSymbol: "exclamationmark.triangle.fill")
            .font(NumiFont.footnote)
            .foregroundStyle(NumiColor.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(NumiSpacing.s3)
            .background(NumiPaper(fill: NumiColor.surfaceCardSubtle))
            .accessibilityIdentifier("home.currencySummaryUnavailable")
    }

    private var undoBar: some View {
        HStack(spacing: NumiSpacing.s3) {
            Text(NumiLocalized.string("record.deleted"))
                .font(NumiFont.bodySmall)
                .foregroundStyle(NumiColor.textPrimary)
            Spacer()
            Button {
                withAnimation(NumiMotion.feedback(reduce: reduceMotion)) {
                    onUndoDelete()
                    showsUndo = false
                }
            } label: {
                Text(NumiLocalized.string("record.undo"))
                    .font(NumiFont.bodyStrong)
                    .foregroundStyle(NumiColor.accentDeep)
                    .frame(minWidth: 72, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(NumiPressStyle())
            .accessibilityIdentifier("action.undoDeleteRecord")
        }
        .padding(.horizontal, NumiSpacing.s4)
        .padding(.vertical, NumiSpacing.s3)
        .background(NumiPaper(fill: NumiColor.surfacePage, radius: 16))
        .shadow(color: NumiColor.floatingShadow, radius: 14, x: 0, y: 8)
    }

    private var batchUndoBar: some View {
        HStack(spacing: NumiSpacing.s3) {
            Text(NumiLocalized.string("batch.edit.updated"))
                .font(NumiFont.bodySmall)
                .foregroundStyle(NumiColor.textPrimary)
            Spacer()
            Button {
                if onUndoBatchCategory() {
                    batchUndoGeneration += 1
                    withAnimation(NumiMotion.feedback(reduce: reduceMotion)) {
                        showsBatchUndo = false
                    }
                }
            } label: {
                Text(NumiLocalized.string("batch.edit.undo"))
                    .font(NumiFont.bodyStrong)
                    .foregroundStyle(NumiColor.accentDeep)
                    .frame(minWidth: 72, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(NumiPressStyle())
            .accessibilityIdentifier("action.undoBatchCategory")
        }
        .padding(.horizontal, NumiSpacing.s4)
        .padding(.vertical, NumiSpacing.s3)
        .background(NumiPaper(fill: NumiColor.surfacePage, radius: 16))
        .shadow(color: NumiColor.floatingShadow, radius: 14, x: 0, y: 8)
    }

    private var searchToolbarButton: some View {
        HStack(spacing: 2) {
            if isBatchEditing {
                Button {
                    finishBatchEditing()
                } label: {
                    Text(NumiLocalized.string("common.done"))
                        .font(NumiFont.rounded(size: 16, weight: .semibold))
                        .foregroundStyle(NumiColor.accentDeep)
                        .frame(minHeight: NumiChromeMetrics.toolbarButtonHitSize)
                }
                .buttonStyle(NumiPressStyle())
                .accessibilityIdentifier("action.finishBatchEdit")
            } else {
                Button {
                    onSearch()
                } label: {
                    PicnicIcon(name: "search", size: 25)
                        .font(NumiFont.rounded(size: NumiChromeMetrics.toolbarSymbolSize, weight: .semibold))
                        .foregroundStyle(NumiColor.textSecondary)
                        .frame(
                            width: NumiChromeMetrics.toolbarButtonHitSize,
                            height: NumiChromeMetrics.toolbarButtonHitSize
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(NumiPressStyle())
                .accessibilityLabel(NumiLocalized.string("common.search"))
                .accessibilityIdentifier("action.openTransactionSearch")

            }
        }
    }

    private var homeEmptyState: some View {
        VStack(spacing: NumiSpacing.s5) {
            Spacer(minLength: 0)
            NumiCompanion(.empty, size: 92)
            VStack(spacing: NumiSpacing.s2) {
                Text(NumiLocalized.string(isNextPeriodEnabled ? "home.historyEmpty" : "empty.home.title"))
                    .font(NumiFont.bodyStrong)
                    .foregroundStyle(NumiColor.textPrimary)
                    .accessibilityIdentifier("home.empty.title")
                Text(NumiLocalized.string(isNextPeriodEnabled ? "home.historyHint" : "empty.home.desc"))
                    .font(NumiFont.bodySmall)
                    .foregroundStyle(NumiColor.textTertiary)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("home.empty.subtitle")
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, NumiSpacing.s6)
        .padding(.vertical, NumiSpacing.s5)
    }

    // MARK: - Ledger Switcher

    @ViewBuilder
    private var ledgerSwitcherChip: some View {
        if let ledger = currentLedger, ledgers.count > 1 {
            Button {
                showsLedgerPicker = true
            } label: {
                HStack(spacing: NumiSpacing.s1) {
                    PicnicIcon(name: "sticker28", size: 22)
                        .font(NumiFont.rounded(size: 12, weight: .medium))
                    Text(ledger.localizedDisplayName)
                        .font(NumiFont.rounded(size: 13, weight: .medium))
                        .lineLimit(1)
                    NumiSymbol(systemName: "chevron.down", size: 16)
                }
                .foregroundStyle(NumiColor.accentDeep)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(NumiColor.accentPrimary.opacity(0.12))
                .clipShape(NumiPaperShape(radius: 10))
            }
            .buttonStyle(NumiPressStyle())
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("button.ledgerSwitcher")
        }
    }

    private var ledgerPickerSheet: some View {
        NumiBottomSheet(
            title: NumiLocalized.string( "ledger.switch.title"),
            contentMode: .scroll,
            accessibilityPrefix: "sheet.ledgerPicker",
            dismissTitle: NumiLocalized.string( "common.close"),
            onDismiss: {
                showsLedgerPicker = false
            }
        ) {
            VStack(spacing: NumiSpacing.s2) {
                ForEach(ledgers) { ledger in
                    Button {
                        onSelectLedger(ledger)
                        showsLedgerPicker = false
                    } label: {
                        HStack(spacing: NumiSpacing.s3) {
                            NumiLedgerIcon(current: ledger.id == currentLedger?.id)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ledger.localizedDisplayName)
                                    .font(NumiFont.bodyStrong)
                                    .foregroundStyle(NumiColor.textPrimary)
                                Text(ledger.currencyCode)
                                    .font(NumiFont.footnote)
                                    .foregroundStyle(NumiColor.textTertiary)
                            }
                            Spacer()
                            if ledger.id == currentLedger?.id {
                                NumiCheck(selected: true)
                                    .font(NumiFont.rounded(size: 18, weight: .semibold))
                                    .foregroundStyle(NumiColor.accentDeep)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                        .padding(.horizontal, NumiSpacing.s4)
                        .numiChoice(selected: ledger.id == currentLedger?.id)
                    }
                    .buttonStyle(NumiPressStyle())
                    .accessibilityAddTraits(ledger.id == currentLedger?.id ? .isSelected : [])
                    .accessibilityIdentifier("ledger.option.\(ledger.id.uuidString)")
                }
            }
            .padding(.horizontal, NumiSpacing.s4)
            .padding(.bottom, NumiSpacing.s4)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sheet.ledgerPicker")
    }

    private var homePeriodPickerSheet: some View {
        NumiBottomSheet(
            title: NumiLocalized.string( "home.timeRange"),
            contentMode: .scroll,
            accessibilityPrefix: "sheet.homePeriodPicker",
            dismissTitle: NumiLocalized.string( "common.close"),
            onDismiss: {
                showsPeriodPicker = false
            }
        ) {
            VStack(spacing: NumiSpacing.s2) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        periodStep(previous: true)
                        Text(periodTitle).font(NumiFont.bodyStrong).lineLimit(1)
                            .frame(maxWidth: .infinity)
                        periodStep(previous: false).disabled(!isNextPeriodEnabled)
                    }
                    VStack {
                        Text(periodTitle).font(NumiFont.bodyStrong)
                        HStack {
                            periodStep(previous: true)
                            Spacer()
                            periodStep(previous: false).disabled(!isNextPeriodEnabled)
                        }
                    }
                }
                if isNextPeriodEnabled { returnToCurrentPeriod(inPicker: true) }
                ForEach(HomePeriod.allCases) { period in
                    Button {
                        onSelectPeriod(period)
                        showsPeriodPicker = false
                    } label: {
                        HStack(spacing: NumiSpacing.s3) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(periodTitle(for: period))
                                    .font(NumiFont.bodyStrong)
                                    .foregroundStyle(NumiColor.textPrimary)
                                Text(periodDescription(for: period))
                                    .font(NumiFont.footnote)
                                    .foregroundStyle(NumiColor.textTertiary)
                            }
                            Spacer()
                            if period == selectedPeriod {
                                NumiCheck(selected: true)
                                    .font(NumiFont.rounded(size: 18, weight: .semibold))
                                    .foregroundStyle(NumiColor.accentDeep)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                        .padding(.horizontal, NumiSpacing.s4)
                        .numiChoice(selected: period == selectedPeriod)
                    }
                    .buttonStyle(NumiPressStyle())
                    .accessibilityAddTraits(period == selectedPeriod ? .isSelected : [])
                    .accessibilityIdentifier("home.period.option.\(periodOptionIdentifier(period))")
                }
            }
            .padding(.horizontal, NumiSpacing.s4)
            .padding(.bottom, NumiSpacing.s4)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sheet.homePeriodPicker")
    }

    private func periodStep(previous: Bool) -> some View {
        let key = previous ? "home.period.previous" : "home.period.next"
        return Button {
            if previous { changePeriod(.leading, onPreviousPeriod) }
            else if isNextPeriodEnabled { changePeriod(.trailing, onNextPeriod) }
        } label: {
            Text(NumiLocalized.string(key)).font(NumiFont.bodySmall)
                .frame(minWidth: 68, minHeight: 44).padding(.horizontal, 6)
                .background(NumiPaper(fill: NumiColor.surfaceCardSubtle, radius: 12))
        }.buttonStyle(NumiPressStyle()).accessibilityIdentifier(key)
    }

    private func periodTitle(for period: HomePeriod) -> String {
        switch period {
        case .week:
            return NumiLocalized.string( "home.period.week")
        case .month:
            return NumiLocalized.string( "home.period.month")
        case .quarter:
            return NumiLocalized.string( "home.period.quarter")
        case .year:
            return NumiLocalized.string( "home.period.year")
        }
    }

    private func periodDescription(for period: HomePeriod) -> String {
        switch period {
        case .week:
            return NumiLocalized.string( "home.period.desc.week")
        case .month:
            return NumiLocalized.string( "home.period.desc.month")
        case .quarter:
            return NumiLocalized.string( "home.period.desc.quarter")
        case .year:
            return NumiLocalized.string( "home.period.desc.year")
        }
    }

    private func periodOptionIdentifier(_ period: HomePeriod) -> String {
        switch period {
        case .week:
            return "week"
        case .month:
            return "month"
        case .quarter:
            return "quarter"
        case .year:
            return "year"
        }
    }

    @ViewBuilder
    private func transactionRow(_ row: TransactionHomeRow) -> some View {
        if isBatchEditing {
            batchSelectionRow(row)
        } else {
            PressableRow(onSelect: { onSelect(row.transaction) }) {
                recordRowContent(row)
            }
            .contextMenu {
                Button {
                    onEdit(row.transaction)
                } label: {
                    Label(NumiLocalized.string("common.edit"), picnicSymbol: "square.and.pencil")
                }
                .accessibilityIdentifier("action.context.editRecord")

                Button {
                    pendingDelete = row.transaction
                } label: {
                    Label(NumiLocalized.string("common.delete"), picnicSymbol: "trash")
                }
                .accessibilityIdentifier("action.context.deleteRecord")

                Button {
                    onShare(row.transaction)
                } label: {
                    Label(NumiLocalized.string("common.share"), picnicSymbol: "square.and.arrow.up")
                }
                .accessibilityIdentifier("action.context.shareRecord")

                Button {
                    onReuse(row.transaction, false)
                } label: {
                    Label(NumiLocalized.string("record.shortcut.again"), picnicSymbol: "record.again")
                }
                .accessibilityIdentifier("action.context.again")

                Button {
                    onReuse(row.transaction, true)
                } label: {
                    Label(NumiLocalized.string("record.shortcut.copy"), picnicSymbol: "doc.on.doc")
                }
                .accessibilityIdentifier("action.context.copy")

                if !templates.values.contains(where: { $0.id == row.id }) {
                    Button {
                        templates.save(row.transaction, name: row.transaction.note.isEmpty ? row.fallbackCategoryName : row.transaction.note)
                    } label: {
                        Label(NumiLocalized.string("nm.template"), picnicSymbol: "bookmark")
                    }
                }

                Button {
                    openBatchEditing(row.transaction)
                } label: {
                    Label(NumiLocalized.string("batch.edit"), picnicSymbol: "checklist")
                }
                .disabled(row.transaction.type == .transfer)
                .accessibilityIdentifier("action.context.batchEdit")
            }
        }
    }

    private func batchSelectionRow(_ row: TransactionHomeRow) -> some View {
        let isSelected = selectedBatchTransactionIDs.contains(row.id)
        let isSelectable = isSelected || BatchTransactionSelectionPolicy.canAdd(
            row.transaction,
            to: selectedBatchTransactions
        )

        return Button {
            toggleBatchSelection(row.transaction)
        } label: {
            HStack(spacing: NumiSpacing.s3) {
                NumiCheck(selected: isSelected)
                recordRowContent(row)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(NumiPressStyle())
        .disabled(!isSelectable)
        .accessibilityIdentifier("batch.edit.record.\(row.id.uuidString)")
        .accessibilityValue(isSelected ? "selected" : "unselected")
    }

    private func recordRowContent(_ row: TransactionHomeRow) -> some View {
        NumiRecordRow(
            transaction: row.transaction,
            categoryName: resolvedCategoryName(for: row),
            iconName: resolvedIconName(for: row),
            subtitle: resolvedSubtitle(for: row),
            style: .grouped
        )
    }

    private var selectedBatchTransactions: [NumiCore.Transaction] {
        sections
            .flatMap { $0.rows.map(\.transaction) }
            .filter { selectedBatchTransactionIDs.contains($0.id) }
    }

    private var batchCategories: [NumiCore.Category] {
        guard let transaction = selectedBatchTransactions.first,
              let kind = categoryKind(for: transaction.type) else {
            return []
        }
        return categories.filter { $0.kind == kind && !$0.isHidden }
    }

    private var batchCategorySheet: some View {
        NumiBottomSheet(
            title: NumiLocalized.string("batch.edit.choose.category"),
            dismissTitle: NumiLocalized.string("common.cancel"),
            onDismiss: { showsBatchCategoryPicker = false }
        ) {
            NumiCategoryGrid(categories: batchCategories, selectedID: pendingBatchCategory?.id) { category in
                withAnimation(NumiMotion.feedback(reduce: reduceMotion)) {
                    pendingBatchCategory = category
                }
            }
            .padding(NumiSpacing.s5)
        }
        .safeAreaInset(edge: .bottom) {
            if let category = pendingBatchCategory {
                VStack(spacing: 10) {
                    Text(NumiLocalized.string("batch.edit.preview.message",
                                              selectedBatchTransactionIDs.count, category.localizedDisplayName))
                        .font(NumiFont.body)
                        .foregroundStyle(NumiColor.textPrimary)
                    Button(NumiLocalized.string("batch.edit.preview.apply")) {
                        showsBatchCategoryPicker = false
                        applyBatchCategory(category)
                    }
                    .buttonStyle(NumiActionStyle(icon: "check"))
                    .accessibilityIdentifier("action.confirmBatchCategory")
                }
                .padding(NumiSpacing.s4)
                .background(NumiColor.surfacePage)
                .transition(reduceMotion ? .identity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private var batchSelectionBar: some View {
        HStack(spacing: NumiSpacing.s3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(NumiLocalized.string("batch.edit.selected", selectedBatchTransactionIDs.count))
                    .font(NumiFont.bodyStrong)
                    .foregroundStyle(NumiColor.textPrimary)
                Text(NumiLocalized.string("batch.edit.hint"))
                    .font(NumiFont.footnote)
                    .foregroundStyle(NumiColor.textTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            Button {
                showsBatchCategoryPicker = true
            } label: {
                Text(NumiLocalized.string("batch.edit.apply"))
                    .font(NumiFont.bodyStrong)
                    .foregroundStyle(NumiColor.onControlFillStrong)
                    .padding(.horizontal, NumiSpacing.s4)
                    .frame(minHeight: 44)
                    .background(NumiPaper(fill: NumiColor.controlFillStrong, radius: 10, strong: true))
            }
            .buttonStyle(NumiPressStyle())
            .disabled(selectedBatchTransactionIDs.isEmpty || batchCategories.isEmpty)
            .accessibilityIdentifier("action.applyBatchCategory")
        }
        .padding(NumiSpacing.s3)
        .background(NumiPaper(fill: NumiColor.surfacePage, radius: 16))
        .shadow(color: NumiColor.floatingShadow, radius: 16, x: 0, y: 8)
    }

    private func openBatchEditing(_ transaction: NumiCore.Transaction) {
        switch membership.decision(for: .openBatchEdit) {
        case .granted:
            withAnimation(NumiMotion.feedback(reduce: reduceMotion)) {
                selectedBatchTransactionIDs = [transaction.id]
                isBatchEditing = true
            }
        case .blocked(let context):
            membershipPaywallContext = context
        }
    }

    private func resetBatchContext() {
        showsBatchUndo = false
        showsBatchCategoryPicker = false
        pendingBatchCategory = nil
        if isBatchEditing { finishBatchEditing() }
    }

    private func finishBatchEditing() {
        withAnimation(NumiMotion.feedback(reduce: reduceMotion)) {
            selectedBatchTransactionIDs.removeAll()
            isBatchEditing = false
        }
    }

    private func applyBatchCategory(_ category: NumiCore.Category) {
        defer { pendingBatchCategory = nil }
        guard BatchTransactionSelectionPolicy.canApply(ids: selectedBatchTransactionIDs,
                visible: selectedBatchTransactions, ledgerID: currentLedger?.id),
              batchCategories.contains(where: { $0.id == category.id }) else {
            resetBatchContext()
            return
        }
        guard onBatchCategory(selectedBatchTransactionIDs, category.id) else { return }
        finishBatchEditing()
        showBatchUndo()
    }

    private func showBatchUndo() {
        batchUndoGeneration += 1
        let generation = batchUndoGeneration
        withAnimation(NumiMotion.feedback(reduce: reduceMotion)) {
            showsBatchUndo = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            guard generation == batchUndoGeneration else { return }
            withAnimation(NumiMotion.feedback(reduce: reduceMotion)) {
                showsBatchUndo = false
            }
        }
    }

    private func toggleBatchSelection(_ transaction: NumiCore.Transaction) {
        if selectedBatchTransactionIDs.contains(transaction.id) {
            selectedBatchTransactionIDs.remove(transaction.id)
        } else if BatchTransactionSelectionPolicy.canAdd(transaction, to: selectedBatchTransactions) {
            selectedBatchTransactionIDs.insert(transaction.id)
        }
    }

    private func categoryKind(for type: TransactionType) -> CategoryKind? {
        switch type {
        case .expense: .expense
        case .income: .income
        case .transfer: nil
        }
    }

    private func resolvedCategoryName(for row: TransactionHomeRow) -> String {
        RuntimeLocalizedDisplay.categoryName(
            for: row.transaction,
            categories: categories,
            fallbackCategoryName: row.fallbackCategoryName
        )
    }

    private func resolvedIconName(for row: TransactionHomeRow) -> String {
        RuntimeLocalizedDisplay.categoryIconName(
            for: row.transaction,
            categories: categories,
            fallbackCategoryIcon: row.fallbackIconName
        )
    }

    private func resolvedSubtitle(for row: TransactionHomeRow) -> String? {
        RuntimeLocalizedDisplay.transferSubtitle(
            for: row.transaction,
            accounts: accounts,
            fallbackSubtitle: row.fallbackSubtitle
        )
    }
}

// MARK: - PressableRow

private struct PressableRow<Content: View>: View {
    let onSelect: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        Button(action: onSelect) {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(NumiPressStyle())
    }
}
