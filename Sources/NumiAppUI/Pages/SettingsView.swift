import SwiftUI
import LocalAuthentication
import NumiCore

extension LedgerStatistics {
    func displayedAverageExpense(privacy: PrivacyAmountDisplayPolicy) -> String {
        guard let averageDailyExpense else { return "—" }
        return privacy.display(averageDailyExpense)
    }
}

public struct SettingsView: View {
    enum AIKeyTestFailure: Equatable {
        case emptyKey
        case unknownProvider
        case invalidURL
        case unauthorized
        case httpStatus(Int)
        case transport

        var displayMessage: String {
            switch self {
            case .emptyKey:
                return NumiLocalized.string("setting.ai.error.empty.key")
            case .unknownProvider:
                return NumiLocalized.string("setting.ai.error.unknown")
            case .invalidURL:
                return NumiLocalized.string("setting.ai.error.invalid.url")
            case .unauthorized:
                return NumiLocalized.string("setting.ai.error.unauthorized")
            case .httpStatus(let statusCode):
                return NumiLocalized.string("setting.ai.test.fail", statusCode)
            case .transport:
                return NumiLocalized.string("ai.review.connection")
            }
        }
    }

    private let categories: [NumiCore.Category]
    private let accounts: [Account]
    private let transactions: [NumiCore.Transaction]
    private let exchangeRateHistory: ExchangeRateHistory
    private let ledgers: [Ledger]
    private let currentLedgerID: UUID?
    private let receiptActions: ReceiptActions?
    private let ledgerTransactionCounts: [UUID: Int]
    private let exportSnapshot: (() -> BookkeepingSnapshot)?
    private let importSnapshot: ((BookkeepingSnapshot) throws -> Void)?
    private let csvComparisonRecords: (() -> [NumiCore.Transaction])?
    private let appendTransactions: ((StatementBatch) throws -> Void)?
    @ObservedObject private var membership = MembershipController.shared
    @ObservedObject private var themeController = NumiThemeController.shared
    private var membershipStatus: MembershipStatus {
        if !membership.hasResolvedStatus, let tier = membership.cachedTier {
            return MembershipStatus(tier: tier, source: .cached)
        }
        return membership.status
    }
    private let onManageLedgers: () -> Void
    private let onCategoryVisibilityChange: (NumiCore.Category, Bool) -> Void
    private let onAccountVisibilityChange: (Account, Bool) -> Void
    private let onAccountCreate: (AccountDraft) -> Void
    private let onAccountUpdate: (Account, AccountDraft) -> Void
    private let onCategoryCreate: ((CategoryKind, String, String) -> Void)?
    private let onCategoryDelete: ((NumiCore.Category) -> Void)?
    private let onAccountDelete: ((Account) -> Void)?
    private let onOpenPlans: () -> Void

    @AppStorage("app.privacy.lockEnabled") private var isLockEnabled = false
    @AppStorage("app.privacy.autoBlur") private var isAutoBlurEnabled = false
    @Environment(\.privacyAmountDisplayPolicy) private var privacyAmountDisplayPolicy
    @AppStorage("widget.showAmounts") private var showWidgetAmounts = false
    @AppStorage("app.privacy.hideAmounts") private var isAmountDisplayHidden = false
    @AppStorage("app.privacy.lockMethod") private var lockMethod: String = "biometric"
    @AppStorage("app.privacy.passcode") private var storedPasscode: String = ""
    @State private var showLockMethodSheet = false
    @State private var showPasscodeSetup = false
    @State private var pendingLockMethod: String?
    @State private var passcodeMode: PasscodeMode = .setup
    @State private var showLanguageSheet = false
    @State private var isSearching = false
    @State private var query = ""
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var statisticsDay = Calendar.current.startOfDay(for: .now)
    @AppStorage("app.language") private var languageCode: String = "system"
    @AppStorage(PlanReminderPreferences.installmentDays, store: PlanReminderPreferences.store) private var installmentReminderDaysBefore = 1
    @AppStorage(PlanReminderPreferences.subscriptionDays, store: PlanReminderPreferences.store) private var subscriptionReminderDaysBefore = 1

    @AppStorage("app.ai.provider") private var aiProvider: String = "claude"
    @AppStorage("app.ai.claudeAPIKey") private var claudeAPIKey: String = ""
    @AppStorage("app.ai.qwenAPIKey") private var qwenAPIKey: String = ""
    @AppStorage("app.ai.deepseekAPIKey") private var deepseekAPIKey: String = ""
    @AppStorage("app.settings.requestAIConfiguration") private var requestAIConfiguration = false
    @State private var showAIKeySheet = false
    @State private var editingProvider: String = "claude"
    @State private var editingClaudeKey: String = ""
    @State private var editingQwenKey: String = ""
    @State private var editingDeepseekKey: String = ""
    @State private var isTestingKey = false
    @State private var testResult: TestResult?

    private enum TestResult: Equatable {
        case success
        case failure(AIKeyTestFailure)

        var isSuccess: Bool {
            if case .success = self { return true }
            return false
        }

        var message: String {
            if case .failure(let failure) = self { return failure.displayMessage }
            return ""
        }
    }

    public init(
        categories: [NumiCore.Category] = [],
        accounts: [Account] = [],
        transactions: [NumiCore.Transaction] = [],
        exchangeRateHistory: ExchangeRateHistory = ExchangeRateHistory(),
        ledgers: [Ledger] = [],
        currentLedgerID: UUID? = nil,
        receiptActions: ReceiptActions? = nil,
        ledgerTransactionCounts: [UUID: Int] = [:],
        exportSnapshot: (() -> BookkeepingSnapshot)? = nil,
        importSnapshot: ((BookkeepingSnapshot) throws -> Void)? = nil,
        appendTransactions: ((StatementBatch) throws -> Void)? = nil,
        csvComparisonRecords: (() -> [NumiCore.Transaction])? = nil,
        membershipStatus: MembershipStatus = .free,
        onManageLedgers: @escaping () -> Void = {},
        onCategoryVisibilityChange: @escaping (NumiCore.Category, Bool) -> Void = { _, _ in },
        onAccountVisibilityChange: @escaping (Account, Bool) -> Void = { _, _ in },
        onAccountCreate: @escaping (AccountDraft) -> Void = { _ in },
        onAccountUpdate: @escaping (Account, AccountDraft) -> Void = { _, _ in },
        onCategoryCreate: ((CategoryKind, String, String) -> Void)? = nil,
        onCategoryDelete: ((NumiCore.Category) -> Void)? = nil,
        onAccountDelete: ((Account) -> Void)? = nil,
        onOpenPlans: @escaping () -> Void = {}
    ) {
        self.categories = categories
        self.accounts = accounts
        self.transactions = transactions
        self.exchangeRateHistory = exchangeRateHistory
        self.ledgers = ledgers
        self.currentLedgerID = currentLedgerID
        self.receiptActions = receiptActions
        self.ledgerTransactionCounts = ledgerTransactionCounts
        self.exportSnapshot = exportSnapshot
        self.importSnapshot = importSnapshot
        self.appendTransactions = appendTransactions
        self.csvComparisonRecords = csvComparisonRecords
        self.onManageLedgers = onManageLedgers
        self.onCategoryVisibilityChange = onCategoryVisibilityChange
        self.onAccountVisibilityChange = onAccountVisibilityChange
        self.onAccountCreate = onAccountCreate
        self.onAccountUpdate = onAccountUpdate
        self.onCategoryCreate = onCategoryCreate
        self.onCategoryDelete = onCategoryDelete
        self.onAccountDelete = onAccountDelete
        self.onOpenPlans = onOpenPlans
    }

    public var body: some View {
        Group {
            if isSearching {
                searchResults
            } else {
                settingsHome
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if isSearching {
                    Button(NumiLocalized.string("common.cancel")) {
                        query = ""
                        isSearching = false
                    }
                    .accessibilityIdentifier("settings.search.cancel")
                } else {
                    Button { isSearching = true } label: {
                        PicnicIcon(name: "search", size: 23).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(NumiLocalized.string("setting.search"))
                    .accessibilityIdentifier("settings.search")
                }
            }
        }
        .background(NumiColor.surfacePage)
        .navigationTitle(NumiLocalized.string("setting.title"))
        .modifier(LargeTitleNavigationChrome())
        .onAppear {
            refreshStatisticsDay()
            presentRequestedAIConfigurationIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            refreshStatisticsDay()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshStatisticsDay() }
        }
        .onChange(of: requestAIConfiguration) { _, _ in presentRequestedAIConfigurationIfNeeded() }
        .numiSheet(isPresented: $showAIKeySheet) {
            aiConfigSheet
                .presentationDetents([.height(500), .large])
                .presentationDragIndicator(.visible)
                .onAppear {
                    testResult = nil
                    editingProvider = aiProvider
                    editingClaudeKey = claudeAPIKey
                    editingQwenKey = qwenAPIKey
                    editingDeepseekKey = deepseekAPIKey
                }
        }
        .numiSheet(isPresented: $showLockMethodSheet, onDismiss: {
            if pendingLockMethod != nil {
                passcodeMode = .setup
                showPasscodeSetup = true
            }
        }) {
            lockMethodSheet
                .presentationDetents([.height(280), .large])
        }
        .numiSheet(isPresented: $showPasscodeSetup, onDismiss: { pendingLockMethod = nil }) {
            NumiPasscodeSheet(
                isPresented: $showPasscodeSetup,
                mode: passcodeMode,
                onVerified: {
                    if let method = pendingLockMethod { enableLock(method) }
                }
            )
            .presentationDetents([.height(480), .large])
        }
        .numiSheet(isPresented: $showLanguageSheet) {
            languageSheet
                .presentationDetents([.medium])
        }
    }

    @Environment(\.growth) private var growth
    @MainActor private var settingsHome: some View {
        let stats = statistics
        return NumiBottomAccessoryTrackingScrollView(accessibilityIdentifier: "scroll.settingsHome") {
            VStack(alignment: .leading, spacing: 12) {
                SettingsProfile(
                    status: membershipStatus,
                    milestone: LedgerMilestone(count: stats.recordCount, streak: growth?.diary?.current ?? stats.streakDays)
                )
                GrowthEntry()
                statsRow(stats)
#if DEBUG
                Button {
                    if membership.isTestProMembershipEnabled {
                        Task { await membership.disableTestProMembership() }
                    } else {
                        membership.enableTestProMembership()
                    }
                } label: {
                    HStack(spacing: NumiSpacing.s3) {
                        PicnicIcon(name: membership.isTestProMembershipEnabled ? "check" : "sticker21", size: 18)
                        Text(NumiLocalized.string(membership.isTestProMembershipEnabled ? "membership.debug.disable" : "membership.debug.enable"))
                        Spacer()
                    }
                    .font(NumiFont.rounded(size: 13, weight: .bold))
                    .foregroundStyle(NumiColor.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, NumiSpacing.s4)
                    .padding(.vertical, NumiSpacing.s3)
                    .background(NumiPaper(fill: NumiColor.controlFill))
                }
                .buttonStyle(NumiPressStyle())
                .accessibilityIdentifier("settings.debugProToggle")
#endif
                categoryLinks(SettingsCategory.allCases)
            }
            .padding(.horizontal, NumiSpacing.s5)
            .padding(.top, NumiSpacing.s4)
            .padding(.bottom, 120)
        }
    }

    private var searchResults: some View {
        let results = SettingsSearch(query: query, available: SettingsItem.allCases.filter(isAvailable))
        return VStack(spacing: 12) {
            SettingsSearchField(text: $query)
            NumiBottomAccessoryTrackingScrollView(accessibilityIdentifier: "scroll.settingsSearch") {
                VStack(spacing: 12) {
                    if !results.items.isEmpty {
                        settingsRows(results.items).numiCard()
                    }
                    categoryLinks(results.categories)
                    if results.items.isEmpty && results.categories.isEmpty {
                        NumiCompanion(.searching, size: 86)
                        Text(NumiLocalized.string("setting.search.empty"))
                            .font(NumiFont.body)
                            .foregroundStyle(NumiColor.textSecondary)
                            .accessibilityIdentifier("settings.search.empty")
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 120)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .padding(.horizontal, NumiSpacing.s5)
    }

    private func categoryLinks(_ categories: [SettingsCategory]) -> some View {
        VStack(spacing: 2) {
            ForEach(categories) { category in
                NavigationLink {
                    SettingsCategoryPage(category: category) {
                        settingsRows(category.items.filter(isAvailable))
                    }
                } label: {
                    SettingsCategoryCard(category: category)
                }
                .buttonStyle(NumiPressStyle())
                .accessibilityIdentifier("settings.category.\(category.rawValue)")
            }
        }
    }

    private func isAvailable(_ item: SettingsItem) -> Bool {
        switch item {
        case .importExport, .backup: exportSnapshot != nil && importSnapshot != nil && appendTransactions != nil
        case .unlockMethod: isLockEnabled
        case .changePassword: isLockEnabled && (lockMethod == "passcode" || lockMethod == "both")
        default: true
        }
    }

    private func settingsRows(_ items: [SettingsItem]) -> some View {
        VStack(spacing: 0) {
            ForEach(items, id: \.self) { item in
                settingsItem(item)
            }
        }
    }

    @ViewBuilder
    private func settingsItem(_ item: SettingsItem) -> some View {
        let title = NumiLocalized.string(item.rawValue)
        switch item {
        case .plans:
            Button { onOpenPlans() } label: { settingsRow(title, icon: "calendar.badge.clock") }
                .buttonStyle(NumiPressStyle()).accessibilityIdentifier("settings.plans")
        case .quickSetup:
            NavigationLink {
                ShortcutSetupView(rehearsal: { siriGuide }) { section in
                    if let ledger = ledgers.first(where: { $0.id == currentLedgerID }) {
                        switch section {
                        case .phrase:
                            ShortcutMerchantSettings(ledger: ledger, snapshot: exportSnapshot).id(ledger.id)
                        case .templates:
                            ShortcutTemplateSettings(ledger: ledger, accounts: accounts, categories: categories).id(ledger.id)
                        case .screen, .messages:
                            if let receiptActions {
                                ReceiptActivityLink(ledger: ledger, actions: receiptActions, categories: categories,
                                                    accounts: accounts, messages: section == .messages)
                                    .id(ledger.id)
                            }
                            if section == .messages { PaymentAutomationView(ledger: ledger) }
                        }
                    }
                }
            } label: { settingsRow(title, icon: "checkbook") }
                .buttonStyle(NumiPressStyle()).accessibilityIdentifier("settings.quickSetup")
        case .widget:
            HStack(spacing: NumiSpacing.s3) {
                NumiSymbol(systemName: "square.grid.2x2", size: 22).numiIconTile()
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(NumiFont.bodyStrong)
                    Text(NumiLocalized.string(isLockEnabled || isAmountDisplayHidden ? "nm.widget.blocked" : "nm.widget.info"))
                        .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Toggle(title, isOn: $showWidgetAmounts).toggleStyle(NumiSwitchStyle(showsLabel: false))
                    .accessibilityIdentifier("toggle.widget.amounts")
            }.padding(NumiSpacing.s4)
        case .planSettings:
            NavigationLink { PlanSettingsView() } label: { settingsRow(title, icon: "slider.horizontal.3") }
                .buttonStyle(NumiPressStyle()).accessibilityIdentifier("settings.planSettings")
        case .ledgers:
            Button { onManageLedgers() } label: { settingsRow(title, icon: "book") }
                .buttonStyle(NumiPressStyle()).accessibilityIdentifier("settings.ledgers")
        case .categories:
            NavigationLink { CategoryManagementView(categories: categories, onVisibilityChange: onCategoryVisibilityChange, onCategoryCreate: onCategoryCreate, onCategoryDelete: onCategoryDelete) } label: { settingsRow(title, icon: "square.grid.2x2") }
                .buttonStyle(NumiPressStyle()).accessibilityIdentifier("settings.categories")
        case .accounts:
            NavigationLink { AccountManagementView(accounts: accounts, transactions: transactions, categories: categories, exchangeRateHistory: exchangeRateHistory, onVisibilityChange: onAccountVisibilityChange, onCreate: onAccountCreate, onUpdate: onAccountUpdate, onDelete: onAccountDelete) } label: { settingsRow(title, icon: "creditcard") }
                .buttonStyle(NumiPressStyle()).accessibilityIdentifier("settings.accounts")
        case .currency:
            NavigationLink { CurrencyManagementView() } label: { settingsRow(title, icon: "dollarsign.circle") }
                .buttonStyle(NumiPressStyle()).accessibilityIdentifier("settings.currency")
        case .sync:
            NavigationLink {
                SyncSettingsView(onPrepareMigration: {
                    guard let exportSnapshot else { throw CloudMigrationTransferError.stage }
                    try CloudMigrationTransferService.shared.stage(exportSnapshot())
                }, hasPendingMigration: {
                    CloudMigrationTransferService.shared.isMigrationPending
                }, onMigrationAssessment: {
                    let transfer = CloudMigrationTransferService.shared
                    guard transfer.isMigrationPending, let exportSnapshot else { return nil }
                    return CloudMigrationPolicy.assessment(local: try transfer.load(), cloud: exportSnapshot())
                }, onResolveMigration: { strategy in
                    let transfer = CloudMigrationTransferService.shared
                    guard let exportSnapshot, let importSnapshot else { throw CloudMigrationTransferError.load }
                    try CloudMigrationCoordinator(transferService: transfer).apply(local: try transfer.load(), cloud: exportSnapshot(), strategy: strategy, writeDestination: importSnapshot)
                })
            } label: { settingsRow(title, icon: "icloud") }
                .buttonStyle(NumiPressStyle()).accessibilityIdentifier("settings.sync")
        case .importExport:
            if let export = exportSnapshot, let importFn = importSnapshot, let appendFn = appendTransactions {
                NavigationLink { DataManagementView(exportSnapshot: export, importSnapshot: importFn, appendTransactions: appendFn, csvComparisonRecords: csvComparisonRecords, currentLedgerID: currentLedgerID) } label: { settingsRow(title, icon: "square.and.arrow.up") }
                    .buttonStyle(NumiPressStyle()).accessibilityIdentifier("settings.importExport")
            }
        case .backup:
            if let export = exportSnapshot, let importFn = importSnapshot {
                NavigationLink { BackupView(exportSnapshot: export, importSnapshot: importFn) } label: { settingsRow(title, icon: "lock.doc") }
                    .buttonStyle(NumiPressStyle()).accessibilityIdentifier("settings.backup")
            }
        case .language:
            Button { showLanguageSheet = true } label: { settingsRow(title, icon: "globe", trailingText: currentLanguageName) }
                .buttonStyle(NumiPressStyle()).accessibilityIdentifier("settings.language")
        case .theme:
            NavigationLink { ThemeSelectionView() } label: { settingsRow(title, icon: "paintpalette") }
                .buttonStyle(NumiPressStyle()).accessibilityIdentifier("settings.theme")
        case .privacyLock:
            privacyLockRow
        case .unlockMethod:
            lockMethodRow
        case .changePassword:
            changePasscodeRow
        case .autoBlur:
            autoBlurRow
        case .hideAmounts:
            hiddenAmountRow
        case .installmentReminder:
            reminderPreferenceRow(title: title, description: NumiLocalized.string("setting.installment.reminder.days.desc"), icon: "creditcard", selection: $installmentReminderDaysBefore, accessibilityID: "settings.installmentReminderDays", showsDivider: true)
        case .subscriptionReminder:
            reminderPreferenceRow(title: title, description: NumiLocalized.string("setting.subscription.reminder.days.desc"), icon: "repeat", selection: $subscriptionReminderDaysBefore, accessibilityID: "settings.subscriptionReminderDays", showsDivider: false)
        case .ai:
            Button { showAIKeySheet = true } label: { settingsRow(title, icon: "brain", trailingText: currentProviderDisplayName) }
                .buttonStyle(NumiPressStyle()).accessibilityIdentifier("settings.ai")
        case .siri:
            NavigationLink {
                siriGuide
            } label: {
                settingsRow(title, icon: "mic.and.signal.meter", trailingText: NumiLocalized.string("siri.try.local"))
            }
                .buttonStyle(NumiPressStyle()).accessibilityIdentifier("settings.siriShortcuts")
        }
    }

    private var siriGuide: some View {
        SiriShortcutsGuideView(
            ledger: CurrentLedgerSelectionPolicy.resolve(currentLedgerID: currentLedgerID, from: ledgers),
            categories: categories, accounts: accounts
        )
    }

    private func presentRequestedAIConfigurationIfNeeded() {
        guard requestAIConfiguration else { return }
        requestAIConfiguration = false
        editingProvider = aiProvider
        editingClaudeKey = claudeAPIKey
        editingQwenKey = qwenAPIKey
        editingDeepseekKey = deepseekAPIKey
        showAIKeySheet = true
    }

    static func providerDisplayName(for providerID: String) -> String {
        switch providerID {
        case "claude":
            return NumiLocalized.string("setting.ai.provider.claude")
        case "qwen":
            return NumiLocalized.string("setting.ai.provider.qwen")
        case "deepseek":
            return NumiLocalized.string("setting.ai.provider.deepseek")
        default:
            return providerID
        }
    }

    // MARK: - Language

    private var currentLanguageName: String {
        NumiAppLanguage.displayName(for: languageCode)
    }

    private struct LangOption: Identifiable {
        let id: String
        let title: String
    }

    private var languageOptions: [LangOption] {
        NumiAppLanguage.allCases.map { .init(id: $0.rawValue, title: $0.displayName) }
    }

    private var languageSheet: some View {
        NumiBottomSheet(
            title: NumiLocalized.string( "setting.language"),
            contentMode: .scroll,
            accessibilityPrefix: "sheet.language",
            dismissTitle: NumiLocalized.string( "common.close"),
            onDismiss: { showLanguageSheet = false }
        ) {
            VStack(spacing: 0) {
                ForEach(Array(languageOptions.enumerated()), id: \.element.id) { index, option in
                    let isSelected = languageCode == option.id
                    Button {
                        guard !isSelected else { return }
                        UserDefaults.standard.set(option.id, forKey: NumiAppLanguage.pendingToastDefaultsKey)
                        languageCode = option.id
                        showLanguageSheet = false
                    } label: {
                        HStack(spacing: NumiSpacing.s3) {
                            Text(option.title)
                                .font(NumiFont.rounded(size: 17, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(NumiColor.textPrimary)
                            Spacer()
                            if isSelected {
                                NumiCheck(selected: true)
                                    .font(NumiFont.rounded(size: 20, weight: .semibold))
                                    .foregroundStyle(NumiColor.accentDeep)
                            }
                        }
                        .padding(.horizontal, NumiSpacing.s4)
                        .padding(.vertical, 14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(NumiPressStyle())
                    .accessibilityIdentifier("language.\(option.id)")

                    if index < languageOptions.count - 1 {
                        NumiInsetDivider(leadingInset: NumiSpacing.s4)
                    }
                }
            }
            .padding(.bottom, NumiSpacing.s4)
        }
    }

    // MARK: - Stats Row

    private func refreshStatisticsDay() {
        statisticsDay = Calendar.current.startOfDay(for: .now)
    }

    private var statistics: LedgerStatistics {
        LedgerStatistics(
            ledger: CurrentLedgerSelectionPolicy.resolve(currentLedgerID: currentLedgerID, from: ledgers),
            transactions: transactions,
            exchangeRateHistory: exchangeRateHistory,
            now: statisticsDay
        )
    }

    @MainActor private func statsRow(_ stats: LedgerStatistics) -> some View {
        let privacy = PrivacyAmountDisplayPolicy(isHidden: isAmountDisplayHidden || privacyAmountDisplayPolicy.isHidden)
        let category = categories.first { $0.id == stats.topExpenseCategoryID }
        return VStack(spacing: NumiSpacing.s2) {
            statsLayout {
                statCard(title: NumiLocalized.string("setting.stat.days"), value: "\(stats.recordDays)")
                statCard(title: NumiLocalized.string("setting.stat.streak"), value: "\(growth?.diary?.current ?? stats.streakDays)")
                    .accessibilityIdentifier("settings.stats.streak")
                statCard(title: NumiLocalized.string("setting.stat.count"), value: "\(stats.recordCount)")
                    .accessibilityIdentifier("settings.stats.count")
            }
            statsLayout {
                statCard(title: NumiLocalized.string("setting.stat.avg.expense"), value: stats.displayedAverageExpense(privacy: privacy))
                statCard(title: NumiLocalized.string("setting.stat.max.expense"), value: category?.localizedDisplayName ?? "—")
            }
            if stats.hasUnavailableHistoricalRate {
                Text(NumiLocalized.string("insight.exchange.rate.unavailable"))
                    .font(NumiFont.footnote)
                    .foregroundStyle(NumiColor.textSecondary)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("settings.stats.missingRate")
            }
        }
    }

    private var statsLayout: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: NumiSpacing.s2))
            : AnyLayout(HStackLayout(spacing: NumiSpacing.s2))
    }

    private func statCard(title: String, value: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(NumiFont.title)
                .foregroundStyle(NumiColor.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Text(title)
                .font(NumiFont.footnote)
                .foregroundStyle(NumiColor.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func settingsSection<Content: View>(
        title: String,
        accessibilityID: String,
        cardAccessibilityID: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        // cardAccessibilityID reserved for future stable selectors
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            Text(title)
                .font(NumiFont.rounded(size: 18, weight: .semibold))
                .foregroundStyle(NumiColor.textSecondary)
                .accessibilityIdentifier(accessibilityID)

            VStack(spacing: 0) {
                content()
            }
            .numiCard()
        }
    }

    private var privacyLockRow: some View {
        HStack(spacing: NumiSpacing.s3) {
            NumiSymbol(systemName: LAContext.numiBiometricSymbol, size: 23)
                .numiIconTile()

            Text(NumiLocalized.string("setting.privacy.lock"))
                .font(NumiFont.rounded(size: 17, weight: .medium))
                .foregroundStyle(NumiColor.textPrimary)

            Spacer(minLength: NumiSpacing.s3)

            Toggle("", isOn: Binding(get: { isLockEnabled }, set: { enabled in
                if enabled { showLockMethodSheet = true }
                else { isLockEnabled = false }
            }))
                .toggleStyle(NumiSwitchStyle(showsLabel: false))
                .tint(NumiColor.accentDeep)
                .accessibilityLabel(NumiLocalized.string("setting.privacy.lock"))
                .accessibilityIdentifier("toggle.privacyLock")
        }
        .padding(.horizontal, NumiSpacing.s4)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NumiColor.surfaceCard)
    }

    private var lockMethodRow: some View {
        Button {
            showLockMethodSheet = true
        } label: {
            HStack(spacing: NumiSpacing.s3) {
                NumiSymbol(systemName: "lock.shield", size: 22)
                    .numiIconTile()

                Text(NumiLocalized.string("setting.unlock.method"))
                    .font(NumiFont.rounded(size: 17, weight: .medium))
                    .foregroundStyle(NumiColor.textPrimary)

                Spacer(minLength: NumiSpacing.s3)

                Text(lockMethodDisplayName)
                    .font(NumiFont.bodySmall)
                    .foregroundStyle(NumiColor.textTertiary)

                NumiSymbol(systemName: "chevron.right", size: 16)
                    .foregroundStyle(NumiColor.textTertiary)
            }
            .padding(.horizontal, NumiSpacing.s4)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(NumiColor.surfaceCard)
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityIdentifier("settings.lockMethod")
    }

    private var lockMethodDisplayName: String {
        switch lockMethod {
        case "biometric":
            return NumiLocalized.string( "setting.lock.biometric")
        case "passcode":
            return NumiLocalized.string( "setting.lock.passcode")
        case "both":
            return NumiLocalized.string( "setting.lock.both")
        default:
            return NumiLocalized.string( "setting.lock.biometric")
        }
    }

    private var changePasscodeRow: some View {
        Button {
            passcodeMode = .change
            showPasscodeSetup = true
        } label: {
            HStack(spacing: NumiSpacing.s3) {
                NumiSymbol(systemName: "key", size: 23)
                    .numiIconTile()

                Text(NumiLocalized.string("setting.change.password"))
                    .font(NumiFont.rounded(size: 17, weight: .medium))
                    .foregroundStyle(NumiColor.textPrimary)

                Spacer(minLength: NumiSpacing.s3)

                NumiSymbol(systemName: "chevron.right", size: 16)
                    .foregroundStyle(NumiColor.textTertiary)
            }
            .padding(.horizontal, NumiSpacing.s4)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(NumiColor.surfaceCard)
        }
        .buttonStyle(NumiPressStyle())
    }

    private var autoBlurRow: some View {
        HStack(spacing: NumiSpacing.s3) {
            NumiSymbol(systemName: "eye.slash", size: 22)
                .numiIconTile()

            Text(NumiLocalized.string("setting.auto.blur"))
                .font(NumiFont.rounded(size: 17, weight: .medium))
                .foregroundStyle(NumiColor.textPrimary)

            Spacer(minLength: NumiSpacing.s3)

            Toggle("", isOn: $isAutoBlurEnabled)
                .toggleStyle(NumiSwitchStyle(showsLabel: false))
                .tint(NumiColor.accentDeep)
                .accessibilityLabel(NumiLocalized.string("setting.auto.blur"))
                .accessibilityIdentifier("toggle.autoBlur")
        }
        .padding(.horizontal, NumiSpacing.s4)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NumiColor.surfaceCard)
    }

    private var hiddenAmountRow: some View {
        HStack(spacing: NumiSpacing.s3) {
            NumiSymbol(systemName: "eye.slash.circle", size: 22)
                .numiIconTile()

            Text(NumiLocalized.string("setting.hide.amounts"))
                .font(NumiFont.rounded(size: 17, weight: .medium))
                .foregroundStyle(NumiColor.textPrimary)

            Spacer(minLength: NumiSpacing.s3)

            Toggle("", isOn: $isAmountDisplayHidden)
                .toggleStyle(NumiSwitchStyle(showsLabel: false))
                .tint(NumiColor.accentDeep)
                .accessibilityLabel(NumiLocalized.string("setting.hide.amounts"))
                .accessibilityIdentifier("toggle.hideAmounts")
        }
        .padding(.horizontal, NumiSpacing.s4)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NumiColor.surfaceCard)
    }

    private var isBiometricAvailable: Bool {
        let context = LAContext()
        var error: NSError?
        return context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
    }

    private func enableLock(_ method: String) {
        lockMethod = method
        isLockEnabled = true
    }

    private var lockMethodSheet: some View {
        NumiOptionSheet(
            title: NumiLocalized.string( "setting.unlock.method"),
            options: [
                NumiOptionItem(
                    id: "biometric",
                    icon: LAContext.numiBiometricSymbol,
                    title: NumiLocalized.string( "setting.lock.biometric"),
                    subtitle: isBiometricAvailable ? NumiLocalized.string( "setting.lock.biometric.desc") : NumiLocalized.string( "setting.lock.biometric.unavailable"),
                    isDisabled: !isBiometricAvailable
                ),
                NumiOptionItem(
                    id: "passcode",
                    icon: "key.fill",
                    title: NumiLocalized.string( "setting.lock.passcode"),
                    subtitle: NumiLocalized.string( "setting.lock.passcode.desc")
                ),
                NumiOptionItem(
                    id: "both",
                    icon: "lock.fill",
                    title: NumiLocalized.string( "setting.lock.both"),
                    subtitle: isBiometricAvailable ? NumiLocalized.string( "setting.lock.both.desc") : NumiLocalized.string( "setting.lock.biometric.unavailable"),
                    isDisabled: !isBiometricAvailable
                )
            ],
            selectedID: lockMethod,
            onSelect: { option in
                // A dismissed setup must preserve the previously working method.
                if (option.id == "passcode" || option.id == "both") && storedPasscode.isEmpty {
                    pendingLockMethod = option.id
                } else {
                    enableLock(option.id)
                }
                showLockMethodSheet = false
            },
            onDismiss: {
                showLockMethodSheet = false
            }
        )
    }

    private func authenticateUser(completion: @escaping (Bool) -> Void) {
        let context = LAContext()
        var error: NSError?

        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) {
            let reason = NumiLocalized.string( "security.verify.to.enable")
            context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) { success, _ in
                DispatchQueue.main.async {
                    completion(success)
                }
            }
        } else if context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) {
            let reason = NumiLocalized.string( "security.verify.to.enable")
            context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, _ in
                DispatchQueue.main.async {
                    completion(success)
                }
            }
        } else {
            DispatchQueue.main.async {
                completion(true)
            }
        }
    }

    private func settingsRow(_ title: String, icon: String, trailingText: String? = nil) -> some View {
        HStack(spacing: NumiSpacing.s3) {
            NumiSymbol(systemName: icon, size: 28)
                .numiIconTile()

            Text(title)
                .font(NumiFont.rounded(size: 17, weight: .medium))
                .foregroundStyle(NumiColor.textPrimary)

            Spacer(minLength: NumiSpacing.s3)

            if let trailingText {
                Text(trailingText)
                    .font(NumiFont.footnote)
                    .foregroundStyle(NumiColor.textTertiary)
            }

            NumiSymbol(systemName: "chevron.right", size: 16)
                .foregroundStyle(NumiColor.textTertiary)
        }
        .padding(.horizontal, NumiSpacing.s4)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NumiColor.surfaceCard)
    }

    private func reminderPreferenceRow(
        title: String,
        description: String,
        icon: String,
        selection: Binding<Int>,
        accessibilityID: String,
        showsDivider: Bool
    ) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: NumiSpacing.s3) {
                NumiSymbol(systemName: icon, size: 28)
                    .numiIconTile()

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(NumiFont.rounded(size: 17, weight: .medium))
                        .foregroundStyle(NumiColor.textPrimary)

                    Text(description)
                        .font(NumiFont.footnote)
                        .foregroundStyle(NumiColor.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: NumiSpacing.s2)

                Menu {
                    ForEach(ReminderLeadTime.supportedDays, id: \.self) { days in
                        Button {
                            selection.wrappedValue = days
                        } label: {
                            if selection.wrappedValue == days {
                                Label(reminderLeadTimeText(days), picnicSymbol: "checkmark")
                            } else {
                                Text(reminderLeadTimeText(days))
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(reminderLeadTimeText(selection.wrappedValue))
                            .font(NumiFont.rounded(size: 13, weight: .bold))
                        NumiSymbol(systemName: "chevron.up.chevron.down", size: 15)
                    }
                    .foregroundStyle(NumiColor.accentDeep)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .frame(minHeight: 44)
                    .background(NumiPaper(fill: NumiColor.iconBackground))
                }
                .accessibilityIdentifier(accessibilityID)
                .accessibilityLabel(title)
                .accessibilityValue(reminderLeadTimeText(selection.wrappedValue))
            }
            .padding(.horizontal, NumiSpacing.s4)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(NumiColor.surfaceCard)

            if showsDivider {
                NumiInsetDivider(leadingInset: NumiSpacing.s4 + 36 + NumiSpacing.s3)
            }
        }
    }

    private func reminderLeadTimeText(_ days: Int) -> String {
        let key = ReminderLeadTime.displayLocalizationKey(for: days)
        return days == 0 || days == 1 ? NumiLocalized.string(key) : NumiLocalized.string(key, days)
    }

    // MARK: - AI Config Helpers

    private var currentProviderDisplayName: String {
        Self.providerDisplayName(for: aiProvider)
    }

    // MARK: - AI Config Sheet

    private var aiConfigSheet: some View {
        VStack(spacing: 0) {
            // Toolbar
            HStack {
                Button {
                    showAIKeySheet = false
                } label: {
                    Text(NumiLocalized.string("common.cancel"))
                        .font(NumiFont.body)
                        .foregroundStyle(NumiColor.toolbarIcon)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(NumiPressStyle())

                .accessibilityIdentifier("settings.ai.cancel")
                Spacer()

                Text(NumiLocalized.string("setting.ai.config"))
                    .numiSectionHeading()
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)

                Spacer()

                Button {
                    // 保存到持久化
                    aiProvider = editingProvider
                    claudeAPIKey = editingClaudeKey
                    qwenAPIKey = editingQwenKey
                    deepseekAPIKey = editingDeepseekKey
                    // 同步到 App Group UserDefaults（供 Intents 扩展读取）
                    if let defaults = UserDefaults(suiteName: "group.com.numi.shared") {
                        defaults.set(editingProvider, forKey: "app.ai.provider")
                        defaults.set(editingClaudeKey, forKey: "app.ai.claudeAPIKey")
                        defaults.set(editingQwenKey, forKey: "app.ai.qwenAPIKey")
                        defaults.set(editingDeepseekKey, forKey: "app.ai.deepseekAPIKey")
                    }
                    showAIKeySheet = false
                } label: {
                    Text(NumiLocalized.string("common.save"))
                        .font(NumiFont.bodyStrong)
                        .foregroundStyle(NumiColor.accentDeep)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(NumiPressStyle())
            }
            .padding(.horizontal, NumiSpacing.s4)
            .padding(.vertical, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: NumiSpacing.s4) {
                    // Provider picker - TabView
                    VStack(alignment: .leading, spacing: NumiSpacing.s2) {
                        Text(NumiLocalized.string("setting.ai.select.provider"))
                            .font(NumiFont.bodySmall)
                            .foregroundStyle(NumiColor.textSecondary)

                        NumiTabs(selection: $editingProvider, values: ["claude", "qwen", "deepseek"], prefix: "provider.") {
                            NumiLocalized.string("setting.ai.provider." + $0)
                        }.accessibilityElement(children: .contain)
                    }

                    // API Key input
                    VStack(alignment: .leading, spacing: NumiSpacing.s2) {
                        Text(NumiLocalized.string("setting.ai.api.key"))
                            .font(NumiFont.bodySmall)
                            .foregroundStyle(NumiColor.textSecondary)

                        SecureField(NumiLocalized.string("setting.ai.enter.key", editingProviderDisplayName), text: editingAPIKeyBinding)
                            .textFieldStyle(NumiTextFieldStyle())
                    }

                    // Test button
                    Button {
                        let provider = editingProvider
                        let key = currentEditingKey
                        isTestingKey = true
                        testResult = nil
                        Task {
                            let result = await testAPIKey(key, provider: provider)
                            isTestingKey = false
                            if editingProvider == provider, currentEditingKey == key { testResult = result }
                        }
                    } label: {
                        HStack(spacing: NumiSpacing.s2) {
                            if isTestingKey {
                                ProgressView()
                                    .scaleEffect(0.8)
                            } else {
                                PicnicIcon(name: "sticker21", size: 22)
                            }
                            Text(isTestingKey ? NumiLocalized.string( "testing") : NumiLocalized.string( "setting.ai.test.connection"))
                                .font(NumiFont.bodySmall)
                        }
                    }
                    .buttonStyle(NumiActionStyle())
                    .accessibilityIdentifier("settings.ai.test")
                    .disabled(isTestingKey || currentEditingKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .onChange(of: editingProvider) { testResult = nil }
                    .onChange(of: currentEditingKey) { testResult = nil }

                    // Test result
                    if let testResult {
                        HStack(spacing: NumiSpacing.s2) {
                            NumiSymbol(systemName: testResult.isSuccess ? "checkmark.circle.fill" : "xmark.circle.fill", size: 21)
                                .foregroundStyle(testResult.isSuccess ? NumiColor.positiveText : NumiColor.negativeText)
                            Text(testResult.isSuccess ? NumiLocalized.string("setting.ai.test.success") : testResult.message)
                                .font(NumiFont.footnote)
                                .foregroundStyle(testResult.isSuccess ? NumiColor.positiveText : NumiColor.negativeText)
                        }
                        .transition(.opacity)
                    }

                    // Description
                    Text(NumiLocalized.string("setting.ai.api.key.desc"))
                        .font(NumiFont.footnote)
                        .foregroundStyle(NumiColor.textTertiary)

                    // Provider info
                    VStack(alignment: .leading, spacing: NumiSpacing.s1) {
                        Text(NumiLocalized.string("setting.ai.providers.title"))
                            .font(NumiFont.footnote)
                            .foregroundStyle(NumiColor.textSecondary)
                        Text(NumiLocalized.string("setting.ai.providers.detail"))
                            .font(NumiFont.caption)
                            .foregroundStyle(NumiColor.textTertiary)
                    }
                }
                .padding(.horizontal, NumiSpacing.s4)
                .padding(.bottom, NumiSpacing.s6)
            }
        }
        .background(NumiColor.surfacePage)
    }

    private var editingProviderDisplayName: String {
        Self.providerDisplayName(for: editingProvider)
    }

    private var editingAPIKeyBinding: Binding<String> {
        switch editingProvider {
        case "claude": return $editingClaudeKey
        case "qwen": return $editingQwenKey
        case "deepseek": return $editingDeepseekKey
        default: return $editingClaudeKey
        }
    }

    private var currentEditingKey: String {
        switch editingProvider {
        case "claude": return editingClaudeKey
        case "qwen": return editingQwenKey
        case "deepseek": return editingDeepseekKey
        default: return ""
        }
    }

    private func testAPIKey(_ input: String, provider: String) async -> TestResult {
        let key = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return .failure(.emptyKey) }

        switch provider {
        case "claude":
            return await testClaude(key: key)
        case "qwen":
            return await testQwen(key: key)
        case "deepseek":
            return await testDeepSeek(key: key)
        default:
            return .failure(.unknownProvider)
        }
    }

    private func testClaude(key: String) async -> TestResult {
        guard let url = URL(string: "https://api.anthropic.com/v1/messages") else {
            return .failure(.invalidURL)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.timeoutInterval = 10
        let body: [String: Any] = [
            "model": "claude-haiku-4-5-20251001",
            "max_tokens": 16,
            "messages": [["role": "user", "content": "hi"]]
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        return await executeTest(request: request)
    }

    private func testQwen(key: String) async -> TestResult {
        guard let url = URL(string: "https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions") else {
            return .failure(.invalidURL)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 10
        let body: [String: Any] = [
            "model": "qwen-turbo",
            "max_tokens": 16,
            "messages": [["role": "user", "content": "hi"]]
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        return await executeTest(request: request)
    }

    private func testDeepSeek(key: String) async -> TestResult {
        guard let url = URL(string: "https://api.deepseek.com/chat/completions") else {
            return .failure(.invalidURL)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 10
        let body: [String: Any] = [
            "model": "deepseek-chat",
            "max_tokens": 16,
            "messages": [["role": "user", "content": "hi"]]
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        return await executeTest(request: request)
    }

    private func executeTest(request: URLRequest) async -> TestResult {
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                return .failure(.invalidURL)
            }
            if httpResponse.statusCode == 200 {
                return .success
            } else if httpResponse.statusCode == 401 {
                return .failure(.unauthorized)
            } else {
                return .failure(.httpStatus(httpResponse.statusCode))
            }
        } catch {
            return .failure(.transport)
        }
    }
}

struct LargeTitleNavigationChrome: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        content.navigationBarTitleDisplayMode(.large)
        #else
        content
        #endif
    }
}
