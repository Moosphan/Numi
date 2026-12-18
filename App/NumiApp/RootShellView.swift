import SwiftUI
import WidgetKit
import Foundation
import LocalAuthentication
import NumiCore
import NumiPersistence
import NumiAppUI

struct RootShellView: View {
    private struct InitialStore {
        let store: SwiftDataBookkeepingStore
        let initializationError: String?
    }

    @MainActor private static let storeBootstrap = PersistentStoreBootstrap<InitialStore> {
        let requestedCloudSyncEnabled = UserDefaults.standard.bool(forKey: "app.sync.icloudEnabled")
        let activeMode = CloudSyncStorePolicy.storageMode(
            isCloudSyncEnabled: CloudSyncSharedPreference.isCloudSyncEnabled
        )
        let sharedMode = CloudSyncStoreTransitionPolicy.sharedStorageMode(
            activeMode: activeMode,
            requestedCloudSyncEnabled: requestedCloudSyncEnabled,
            appliesRequestedMode: true
        )
        CloudSyncSharedPreference.setCloudSyncEnabled(sharedMode == .cloudKit)

        do {
            let store = try makeStore()
            try store.seedDefaultsIfNeeded()
            try seedDemoDataIfNeeded(store: store)
            UserDefaults.standard.set(false, forKey: "app.sync.icloudMigrationNeedsRelaunch")
            return InitialStore(store: store, initializationError: nil)
        } catch {
            return InitialStore(
                store: makeFallbackStore(),
                initializationError: error.localizedDescription
            )
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("app.privacy.lockEnabled") private var isLockEnabled = false
    @AppStorage("app.privacy.autoBlur") private var isAutoBlurEnabled = false
    @AppStorage("app.privacy.hideAmounts") private var isAmountDisplayHidden = false
    @AppStorage("app.subscription.requiresConfirmation") private var requiresSubscriptionConfirmation = false
    @AppStorage(PlanReminderPreferences.installmentDays, store: PlanReminderPreferences.store) private var installmentReminderDaysBefore = 1
    @AppStorage(PlanReminderPreferences.subscriptionDays, store: PlanReminderPreferences.store) private var subscriptionReminderDaysBefore = 1
    @AppStorage(PlanReminderPreferences.minute, store: PlanReminderPreferences.store) private var reminderMinute = 540
    @AppStorage(PlanReminderPreferences.details, store: PlanReminderPreferences.store) private var reminderDetails = false
    @AppStorage("app.currency.default") private var defaultCurrencyCode = "CNY"
    @AppStorage("app.currentLedgerID") private var currentLedgerIDString: String = ""
    @AppStorage("app.ai.privacy.acknowledgedProvider") private var acknowledgedAIPrivacyProviderID = ""
    @AppStorage(NumiAppLanguage.pendingToastDefaultsKey) private var pendingLanguageToastCode: String = ""
    @StateObject private var rateService = ExchangeRateService.shared
    @ObservedObject private var membership = MembershipController.shared
    @ObservedObject private var themeController = NumiThemeController.shared

    enum Tab: String, CaseIterable {
        case transactions
        case insights
        case plans
        case settings

        var title: String {
            switch self {
            case .transactions: NumiLocalized.string( "tab.transactions")
            case .insights: NumiLocalized.string( "tab.insights")
            case .plans: NumiLocalized.string( "tab.plans")
            case .settings: NumiLocalized.string( "tab.settings")
            }
        }

        var systemImage: String {
            switch self {
            case .transactions: "list.bullet.rectangle"
            case .insights: "chart.bar"
            case .plans: "calendar.badge.clock"
            case .settings: "person.crop.circle"
            }
        }
    }

    @State private var selectedTab: Tab = .transactions
    @AppStorage("widget.showAmounts") private var showWidgetAmounts = false
    @State private var widgetRoute: WidgetDestination?
    @State private var searchStart = TransactionSearchFilter()
    @State private var openUpcoming = false
    @State private var planEntryID = UUID()
    @ObservedObject private var reminderInbox = ReminderNotificationInbox.shared
    @Environment(\.scenePhase) private var scenePhase
    @State private var reminderNavigation = ReminderNavigation.idle
    @State private var showingBackup = false
    @State private var planTarget: PlanReminderID?
    @State private var ledgerSwitch: (target: PlanReminderID, ledger: Ledger)?
    @State private var confirmPlanSwitch = false
    @State private var planUnavailable = false
    @State private var planArchived = false
    @State private var openTemplates = false
    @State private var isAddingRecord = false
    @State private var sharedReceipt: ReceiptCapture?
    @State private var entryDraft: TransactionDraft?
    @State private var homeScrollRequest = 0
    @State private var lastHomeTap: Date?
    @AppStorage(NumiCompanion.enabledKey) private var companionEnabled = true
    @State private var growth = GrowthCoordinator()
    @AppStorage("growth.widget") private var growthWidget = false
    @State private var savedMoment = LedgerMoment.saved
    @State private var justSaved: NumiCore.Transaction?
    @State private var batchPresented = false
    @State private var homeActionHeight: CGFloat = 0
    @State private var undoableSave: NumiCore.Transaction?
    @State private var afterAddRecordDismissal: (() -> Void)?
    @StateObject private var store: SwiftDataBookkeepingStore
    @State private var initializationError: String?
    @State private var lastDeletedTransactionID: UUID?
    @State private var lastBatchCategoryChanges: [BatchTransactionCategoryChange] = []
    @State private var recordRoute: RecordRoute?
    @State private var isTransactionSearchPresented = false
    @State private var shareSheetPayload: ShareSheetPayload?
    @State private var selectedHomePeriod: HomePeriod = .month
    @State private var homeAnchorDate = Date()
    @State private var isLocked = false
    @State private var isBlurred = false
    @State private var backgroundTime: Date?
    @State private var lockTimer: Timer?
    @State private var aiRecordToast: NumiToastMessage?
    @State private var pendingAIRequest: AIRecordRequest?
    @State private var aiComposerSeed: String?
    @State private var pendingAIInput: String?
    @State private var isAIPrivacyDisclosurePresented = false
    private struct AIReview: Identifiable {
        let id = UUID()
        let context: AIRecordContext
        let draft: TransactionDraft
    }

    @State private var aiRecordDraft: AIReview?
    @State private var membershipPaywallContext: MembershipPaywallContext?
    @State private var isAIQuickRecordConfigurationPresented = false
    @State private var aiRecordTask: Task<Void, Never>?
    @State private var activeAIInput: String?
    private var isAIRecordParsing: Bool { aiRecordTask != nil }
    @State private var failedAIQuickRecordPrompt: String?
    @State private var aiQuickRecordFailureMessage = ""
    @State private var isAIQuickRecordFailurePresented = false
    @State private var insightsDimension: InsightsTimeDimension = .month
    @State private var insightsAnchorDate = Date()
    @State private var insightsCustomRange: InsightsCustomRange?
    @State private var insightsAccountID: UUID?
    @State private var selectedCategoryID: UUID?
    @State private var selectedCategoryType: String = "expense"
    @State private var isBottomAccessoryHiddenByPage = false
    @State private var bottomAccessoryMeasuredHeight: CGFloat = 0
    @State private var bottomAccessoryHiddenProgress: CGFloat = 0
    @StateObject private var bottomAccessoryController = NumiBottomAccessoryController()
    @State private var isManagingLedgers = false

    @MainActor static func receiptShortcut() throws -> ReceiptBookingService {
        let initial = storeBootstrap.store()
        guard initial.initializationError == nil else { throw ReceiptBookingService.Failure.changed }
        return ReceiptBookingService(store: initial.store, selection: {
            guard !UserDefaults.standard.bool(forKey: "app.sync.icloudMigrationNeedsRelaunch") else { return nil }
            return UserDefaults.standard.string(forKey: "app.currentLedgerID").flatMap(UUID.init(uuidString:))
        }, locked: { UserDefaults.standard.bool(forKey: "app.privacy.lockEnabled") })
    }

    @MainActor static func shortcutService() -> TransactionService {
        let initial = storeBootstrap.store()
        return TransactionService(
            store: initial.initializationError == nil ? initial.store : nil,
            storageMode: CloudSyncStorePolicy.storageMode(isCloudSyncEnabled: CloudSyncSharedPreference.isCloudSyncEnabled)
        ) {
            UserDefaults.standard.string(forKey: "app.currentLedgerID").flatMap(UUID.init(uuidString:))
        }
    }

    init() {
        let initialStore = Self.storeBootstrap.store()
        _store = StateObject(wrappedValue: initialStore.store)
        _initializationError = State(initialValue: initialStore.initializationError)
        // Protect the first frame for regular launches as well as notification routes.
        _isLocked = State(initialValue: UserDefaults.standard.bool(forKey: "app.privacy.lockEnabled"))

        // 注入 CloudKit 同步闭包
        iCloudSyncService.shared.onPerformSync = {
            do {
                let cloudStore = try SwiftDataBookkeepingStore(enableCloudSync: true)
                _ = cloudStore.categories
                _ = cloudStore.accounts
                // SwiftData/CloudKit performs import and export asynchronously.
                // Initialising the same container only proves that the request was
                // scheduled. The app may later observe CloudKit activity, but that
                // global event stream is not a receipt for this specific request.
                return .scheduled
            } catch {
                return .failed
            }
        }
    }

    private var pagesWithNavigation: some View {
        ZStack(alignment: .bottom) {
            // A navigation stack can expose its descendants to VoiceOver through a visual cover.
            if isLocked {
                NumiColor.surfacePage.ignoresSafeArea()
            } else if let initializationError {
                VStack(spacing: NumiSpacing.s3) {
                    PicnicIcon(name: "alert", size: 36)
                        .foregroundStyle(NumiColor.negativeText)
                    Text(NumiLocalized.string("error.data.init.failed"))
                        .font(NumiFont.bodyStrong)
                        .foregroundStyle(NumiColor.textPrimary)
                    Text(initializationError)
                        .font(NumiFont.bodySmall)
                        .foregroundStyle(NumiColor.textTertiary)
                        .multilineTextAlignment(.center)
                }
                .padding(NumiSpacing.s6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(NumiColor.surfacePage)
            } else {
                currentPage
                    .numiGrowth(growth, ledgerID: currentLedger?.id, revision: store.changeRevision, load: {
                        guard let ledger = currentLedger else { throw CocoaError(.fileReadUnknown) }
                        let rows = try await store.transactionHistory(for: ledger.id)
                        return GrowthInput(ledger: ledger, rows: rows, rates: rateService.history,
                                           budgets: store.budgetSettings, subscriptions: store.subscriptions,
                                           plans: store.installmentPlans, periods: store.installmentPeriods,
                                           categories: store.categories)
                    }, refreshWidget: { if growthWidget { refreshWidget() } })
                    .transition(reduceMotion ? .identity : .opacity.combined(with: .scale(scale: 0.985)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .environment(
                        \.privacyAmountDisplayPolicy,
                        PrivacyAmountDisplayPolicy(isHidden: isAmountDisplayHidden)
                    )
            }
        }
        .allowsHitTesting(!isBlurred && !isLocked && !isAIRecordParsing)
        .accessibilityHidden(isBlurred || isLocked || isAIRecordParsing)
        .environmentObject(bottomAccessoryController)
        .onReceive(bottomAccessoryController.$isHidden) { isHidden in
            isBottomAccessoryHiddenByPage = isHidden
        }
        .onAppear {
            bottomAccessoryHiddenProgress = bottomAccessoryShouldBeHidden ? 1 : 0
            consumePendingLanguageToastIfNeeded()
            CloudSyncSharedPreference.setCurrentLedgerID(currentLedger?.id)
        }
        .sensoryFeedback(.success, trigger: undoableSave?.id) { _, id in id != nil && !reduceMotion }
        .onChange(of: isAddingRecord) { _, adding in
            if adding { undoableSave = nil }
        }
        .onChange(of: selectedTab) { _, _ in undoableSave = nil }
        .onChange(of: currentLedgerIDString) { _, newValue in
            undoableSave = nil
            CloudSyncSharedPreference.setCurrentLedgerID(UUID(uuidString: newValue))
        }
        .onChange(of: isBottomAccessoryHiddenByPage) { _, _ in
            animateBottomAccessoryVisibility()
        }
        .onChange(of: showsBottomActionAccessory) { _, _ in
            animateBottomAccessoryVisibility()
        }
        .overlay {
            GeometryReader { proxy in
                if !isAddingRecord && !isBlurred && !isLocked && !batchPresented {
                    let inset = proxy.safeAreaInsets.bottom
                    VStack(spacing: 0) {
                        bottomNavigationBar
                        // Keep the home-indicator backdrop outside the interactive tab rail.
                        NumiColor.surfacePage.frame(height: inset).accessibilityHidden(true)
                    }
                    .offset(y: inset + bottomAccessoryHiddenProgress *
                        bottomAccessoryHiddenDistance(bottomSafeAreaInset: inset))
                    .allowsHitTesting(!bottomAccessoryShouldBeHidden && bottomAccessoryHiddenProgress < 0.5)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .transition(reduceMotion ? .identity : .opacity)
                }
            }
            .animation(NumiMotion.feedback(reduce: reduceMotion), value: isAddingRecord)
        }
        .overlay {
            if isBlurred || isLocked {
                blurOverlay
                    .transition(.asymmetric(insertion: .identity, removal: reduceMotion ? .identity : .opacity))
            }
        }
        .overlay {
            if isAIRecordParsing {
                NumiProgressPanel(NumiLocalized.string("ai.quickRecord.loading"), cancelID: "action.cancelAIRecord") {
                    cancelAIRecord(resumeEditing: true)
                }
                .transition(.opacity)
            }
        }
        .animation(NumiMotion.feedback(reduce: reduceMotion), value: isAIRecordParsing)
        .tint(NumiColor.accentDeep)
        .task {
            await membership.start()
            do {
                try store.processDueSubscriptions(globalConfirmation: requiresSubscriptionConfirmation)
                try store.processRecurringRules()
            } catch {
                initializationError = error.localizedDescription
            }
            checkAutomaticBackup()
            BackupReminderCenter.shared.refresh()
            refreshPlanReminders(force: true)
        }
    }

    private var reminderRevision: String {
        "\(store.changeRevision)-\(installmentReminderDaysBefore)-\(subscriptionReminderDaysBefore)-\(reminderMinute)-\(reminderDetails)-\(isLockEnabled)-\(isAmountDisplayHidden)"
    }

    private func refreshPlanReminders(force: Bool = false) {
        guard initializationError == nil, let data = try? store.reminderPlans() else {
            PlanReminderCenter.shared.plansUnavailable(protectPreviews: isLockEnabled || isAmountDisplayHidden || !reminderDetails)
            return
        }
        if let dates = try? store.creditReminders() { CreditReminders.refresh(dates) }
        if let loans = try? store.loanReminders() { CreditReminders.refreshLoans(loans) }
        PlanReminderCenter.shared.refresh(subscriptions: data.subscriptions, plans: data.plans, periods: data.periods,
                                          ledgers: store.ledgers, locked: isLockEnabled,
                                          hideAmounts: isAmountDisplayHidden, force: force)
    }

    private var pagesWithLifecycle: some View {
        pagesWithNavigation
        #if DEBUG
        .task {
            let env = ProcessInfo.processInfo.environment
            if let storeID = env["NUMI_UI_TEST_STORE_ID"], !storeID.isEmpty,
               env["NUMI_UI_TEST_RECEIPT"] == "1", let ledger = currentLedger {
                let service = ReceiptBookingService(store: store, selection: { ledger.id }, locked: { isLocked })
                let scan = ReceiptScan(lines: ["Garden Cafe", "TOTAL 18.50", "Cash"], confident: false,
                                       fingerprint: Data(storeID.utf8))
                _ = try? await service.process(scan, session: service.session()) { _,_,_ in throw CancellationError() }
            }
        }
        #endif
        .onReceive(NotificationCenter.default.publisher(for: .numiReceiptReady)) { _ in offerSharedReceipt() }
        .onChange(of: reminderRevision) { _, _ in refreshPlanReminders() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            refreshWidget()
            BackupReminderCenter.shared.refresh()
            refreshPlanReminders(force: true)
        }
        .onChange(of: isLocked || isBlurred) { _, shielded in
            if !shielded {
                finishWidgetRoute()
                finishReminderTap()
                finishAIInput()
                offerSharedReceipt()
                checkAutomaticBackup()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in refreshWidget() }
        .onChange(of: rateService.history) { _, _ in refreshWidget() }
        .onChange(of: widgetRevision, initial: true) { _, _ in refreshWidget() }
        .onReceive(NotificationCenter.default.publisher(for: .init("NumiIncomingURL"))) { notification in
            if let url = notification.object as? URL {
                handleIncomingURL(url)
            }
        }
        .onPreferenceChange(HomeActionHeight.self) { height in
            homeActionHeight = height
        }
        .onChange(of: undoableSave?.id) { _, savedID in
            guard let savedID else { return }
            // The five-second window keeps running while a full-screen editor is covering the toast.
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                guard undoableSave?.id == savedID else { return }
                withAnimation(NumiMotion.feedback(reduce: reduceMotion)) { undoableSave = nil }
            }
        }
        .overlay(alignment: .bottom) {
            if let saved = undoableSave, !batchPresented, !isLocked, !isBlurred, !isAddingRecord, aiRecordToast == nil {
                saveConfirmation(saved)
            }
        }
        .overlay {
            NumiToastOverlay(message: $aiRecordToast, bottomInset: 140)
                .opacity(isLocked || isBlurred ? 0 : 1)
                .accessibilityHidden(isLocked || isBlurred)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            backgroundTime = Date()
            cancelAIRecord(resumeEditing: !isLockEnabled)
            if isAutoBlurEnabled { isBlurred = true }
            // Start timer to check if we should lock after 2 minutes
            lockTimer?.invalidate()
            lockTimer = Timer.scheduledTimer(withTimeInterval: 120, repeats: false) { _ in
                if isLockEnabled {
                    DispatchQueue.main.async {
                        withAnimation(NumiMotion.panel(reduce: reduceMotion)) {
                            isLocked = true
                        }
                    }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            lockTimer?.invalidate()
            lockTimer = nil
            store.refreshFromExternalChanges()

            do {
                try store.processDueSubscriptions(globalConfirmation: requiresSubscriptionConfirmation)
                try store.processRecurringRules()
            } catch {
                initializationError = error.localizedDescription
            }

            refreshPlanReminders(force: true)
            BackupReminderCenter.shared.refresh()

            let shouldLock: Bool
            if let backgroundTime {
                shouldLock = Date().timeIntervalSince(backgroundTime) >= 120
            } else {
                shouldLock = false
            }

            if isLockEnabled && shouldLock {
                isLocked = true
            } else {
                withAnimation(NumiMotion.panel(reduce: reduceMotion)) {
                    isBlurred = false
                }
            }
            #if DEBUG
            let env = ProcessInfo.processInfo.environment
            if backgroundTime != nil, let storeID = env["NUMI_UI_TEST_STORE_ID"], !storeID.isEmpty,
               let identifier = env["NUMI_UI_TEST_RESUME_PLAN_TAP"] {
                reminderInbox.receive(identifier)
            }
            #endif
            backgroundTime = nil
            finishAIInput()
            checkAutomaticBackup()
        }
    }

    private var pagesWithEntry: some View {
        pagesWithLifecycle
        .numiSheet(isPresented: $isAddingRecord, onDismiss: {
            entryDraft = nil
            sharedReceipt = nil
            aiComposerSeed = nil
            if let justSaved {
                withAnimation(NumiMotion.feedback(reduce: reduceMotion)) { undoableSave = justSaved }
                self.justSaved = nil
            }
            openTemplates = false
            let continuation = afterAddRecordDismissal
            afterAddRecordDismissal = nil
            continuation?()
            if continuation == nil { offerSharedReceipt() }
        }) {
            AddRecordFlowView(
                categories: store.categories,
                accounts: store.accounts,
                currencyOptions: currencyOptions,
                ledgerID: currentLedger?.id,
                receiptLedger: currentLedger, sharedReceipt: sharedReceipt,
                onSplit: { split in
                    guard let row = split.rows.first, row.ledgerID == currentLedger?.id else {
                        throw SwiftDataBookkeepingStoreError.ledgerNotFound
                    }
                    justSaved = try store.createSplit(split)
                    savedMoment = .saved
                    if row.occurredAt < calendar.startOfDay(for: Date()) { growth.send(.backdated) }
                    alignHomeAnchorDate(to: row.occurredAt)
                },
                openTemplates: openTemplates,
                historyRevision: store.changeRevision,
                loadHistory: { [ledgerID = currentLedger?.id] in
                    guard let ledgerID else { return [] }
                    return try await store.transactionHistory(for: ledgerID)
                },
                initialDraft: entryDraft,
                onAIQuickRecord: { prompt in
                    failedAIQuickRecordPrompt = nil
                    beginAIQuickRecord(text: prompt, dismissingAddRecord: true)
                },
                initialAIQuickRecordPrompt: aiComposerSeed,
                opensAIQuickRecordOnAppear: aiComposerSeed != nil
            ) { type, money, category, account, targetAccount, occurredAt, note in
                guard let accountID = account?.id ?? store.accounts.first?.id,
                      let ledgerID = currentLedger?.id else { return false }
                let targetAccountID = type == .transfer ? targetAccount?.id : nil
                do {
                    justSaved = try store.createTransaction(
                        type: type,
                        amount: money,
                        categoryID: type == .transfer ? nil : category?.id,
                        accountID: accountID,
                        targetAccountID: targetAccountID,
                        ledgerID: ledgerID,
                        note: note,
                        occurredAt: occurredAt,
                        convertedAmountAtRecord: convertedAmountCapturedAtRecord(for: money, occurredAt: occurredAt)
                    )
                    let now = Date()
                    if companionEnabled, let saved = justSaved,
                       let start = calendar.date(byAdding: .day, value: -7, to: calendar.startOfDay(for: now)) {
                        let rows = store.visibleTransactions(for: ledgerID, in: DateInterval(start: start, end: now))
                        savedMoment = LedgerMoment.afterSaving(saved, rows: rows, now: now, calendar: calendar,
                                                              quietDays: growth.quietDays(for: ledgerID))
                    } else { savedMoment = .saved }
                    if occurredAt < calendar.startOfDay(for: now) { growth.send(.backdated) }
                    alignHomeAnchorDate(to: occurredAt)
                    return true
                } catch {
                    showToast(NumiLocalized.string("error.record.save.failed"), isError: true)
                    return false
                }
            }
            .accessibilityIdentifier("sheet.addRecord")
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .numiSheet(item: $aiRecordDraft) { review in
            AddRecordFlowView(
                categories: review.context.categories,
                accounts: review.context.accounts,
                currencyOptions: currencyOptions,
                initialDraft: review.draft,
                reviewMessage: review.context.ledger.localizedDisplayName + " · " + NumiLocalized.string("ai.review.title")
            ) { type, money, category, account, targetAccount, occurredAt, note in
                saveAIRecordDraft(
                    context: review.context,
                    type: type,
                    money: money,
                    category: category,
                    account: account,
                    targetAccount: targetAccount,
                    occurredAt: occurredAt,
                    note: note
                )
            }
            .accessibilityIdentifier("sheet.aiRecordReview")
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }

    var body: some View {
        presentedPages
            .onChange(of: reminderInbox.pending, initial: true) { _, _ in
                if let target = reminderInbox.take() { receiveReminderTap(target) }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { finishReminderTap(); offerSharedReceipt() }
            }
            .overlay(alignment: .bottom) { deferredReminderBanner }
            .numiSheet(isPresented: $showingBackup) {
                NavigationStack {
                    BackupView(exportSnapshot: exportLedgerSnapshot, importSnapshot: importLedgerSnapshot)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button { showingBackup = false } label: {
                                    PicnicIcon(name: "close", size: 20).frame(width: 44, height: 44)
                                }
                                .accessibilityLabel(NumiLocalized.string("common.close"))
                                .accessibilityIdentifier("backup.route.close")
                            }
                        }
                }
                .presentationDragIndicator(.visible)
            }
            .numiPrompt(NumiLocalized.string("plan.route.missing"), isPresented: $planUnavailable,
                        message: NumiLocalized.string("plan.route.unavailable"), icon: "sticker20")
            .numiPrompt(NumiLocalized.string("ledger.archivedPlan"), isPresented: $planArchived,
                        confirm: NumiLocalized.string("ledger.title"), icon: "sticker17") {
                isManagingLedgers = true
            }
            .numiPrompt(NumiLocalized.string("plan.route.switch"), isPresented: $confirmPlanSwitch,
                        message: NumiLocalized.string("plan.route.owner", ledgerSwitch?.ledger.localizedDisplayName ?? ""),
                        confirm: NumiLocalized.string("plan.route.view"), icon: "sticker20",
                        identifier: "reminder.confirmLedger", onCancel: { ledgerSwitch = nil }) {
                guard let choice = ledgerSwitch else { return }
                ledgerSwitch = nil
                openReminder(choice.target, confirmedLedgerID: choice.ledger.id)
            }
            .numiMerchantIcons()
            .numiCredit(revision: store.changeRevision, load: { id in
                BookkeepingSnapshot(accounts: store.accounts, transactions: try store.creditRecords(id),
                                    installmentPlans: store.installmentPlans, installmentPeriods: store.installmentPeriods)
            }, configure: { try store.configureCredit(id: $0, terms: $1) }, pay: { card, source, amount in
                guard let ledger = currentLedger else { throw SwiftDataBookkeepingStoreError.ledgerNotFound }
                try store.repayCredit(cardID: card, from: source, amount: amount, ledgerID: ledger.id,
                                      note: NumiLocalized.string("credit.payment"))
            })
            .environment(\.numiPrivacyShielded, isBlurred || isLocked)
            .environment(\.numiAppLocked, isLocked)
            .environment(\.privacyAmountDisplayPolicy, PrivacyAmountDisplayPolicy(isHidden: isAmountDisplayHidden))
    }

    private var presentedPages: some View {
        pagesWithEntry
        .numiSheet(item: $recordRoute) { route in
            RecordPanel(route: route, store: store, history: rateService.history, saveEdit: saveEdit)
        }
        .sheet(item: $shareSheetPayload) { payload in
            NumiShareSheet(items: [payload.text])
        }
        .fullScreenCover(isPresented: $isTransactionSearchPresented, onDismiss: finishWidgetRoute) {
            NavigationStack {
                LedgerSearchPage(store: store, ledger: currentLedger, history: rateService.history, initialFilter: searchStart, saveEdit: saveEdit)
            }
            .numiProtectPresentation()
        }
        .numiSheet(isPresented: $isManagingLedgers) {
            NavigationStack {
                LedgerManagementView(
                    ledgers: store.ledgers,
                    transactionCounts: ledgerTransactionCounts,
                    currentLedgerID: currentLedger?.id ?? UUID(),
                    onCreate: { draft in
                        do {
                            _ = try store.createLedger(name: draft.name, currencyCode: draft.currencyCode)
                        } catch {
                            initializationError = error.localizedDescription
                        }
                    },
                    onUpdate: { ledger, draft in
                        do {
                            _ = try store.updateLedger(id: ledger.id, name: draft.name, currencyCode: draft.currencyCode)
                        } catch {
                            initializationError = error.localizedDescription
                        }
                    },
                    onDelete: { ledger in
                        do {
                            try store.deleteLedger(id: ledger.id)
                            TransactionSearchView.clearSavedSearches(for: ledger.id)
                            // 如果删除的是当前账本，切换到默认账本
                            if ledger.id.uuidString == currentLedgerIDString {
                                currentLedgerIDString = store.defaultLedger()?.id.uuidString ?? ""
                            }
                        } catch {
                            initializationError = error.localizedDescription
                        }
                    },
                    onReorder: { ids, expected in
                        try store.reorderLedgers(ids, replacing: expected)
                    },
                    onArchive: { ledger in
                        guard let current = currentLedger else { throw SwiftDataBookkeepingStoreError.ledgerNotFound }
                        try store.setLedgerArchived(!ledger.isArchived, id: ledger.id, currentID: current.id)
                    },
                    onSelect: { ledger in
                        currentLedgerIDString = ledger.id.uuidString
                    }
                )
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .numiPrompt(
            NumiLocalized.string("ai.record.privacy.title"),
            isPresented: $isAIPrivacyDisclosurePresented,
            message: NumiLocalized.string("ai.record.privacy.message", pendingAIRequest?.service.displayName ?? ""),
            confirm: NumiLocalized.string("ai.record.privacy.continue"), icon: "sticker19",
            onCancel: { pendingAIRequest = nil }
        ) {
            guard let request = pendingAIRequest else { return }
            pendingAIRequest = nil
            startAIRecord(request, acknowledging: true)
        }
        .membershipPaywall(context: $membershipPaywallContext)
        .numiPrompt(
            NumiLocalized.string("ai.quickRecord.configure.title"),
            isPresented: $isAIQuickRecordConfigurationPresented,
            message: NumiLocalized.string("ai.quickRecord.configure.message"),
            confirm: NumiLocalized.string("ai.quickRecord.configure.settings"), icon: "sticker21",
            action: {
                UserDefaults.standard.set(true, forKey: "app.settings.requestAIConfiguration")
                selectedTab = .settings
            }
        )
        .numiPrompt(
            NumiLocalized.string("ai.quickRecord.failure.title"),
            isPresented: $isAIQuickRecordFailurePresented,
            message: aiQuickRecordFailureMessage,
            confirm: NumiLocalized.string("ai.quickRecord.failure.retry"), icon: "alert",
            alternative: NumiLocalized.string("ai.quickRecord.failure.edit"),
            onAlternative: {
                guard let prompt = failedAIQuickRecordPrompt else { return }
                failedAIQuickRecordPrompt = nil
                pendingAIInput = prompt
                finishAIInput()
            },
            onCancel: { failedAIQuickRecordPrompt = nil },
            action: {
                guard let prompt = failedAIQuickRecordPrompt else { return }
                failedAIQuickRecordPrompt = nil
                beginAIQuickRecord(text: prompt)
            }
        )
    }

    @ViewBuilder
    private var currentPage: some View {
        switch selectedTab {
        case .transactions:
            transactionsRoot
        case .insights:
            insightsRoot
        case .plans:
            plansRoot.id(planEntryID)
        case .settings:
            settingsRoot
                .onOpenPlanReminder { openReminder($0) }
                .onOpenBackupReminder { openBackup() }
        }
    }

    private var transactionsRoot: some View {
        let categories = store.categories
        let accounts = store.accounts
        let ledger = currentLedger
        let data = TransactionListBuilder(categories: categories, accounts: accounts).summaryAndSections(
            filteredHomeTransactions(ledgerID: ledger?.id), currencyCode: ledger?.currencyCode ?? defaultCurrencyCode,
            history: rateService.history, calendar: calendar
        )
        return NavigationStack {
            TransactionsHomeView(
                summary: data.summary,
                history: rateService.history,
                allowance: homeAllowance,
                hasUnavailableHistoricalRate: data.hasUnavailableHistoricalRate,
                periodTitle: homePeriodTitle,
                selectedPeriod: selectedHomePeriod,
                isNextPeriodEnabled: canMoveHomePeriodForward,
                sections: data.sections,
                categories: categories,
                accounts: accounts,
                currentLedger: ledger,
                ledgers: store.ledgers.activeLedgers,
                scrollRequest: homeScrollRequest,
                onReuse: reuseTransaction,
                onPreviousPeriod: moveHomePeriodBackward,
                onNextPeriod: moveHomePeriodForward,
                onCurrentPeriod: { homeAnchorDate = Date() },
                onSelectPeriod: { period in
                    homeAnchorDate = HomePeriodSelectionBehavior.anchorDate(
                        currentPeriod: selectedHomePeriod,
                        selectedPeriod: period,
                        currentAnchorDate: homeAnchorDate
                    )
                    selectedHomePeriod = period
                },
                onSearch: {
                    searchStart = .init()
                    isTransactionSearchPresented = true
                },
                onSelect: { transaction in
                    if let cutoff = calendar.date(byAdding: .year, value: -1, to: Date()),
                       transaction.occurredAt <= cutoff { growth.send(.revisited) }
                    recordRoute = RecordRoute(transaction: transaction)
                },
                onPrimaryAction: {
                    isAddingRecord = true
                },
                onEdit: { transaction in
                    undoableSave = nil
                    recordRoute = RecordRoute(transaction: transaction, editImmediately: true)
                },
                onShare: { transaction in
                    shareSheetPayload = ShareSheetPayload(text: shareText(for: transaction))
                },
                onDelete: { transaction in
                    do {
                        undoableSave = nil
                        try store.softDeleteTransaction(id: transaction.id)
                        lastDeletedTransactionID = transaction.id
                        return true
                    } catch {
                        showToast(NumiLocalized.string("split.blocked"), isError: true)
                        return false
                    }
                },
                onUndoDelete: {
                    guard let transactionID = lastDeletedTransactionID else { return }
                    do {
                        try store.restoreTransaction(id: transactionID)
                        lastDeletedTransactionID = nil
                    } catch {
                        initializationError = error.localizedDescription
                    }
                },
                onSelectLedger: { ledger in
                    currentLedgerIDString = ledger.id.uuidString
                },
                onBatchPresentation: { batchPresented = $0 },
                onBatchCategory: { expected, categoryID in
                    // Validate against the live ledger before committing the previewed snapshot.
                    guard let ledger = currentLedger, expected.values.first?.ledgerID == ledger.id else { return false }
                    do {
                        lastBatchCategoryChanges = try store.changeTransactionCategories(
                            ids: Set(expected.keys),
                            categoryID: categoryID,
                            expected: expected
                        )
                        undoableSave = nil
                        return true
                    } catch {
                        return false // The category sheet keeps the selection and shows the error.
                    }
                },
                onUndoBatchCategory: {
                    guard !lastBatchCategoryChanges.isEmpty else { return false }
                    do {
                        try store.restoreTransactionCategories(lastBatchCategoryChanges)
                        lastBatchCategoryChanges = []
                        return true
                    } catch {
                        initializationError = error.localizedDescription
                        return false
                    }
                }
            )
            .numiBottomAccessoryNavigationDepth()
            .accessibilityHidden(isTransactionSearchPresented)
        }
    }

    private var insightsRoot: some View {
        let categories = store.categories
        let accounts = store.accounts
        let canCompare = membership.decision(for: .openAdvancedInsights) == .granted
        let selectedAccount = canCompare ? insightsAccountID.flatMap { id in
            accounts.contains(where: { $0.id == id }) ? id : nil
        } : nil
        let interval = insightsDateInterval
        let visible = store.visibleTransactions
        let now = Date()
        let report = InsightsSnapshot(
            visible: visible, ledgerID: currentLedger?.id, accountID: selectedAccount,
            categories: categories, currencyCode: activeCurrencyCode, history: rateService.history,
            interval: interval, dimension: insightsDimension, custom: activeInsightsRange != nil,
            compare: canCompare, calendar: calendar, today: now
        )
        let periodTitle = insightsPeriodTitle(for: interval)
        let ledgers = store.ledgers
        let overview = ledgers.count > 1 ? LedgerOverview.Input(
            ledgers: ledgers, records: visible, accounts: accounts, rates: rateService.history,
            interval: report.currentInterval, accountID: selectedAccount, currency: activeCurrencyCode,
            asOf: now, revision: store.changeRevision
        ) : nil

        return NavigationStack {
            InsightsView(
                summary: report.summary, receipt: report.receipt, openPlans: { selectedTab = .plans },
                overview: overview,
                loadReview: {
                    guard let ledger = currentLedger, let previous = report.previousInterval else {
                        throw CocoaError(.fileReadUnknown)
                    }
                    let onlyLedger = store.ledgers.count == 1
                    let plans = store.subscriptions.filter { ($0.ledgerID ?? (onlyLedger ? ledger.id : nil)) == ledger.id }
                    let settings = store.budgetSettings
                    let installments = store.installmentPeriods
                    let rates = rateService.history
                    let dates = calendar
                    let current = report.currentInterval
                    return await Task.detached(priority: .userInitiated) {
                        FinancialReview(ledger: ledger, accountID: selectedAccount, accounts: accounts, records: visible,
                                        plans: plans, installments: installments, settings: settings, rates: rates, current: current,
                                        previous: previous, now: now, calendar: dates)
                    }.value
                },
                loadYearbook: {
                    guard let ledger = currentLedger else { throw CocoaError(.fileReadUnknown) }
                    let rows = try await store.transactionHistory(for: ledger.id)
                    return YearbookInput(ledger: ledger, rows: rows, categories: categories,
                                         subscriptions: store.subscriptions, history: rateService.history,
                                         calendar: calendar)
                },
                previousPeriodSummary: report.previousSummary,
                previousInterval: report.previousInterval,
                trendPoints: report.trend,
                transactions: report.transactions,
                calendar: calendar,
                initialDimension: insightsDimension,
                hasUnavailableHistoricalRate: report.currentRateMissing,
                comparisonRateMissing: report.previousRateMissing,
                distribution: report.expenses,
                incomeDistribution: report.income,
                categories: categories,
                accounts: accounts,
                periodTitle: periodTitle,
                customRange: activeInsightsRange,
                selectedAccountID: selectedAccount,
                onPreviousPeriod: { moveInsightsPeriod(-1) },
                onNextPeriod: { moveInsightsPeriod(1) },
                onTimeDimensionChange: { dim in
                    insightsDimension = dim
                    insightsAnchorDate = Date()
                    insightsCustomRange = nil
                },
                onApplyCustomRange: { range in
                    insightsCustomRange = range
                },
                onClearCustomRange: {
                    insightsCustomRange = nil
                },
                onApplyAccountFilter: { accountID in
                    insightsAccountID = accountID
                },
                onSelectCategory: { row, type in
                    selectedCategoryID = row.categoryID
                    selectedCategoryType = type
                }
            )
            .numiBottomAccessoryNavigationDepth()
            .navigationDestination(isPresented: Binding(
                get: { selectedCategoryID != nil },
                set: { if !$0 { selectedCategoryID = nil } }
            )) {
                let isExpense = selectedCategoryType == "expense"
                let rows = isExpense ? report.expenses : report.income
                if let selectedCategoryRow = rows.first(where: { $0.id == selectedCategoryID }) {
                    let accentColor = isExpense ? NumiColor.expenseText : NumiColor.incomeText
                    CategoryTransactionsDetailView(
                        categoryID: selectedCategoryRow.categoryID,
                        transactions: report.transactions.filter {
                            $0.reportingCategory == selectedCategoryRow.id && $0.reportingType == (isExpense ? .expense : .income)
                        },
                        categories: categories,
                        accentColor: accentColor,
                        totalAmount: selectedCategoryRow.amount,
                        currencyCode: activeCurrencyCode,
                        exchangeRateHistory: rateService.history,
                        transactionType: selectedCategoryType == "expense" ? .expense : .income,
                        periodTitle: periodTitle,
                        fallbackCategoryName: selectedCategoryRow.fallbackCategoryName,
                        fallbackIconName: selectedCategoryRow.fallbackIconName
                    )
                }
            }
        }
    }

    private var homeAllowance: MonthlyAllowance? {
        let now = Date()
        let visible = dateInterval(for: selectedHomePeriod, anchorDate: homeAnchorDate)
        guard let ledger = currentLedger, now >= visible.start, now < visible.end,
              let budget = BudgetSetting.primary(in: store.budgetSettings, ledger: ledger),
              let window = try? budget.cycle.window(for: budget.period, at: now, calendar: calendar) else { return nil }
        let start = budget.isRolloverEnabled ? window.previous?.start ?? window.current.start : window.current.start
        let rows = store.visibleTransactions(for: ledger.id, in: DateInterval(start: start, end: window.current.end))
        guard let outlook = try? BudgetOutlook(period: budget.period, amount: budget.amount, records: rows,
            setting: budget, rates: rateService.history, today: now, calendar: calendar) else { return nil }
        return allowance(for: outlook, ledger: ledger, now: now)
    }

    private func allowance(for outlook: BudgetOutlook, ledger: Ledger, now: Date) -> MonthlyAllowance {
        let ids = Set(store.ledgers.map(\.id))
        func owner(_ id: UUID?) -> UUID? { id ?? (ids.count == 1 ? ledger.id : nil) }
        let subs = store.subscriptions.filter(\.isEnabled)
        let plans = store.installmentPlans
        let unclear = (subs.map(\.ledgerID) + plans.map(\.ledgerID)).contains { owner($0).map(ids.contains) != true }
        return MonthlyAllowance(outlook: outlook, subscriptions: subs.filter { owner($0.ledgerID) == ledger.id },
            plans: plans.filter { owner($0.ledgerID) == ledger.id }, periods: store.installmentPeriods,
            unresolved: unclear, today: now, calendar: calendar, rates: rateService.history)
    }

    private var plansRoot: some View {
        let now = Date()
        let cards = budgetCards(today: now, calendar: calendar)
        let primary = cards.first { $0.primary }?.outlook
        let flexible = currentLedger.flatMap { ledger in primary.map { allowance(for: $0, ledger: ledger, now: now) } }
        let expenses = currentLedger.flatMap { ledger in primary.map { store.visibleTransactions(for: ledger.id, in: $0.interval) } } ?? []
        return NavigationStack {
            PlansView(
                budgets: cards, openUpcoming: $openUpcoming, reminderTarget: $planTarget,
                settlements: SettlementActions(load: { try store.settlements(for: $0) }, post: { ledger, action, account, amount in
                    guard currentLedger?.id == ledger else { throw SwiftDataBookkeepingStoreError.ledgerNotFound }
                    try store.recordLoan(action, ledger: ledger, account: account, amount: amount)
                }),
                calendarActions: FinancialActions(rules: store.recurringRules, create: { rule in
                    try store.addRecurringRule(rule)
                }, settle: { rule, amount in
                    _ = try store.settleRecurringRule(rule, amount: amount)
                }, stop: { rule in try store.stopRecurringRule(rule) }),
                calendarRecords: { interval in currentLedger.map { store.visibleTransactions(for: $0.id, in: interval) } ?? [] },
                historyRevision: store.changeRevision,
                history: { currentLedger.map { store.visibleTransactions(for: $0.id) } ?? [] },
                charges: { id in
                    guard let ledgerID = currentLedger?.id else { return nil }
                    return try? store.subscriptionCharges(id: id, ledgerID: ledgerID)
                },
                openCharge: { id in
                    guard let tx = store.visibleTransaction(id: id), tx.ledgerID == currentLedger?.id else {
                        showToast(NumiLocalized.string("nm.unavailable"), isError: true)
                        return
                    }
                    recordRoute = RecordRoute(transaction: tx)
                },
                allowance: flexible,
                expenses: expenses.filter { $0.type == .expense && $0.reportingType == .expense && $0.occurredAt <= Date() },
                link: { item, id in
                    do { try store.matchPlan(item, expenseID: id) }
                    catch { showToast(NumiLocalized.string("nm.unavailable"), isError: true) }
                },
                ledger: currentLedger, ledgers: store.ledgers,
                purchaseWish: { wish, accountID, categoryID in
                    guard wish.ledgerID == currentLedger?.id, wish.amount.currencyCode == currentLedger?.currencyCode,
                          wish.completed() != nil,
                          store.accounts.contains(where: {
                              $0.id == accountID && !$0.isHidden && $0.balance.currencyCode == wish.amount.currencyCode
                          }),
                          store.categories.contains(where: { $0.id == categoryID && !$0.isHidden && $0.kind == .expense })
                    else { return false }
                    do {
                        _ = try store.createTransaction(type: .expense, amount: wish.amount, categoryID: categoryID,
                            accountID: accountID, ledgerID: wish.ledgerID, note: wish.name, purchaseID: wish.id)
                        return true
                    } catch { return false }
                },
                subscriptions: store.subscriptions,
                installmentPlans: store.installmentPlans,
                installmentPeriods: store.installmentPeriods,
                categories: store.categories,
                accounts: store.accounts,
                defaultCurrencyCode: activeCurrencyCode,
                onSaveBudget: { value, creating in
                    guard value.ledgerID == currentLedger?.id else { throw SwiftDataBookkeepingStoreError.ledgerNotFound }
                    if creating {
                        try store.upsertBudgetSetting(period: value.period, amount: value.amount, isEnabled: value.isEnabled,
                            isRolloverEnabled: value.isRolloverEnabled, ledgerID: value.ledgerID,
                            categoryID: value.categoryID, accountID: value.accountID, cycle: value.cycle)
                    } else {
                        guard try store.updateBudgetSetting(id: value.id, period: value.period, amount: value.amount,
                            isEnabled: value.isEnabled, categoryID: value.categoryID, accountID: value.accountID,
                            isRolloverEnabled: value.isRolloverEnabled, cycle: value.cycle) else {
                            throw CocoaError(.coderInvalidValue)
                        }
                    }
                },
                onDeleteBudget: { id in
                    guard let ledger = currentLedger else { throw SwiftDataBookkeepingStoreError.ledgerNotFound }
                    try store.deleteScopedBudget(id: id, ledger: ledger.id)
                },
                onAddSubscription: { sub in
                    do {
                        try store.createSubscription(sub)
                    } catch {
                        initializationError = error.localizedDescription
                    }
                },
                onUpdateSubscription: { sub in
                    do {
                        let stopped = !sub.isEnabled && sub.ledgerID == currentLedger?.id &&
                            store.subscriptions.contains { $0.id == sub.id && $0.isEnabled }
                        try store.updateSubscription(sub)
                        if stopped { growth.send(.stopped) }
                    } catch {
                        initializationError = error.localizedDescription
                    }
                },
                onDeleteSubscription: { id in
                    do {
                        try store.deleteSubscription(id: id)
                    } catch {
                        initializationError = error.localizedDescription
                    }
                },
                onSkipSubscriptionBilling: { id in
                    do {
                        _ = try store.skipNextSubscriptionBilling(id: id)
                    } catch {
                        initializationError = error.localizedDescription
                    }
                },
                onRecordSubscriptionBilling: { expected in
                    do {
                        guard try store.recordNextSubscriptionBilling(id: expected.id, expected: expected) != nil else {
                            showToast(NumiLocalized.string("nm.unavailable"), isError: true)
                            return
                        }
                    } catch {
                        initializationError = error.localizedDescription
                    }
                },
                onAddInstallmentPlan: { plan in
                    do {
                        try store.createInstallmentPlan(plan)
                    } catch {
                        initializationError = error.localizedDescription
                    }
                },
                onUpdateInstallmentPlan: { plan in
                    do {
                        try store.updateInstallmentPlan(plan)
                    } catch {
                        initializationError = error.localizedDescription
                    }
                },
                onDeleteInstallmentPlan: { id in
                    do {
                        try store.deleteInstallmentPlan(id: id)
                    } catch {
                        initializationError = error.localizedDescription
                    }
                },
                onUpdateInstallmentPeriod: { period in
                    do {
                        try store.updateInstallmentPeriod(period)
                    } catch {
                        initializationError = error.localizedDescription
                    }
                },
                onRecordInstallmentPayment: { period, occurredAt in
                    do {
                        guard let ledgerID = currentLedger?.id else {
                            initializationError = SwiftDataBookkeepingStoreError.ledgerNotFound.localizedDescription
                            return
                        }
                        try store.recordInstallmentPayment(periodID: period.id, ledgerID: ledgerID, occurredAt: occurredAt)
                    } catch {
                        showToast(NumiLocalized.string("error.installment.record.fail", error.localizedDescription), isError: true)
                    }
                },
                onSettleInstallmentPlan: { plan in
                    do {
                        guard let ledgerID = currentLedger?.id else {
                            showToast(NumiLocalized.string("error.installment.settle.fail", SwiftDataBookkeepingStoreError.ledgerNotFound.localizedDescription), isError: true)
                            return
                        }
                        _ = try store.settleInstallmentPlan(planID: plan.id, ledgerID: ledgerID)
                    } catch {
                        showToast(NumiLocalized.string("error.installment.settle.fail", error.localizedDescription), isError: true)
                    }
                },
                onSkipInstallmentPeriod: { period in
                    do {
                        try store.skipInstallmentPeriod(periodID: period.id)
                    } catch {
                        showToast(NumiLocalized.string("error.installment.skip.fail", error.localizedDescription), isError: true)
                    }
                }
            )
            .numiBottomAccessoryNavigationDepth()
        }
    }

    private var receiptActions: ReceiptActions? {
        guard let ledger = currentLedger else { return nil }
        let service = ReceiptBookingService(store: store, selection: {
            UUID(uuidString: currentLedgerIDString)
        }, locked: { isLocked || isBlurred || initializationError != nil })
        return ReceiptActions(revision: store.changeRevision, record: { id in
            guard let tx = store.visibleTransaction(id: id), tx.ledgerID == ledger.id else { return nil }
            return tx
        }, load: { try service.entries() }, history: {
            try await store.transactionHistory(for: ledger.id)
        }, accept: { entry, tx, revision in
            try service.accept(entry, transaction: tx, revision: revision)
        }, edit: { tx in
            guard !isLocked, tx.ledgerID == currentLedger?.id, store.visibleTransaction(id: tx.id) == tx else { return }
            recordRoute = RecordRoute(transaction: tx, editImmediately: true)
        }, remove: { entry, tx in
            try service.remove(entry, expected: tx)
        })
    }

    private var settingsRoot: some View {
        NavigationStack {
            SettingsView(
                categories: store.categories,
                accounts: store.accounts,
                transactions: store.visibleTransactions,
                exchangeRateHistory: rateService.history,
                ledgers: store.ledgers,
                currentLedgerID: currentLedger?.id,
                receiptActions: receiptActions,
                ledgerTransactionCounts: ledgerTransactionCounts,
                exportSnapshot: exportLedgerSnapshot,
                importSnapshot: importLedgerSnapshot,
                appendTransactions: { try store.applyStatement($0) },
                csvComparisonRecords: { store.allTransactions },
                onManageLedgers: {
                    isManagingLedgers = true
                },
                onCategoryVisibilityChange: { category, isHidden in
                    do {
                        try store.updateCategoryVisibility(id: category.id, isHidden: isHidden)
                    } catch {
                        initializationError = error.localizedDescription
                    }
                },
                onAccountVisibilityChange: { account, isHidden in
                    do {
                        try store.updateAccountVisibility(id: account.id, isHidden: isHidden)
                    } catch {
                        initializationError = error.localizedDescription
                    }
                },
                onAccountCreate: { draft in
                    do {
                        guard let balance = try? Money(decimalString: draft.balanceText, currencyCode: draft.currencyCode) else { return }
                        try store.createAccount(
                            name: draft.name,
                            type: draft.type,
                            balance: balance,
                            isIncludedInAssets: draft.isIncludedInAssets,
                            isHidden: draft.isHidden
                        )
                    } catch {
                        initializationError = error.localizedDescription
                    }
                },
                onAccountUpdate: { account, draft in
                    do {
                        guard let balance = try? Money(decimalString: draft.balanceText, currencyCode: draft.currencyCode) else { return }
                        try store.updateAccount(
                            id: account.id,
                            name: draft.name,
                            type: draft.type,
                            balance: balance,
                            isIncludedInAssets: draft.isIncludedInAssets,
                            isHidden: draft.isHidden, checkReason: draft.checkReason
                        )
                    } catch {
                        initializationError = error.localizedDescription
                    }
                },
                onCategoryCreate: { kind, name, icon in
                    do {
                        try store.createCategory(kind: kind, name: name, icon: icon)
                    } catch {
                        initializationError = error.localizedDescription
                    }
                },
                onCategoryDelete: { category in
                    do {
                        try store.deleteCategory(id: category.id)
                    } catch {
                        initializationError = error.localizedDescription
                    }
                },
                onAccountDelete: { account in
                    do {
                        try store.deleteAccount(id: account.id)
                    } catch {
                        initializationError = error.localizedDescription
                    }
                },
                onOpenPlans: {
                    selectedTab = .plans
                }
            )
            .numiBottomAccessoryNavigationDepth()
        }
    }

    // MARK: - Insights Data

    private var activeInsightsRange: InsightsCustomRange? {
        membership.decision(for: .openAdvancedInsights) == .granted ? insightsCustomRange : nil
    }

    private var insightsDateInterval: DateInterval {
        let cal = calendar
        if let insightsCustomRange = activeInsightsRange {
            return InsightsCustomRangePolicy.dateInterval(
                start: insightsCustomRange.start,
                end: insightsCustomRange.end,
                calendar: cal
            )
        }
        switch insightsDimension {
        case .day:
            return cal.dateInterval(of: .day, for: insightsAnchorDate) ?? InsightsCustomRangePolicy.dateInterval(start: insightsAnchorDate, end: insightsAnchorDate, calendar: cal)
        case .week:
            return cal.dateInterval(of: .weekOfYear, for: insightsAnchorDate) ?? InsightsCustomRangePolicy.dateInterval(start: insightsAnchorDate, end: insightsAnchorDate, calendar: cal)
        case .month:
            return cal.dateInterval(of: .month, for: insightsAnchorDate) ?? InsightsCustomRangePolicy.dateInterval(start: insightsAnchorDate, end: insightsAnchorDate, calendar: cal)
        case .quarter:
            let month = cal.component(.month, from: insightsAnchorDate)
            let startMonth = ((month - 1) / 3) * 3 + 1
            var components = cal.dateComponents([.year], from: insightsAnchorDate)
            components.month = startMonth
            components.day = 1
            let start = cal.date(from: components) ?? cal.startOfDay(for: insightsAnchorDate)
            let end = cal.date(byAdding: .month, value: 3, to: start) ?? start
            return DateInterval(start: start, end: end)
        case .year:
            return cal.dateInterval(of: .year, for: insightsAnchorDate) ?? InsightsCustomRangePolicy.dateInterval(start: insightsAnchorDate, end: insightsAnchorDate, calendar: cal)
        }
    }

    private func insightsPeriodTitle(for interval: DateInterval) -> String {
        let start = interval.start
        if activeInsightsRange != nil {
            let end = calendar.date(byAdding: .day, value: -1, to: interval.end) ?? interval.end
            return "\(yearMonthDayFormatter.string(from: start)) - \(yearMonthDayFormatter.string(from: end))"
        }
        switch insightsDimension {
        case .day:
            return monthDayWeekdayFormatter.string(from: start)
        case .week:
            let end = calendar.date(byAdding: .day, value: -1, to: interval.end) ?? interval.end
            return "\(monthDayFormatter.string(from: start)) - \(monthDayFormatter.string(from: end))"
        case .month:
            return yearMonthFormatter.string(from: start)
        case .quarter:
            let quarter = ((calendar.component(.month, from: start) - 1) / 3) + 1
            let year = calendar.component(.year, from: start)
            return NumiLocalized.string("period.quarter", String(year), String(quarter))
        case .year:
            return NumiLocalized.string("period.year", String(calendar.component(.year, from: start)))
        }
    }

    private func moveInsightsPeriod(_ offset: Int) {
        switch insightsDimension {
        case .day:
            insightsAnchorDate = calendar.date(byAdding: .day, value: offset, to: insightsAnchorDate) ?? insightsAnchorDate
        case .week:
            insightsAnchorDate = calendar.date(byAdding: .weekOfYear, value: offset, to: insightsAnchorDate) ?? insightsAnchorDate
        case .month:
            insightsAnchorDate = calendar.date(byAdding: .month, value: offset, to: insightsAnchorDate) ?? insightsAnchorDate
        case .quarter:
            insightsAnchorDate = calendar.date(byAdding: .month, value: offset * 3, to: insightsAnchorDate) ?? insightsAnchorDate
        case .year:
            insightsAnchorDate = calendar.date(byAdding: .year, value: offset, to: insightsAnchorDate) ?? insightsAnchorDate
        }
    }

    private func saveEdit(for original: NumiCore.Transaction) -> EditRecordView.SaveAction {
        { type, money, category, account, target, date, note in
            guard let account, original.ledgerID == currentLedger?.id,
                  store.visibleTransaction(id: original.id) == original else {
                throw EditRecordView.SaveError.changed
            }
            let recalculate = original.amount != money || original.occurredAt != date
            try store.updateTransaction(
                id: original.id, type: type, amount: money,
                categoryID: type == .transfer ? nil : category?.id,
                accountID: account.id, targetAccountID: type == .transfer ? target?.id : nil,
                note: note, occurredAt: date,
                convertedAmountAtRecord: recalculate ? convertedAmountCapturedAtRecord(for: money, occurredAt: date) : nil,
                replaceConvertedAmountAtRecord: recalculate
            )
            undoableSave = nil
        }
    }

    private func transaction(id: UUID?) -> NumiCore.Transaction? {
        guard let id else { return nil }
        return store.visibleTransaction(id: id)
    }

    private func category(for transaction: NumiCore.Transaction) -> (localizedName: String, icon: String) {
        let category = store.categories.first { $0.id == transaction.categoryID }
        return (
            displayName(for: transaction, categoryName: category?.localizedDisplayName),
            displayIcon(for: transaction, categoryIcon: category?.icon)
        )
    }

    private func accountName(for transaction: NumiCore.Transaction) -> String {
        guard let accountID = transaction.accountID else { return NumiLocalized.string( "empty.no.selection") }
        return store.accounts.first { $0.id == accountID }?.localizedDisplayName ?? NumiLocalized.string( "empty.no.selection")
    }

    private func targetAccountName(for transaction: NumiCore.Transaction) -> String? {
        guard let targetAccountID = transaction.targetAccountID else { return nil }
        return store.accounts.first { $0.id == targetAccountID }?.localizedDisplayName ?? NumiLocalized.string( "empty.no.selection")
    }

    private func shareText(for transaction: NumiCore.Transaction) -> String {
        let category = category(for: transaction)
        let amount = PrivacyAmountDisplayPolicy(isHidden: isAmountDisplayHidden).display(transaction.amount)
        let date = NumiDatePickerRow.displayText(for: transaction.occurredAt)
        let account = accountName(for: transaction)
        let noSelection = NumiLocalized.string( "empty.no.selection")
        let transfer = transaction.type == .transfer ? " -> \(targetAccountName(for: transaction) ?? noSelection)" : ""
        let note = transaction.note.isEmpty ? "" : "\n\(NumiLocalized.string( "share.note"))\(transaction.note)"
        let timeLabel = NumiLocalized.string( "share.time")
        let accountLabel = NumiLocalized.string( "share.account")
        return """
        \(category.localizedName) \(amount)
        \(timeLabel)\(date)
        \(accountLabel)\(account)\(transfer)\(note)
        """
    }

    private func displayName(for transaction: NumiCore.Transaction, categoryName: String?) -> String {
        transaction.type == .transfer ? NumiLocalized.string( "other.transfer") : (categoryName ?? NumiLocalized.string( "other.fallback"))
    }

    private func displayIcon(for transaction: NumiCore.Transaction, categoryIcon: String?) -> String {
        transaction.type == .transfer ? "arrow.left.arrow.right.circle" : (categoryIcon ?? "ellipsis.circle")
    }

    private func budgetCards(today: Date = Date(), calendar: Calendar) -> [BudgetCardModel] {
        guard let ledger = currentLedger else { return [] }
        let settings = store.budgetSettings.filter { $0.ledgerID == ledger.id }
        let primary = BudgetSetting.primary(in: settings, ledger: ledger)
        let records = store.visibleTransactions(for: ledger.id)
        let rates = rateService.history
        let categories = store.categories
        let accounts = store.accounts

        func card(_ period: BudgetPeriod, setting: BudgetSetting?) -> BudgetCardModel {
            let units = Int64(period == .week ? 800 : 3000) * Money.scale(for: ledger.currencyCode)
            let amount = setting?.amount ?? Money(minorUnits: units, currencyCode: ledger.currencyCode)
            let result = try? BudgetOutlook(period: period, amount: amount, records: records,
                setting: setting, rates: rates, today: today, calendar: calendar)
            let zero = Money.zero(currencyCode: amount.currencyCode)
            let scope = setting?.categoryID.flatMap { id in categories.first { $0.id == id }?.localizedDisplayName }
                ?? setting?.accountID.flatMap { id in accounts.first { $0.id == id }?.localizedDisplayName }
            return BudgetCardModel(
                period: period, amount: amount, spent: result?.spent ?? zero,
                status: result?.status ?? BudgetStatus(remaining: zero, dailySuggestion: zero, isOverBudget: false),
                isEnabled: setting?.isEnabled ?? true, isRolloverEnabled: setting?.isRolloverEnabled ?? false,
                carriedOverAmount: result?.carryover, id: setting?.id ?? BudgetCardModel.defaultID(for: period),
                persistedBudgetID: setting?.id, categoryID: setting?.categoryID, accountID: setting?.accountID,
                scopeName: period.isProject ? setting?.cycle.name : scope, outlook: result, unavailable: result == nil,
                cycle: setting?.cycle ?? BudgetCycle(), primary: primary != nil && primary?.id == setting?.id)
        }
        let general = settings.filter(\.isGeneral)
        let monthly = card(.month, setting: general.first { $0.period == .month })
        let short = general.filter { $0.period != .month }
        let weekly = short.isEmpty ? [card(.week, setting: nil)] : short.map { card($0.period, setting: $0) }
        return [monthly] + weekly + settings.filter { !$0.isGeneral }.map { card($0.period, setting: $0) }
    }

    private func filteredHomeTransactions(ledgerID: UUID?) -> [NumiCore.Transaction] {
        guard let ledgerID else { return [] }
        return store.visibleTransactions(for: ledgerID, in: homeDateInterval)
    }

    private var homeDateInterval: DateInterval {
        dateInterval(for: selectedHomePeriod, anchorDate: homeAnchorDate)
    }

    private var homePeriodTitle: String {
        let interval = homeDateInterval
        let start = interval.start
        let end = interval.end.addingTimeInterval(-1)

        switch selectedHomePeriod {
        case .week:
            return "\(monthDayFormatter.string(from: start)) - \(monthDayFormatter.string(from: end))"
        case .month:
            return yearMonthFormatter.string(from: start)
        case .quarter:
            let quarter = ((calendar.component(.month, from: start) - 1) / 3) + 1
            let year = calendar.component(.year, from: start)
            return NumiLocalized.string("period.quarter", String(year), String(quarter))
        case .year:
            return NumiLocalized.string("period.year", String(calendar.component(.year, from: start)))
        }
    }

    private var canMoveHomePeriodForward: Bool {
        let now = Date()
        let nextInterval = dateInterval(for: selectedHomePeriod, anchorDate: nextAnchorDate(from: homeAnchorDate))
        return nextInterval.start <= now
    }

    private func moveHomePeriodBackward() {
        homeAnchorDate = previousAnchorDate(from: homeAnchorDate)
    }

    private func moveHomePeriodForward() {
        guard canMoveHomePeriodForward else { return }
        homeAnchorDate = nextAnchorDate(from: homeAnchorDate)
    }

    private func previousAnchorDate(from date: Date) -> Date {
        switch selectedHomePeriod {
        case .week:
            return calendar.date(byAdding: .weekOfYear, value: -1, to: date) ?? date
        case .month:
            return calendar.date(byAdding: .month, value: -1, to: date) ?? date
        case .quarter:
            return calendar.date(byAdding: .month, value: -3, to: date) ?? date
        case .year:
            return calendar.date(byAdding: .year, value: -1, to: date) ?? date
        }
    }

    private func nextAnchorDate(from date: Date) -> Date {
        switch selectedHomePeriod {
        case .week:
            return calendar.date(byAdding: .weekOfYear, value: 1, to: date) ?? date
        case .month:
            return calendar.date(byAdding: .month, value: 1, to: date) ?? date
        case .quarter:
            return calendar.date(byAdding: .month, value: 3, to: date) ?? date
        case .year:
            return calendar.date(byAdding: .year, value: 1, to: date) ?? date
        }
    }

    private func dateInterval(for period: HomePeriod, anchorDate: Date) -> DateInterval {
        switch period {
        case .week:
            return calendar.dateInterval(of: .weekOfYear, for: anchorDate)
                ?? fallbackInterval(for: anchorDate)
        case .month:
            return calendar.dateInterval(of: .month, for: anchorDate)
                ?? fallbackInterval(for: anchorDate)
        case .quarter:
            let month = calendar.component(.month, from: anchorDate)
            let startMonth = ((month - 1) / 3) * 3 + 1
            var components = calendar.dateComponents([.year], from: anchorDate)
            components.month = startMonth
            components.day = 1
            let start = calendar.date(from: components) ?? calendar.startOfDay(for: anchorDate)
            let end = calendar.date(byAdding: .month, value: 3, to: start) ?? start
            return DateInterval(start: start, end: end)
        case .year:
            return calendar.dateInterval(of: .year, for: anchorDate)
                ?? fallbackInterval(for: anchorDate)
        }
    }

    private func fallbackInterval(for date: Date) -> DateInterval {
        let start = calendar.startOfDay(for: date)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        return DateInterval(start: start, end: end)
    }

    private func alignHomeAnchorDate(to occurredAt: Date) {
        homeAnchorDate = dateInterval(for: selectedHomePeriod, anchorDate: occurredAt).start
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = NumiLocalized.currentLocale
        calendar.timeZone = .current
        calendar.firstWeekday = 2
        return calendar
    }

    private var yearMonthFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = NumiLocalized.currentLocale
        formatter.calendar = calendar
        formatter.setLocalizedDateFormatFromTemplate("yyyyMMMM")
        return formatter
    }

    private var monthDayFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = NumiLocalized.currentLocale
        formatter.calendar = calendar
        formatter.setLocalizedDateFormatFromTemplate("MMMd")
        return formatter
    }

    private var monthDayWeekdayFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = NumiLocalized.currentLocale
        formatter.calendar = calendar
        formatter.setLocalizedDateFormatFromTemplate("MMMMdEEEE")
        return formatter
    }

    private var yearMonthDayFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = NumiLocalized.currentLocale
        formatter.calendar = calendar
        formatter.setLocalizedDateFormatFromTemplate("yyyyMMdd")
        return formatter
    }

    private var currencyOptions: [NumiCurrencyOption] {
        CurrencyDefinition.common.map {
            NumiCurrencyOption(code: $0.code, title: $0.name, symbol: $0.symbol)
        }
    }

    private var currentLedger: Ledger? {
        let ledgers = store.ledgers
        if let id = UUID(uuidString: currentLedgerIDString),
           let match = ledgers.first(where: { $0.id == id && !$0.isArchived }) {
            return match
        }
        // 回退到默认账本（第一个）
        let fallback = ledgers.activeLedgers.first
        if let fallback {
            currentLedgerIDString = fallback.id.uuidString
        }
        return fallback
    }

    private var activeCurrencyCode: String {
        currentLedger?.currencyCode ?? defaultCurrencyCode
    }

    private func convertedAmountCapturedAtRecord(for amount: Money, occurredAt: Date) -> Money? {
        guard amount.currencyCode != activeCurrencyCode.uppercased(), occurredAt <= Date() else { return nil }
        return rateService.history.convert(amount, to: activeCurrencyCode, on: occurredAt)
    }

    private var ledgerTransactionCounts: [UUID: Int] {
        let allTxs = store.visibleTransactions
        var counts: [UUID: Int] = [:]
        for tx in allTxs {
            counts[tx.ledgerID, default: 0] += 1
        }
        return counts
    }

    // MARK: - Local backups

    private func importLedgerSnapshot(_ snapshot: BookkeepingSnapshot) throws {
        try store.importSnapshot(snapshot)
        if let history = snapshot.exchangeRateHistory {
            rateService.replaceHistory(history)
        }
    }

    private func exportLedgerSnapshot() -> BookkeepingSnapshot {
        var snapshot = store.exportSnapshot()
        snapshot.exchangeRateHistory = rateService.history
        return snapshot
    }

    private func checkAutomaticBackup() {
        Task { @MainActor in
            guard !isLocked, !isBlurred, UIApplication.shared.applicationState == .active,
                  Self.storeBootstrap.store().initializationError == nil, initializationError == nil else { return }
            await AutomaticBackupController.shared.runIfDue(export: exportLedgerSnapshot)
        }
    }

    // MARK: - Widgets and incoming URLs

    private var widgetRevision: String {
        "\(store.changeRevision)-\(currentLedgerIDString)-\(isLockEnabled)-\(showWidgetAmounts)-\(growthWidget)-\(companionEnabled)-\(isAmountDisplayHidden)-\(NumiLocalized.currentLocale.identifier)"
    }

    @discardableResult
    private func refreshWidget(force: Bool = false) -> Bool {
        guard let url = WidgetSnapshot.file else { return false }
        let now = Date(), locale = NumiLocalized.currentLocale
        let day = calendar.startOfDay(for: now)
        var snapshot = WidgetSnapshot(day: day, locale: locale.identifier, metrics: nil)
        if initializationError == nil, showWidgetAmounts && !isAmountDisplayHidden && !isLockEnabled, let ledger = currentLedger,
           let month = calendar.dateInterval(of: .month, for: day),
           let comparisonStart = calendar.date(byAdding: .day, value: -13, to: day) {
            let budget = BudgetSetting.primary(in: store.budgetSettings, ledger: ledger)
            let window = budget.flatMap { try? $0.cycle.window(for: $0.period, at: now, calendar: calendar) }
            let budgetStart = budget?.isRolloverEnabled == true ? window?.previous?.start : window?.current.start
            let interval = DateInterval(start: min(month.start, comparisonStart, budgetStart ?? month.start),
                                        end: Date(timeIntervalSinceReferenceDate: now.timeIntervalSinceReferenceDate.nextUp))
            snapshot = WidgetSnapshot.make(ledger: ledger, ledgerIDs: Set(store.ledgers.map(\.id)),
                records: store.visibleTransactions(for: ledger.id, in: interval), categories: store.categories, budget: budget,
                subscriptions: store.subscriptions, plans: store.installmentPlans, periods: store.installmentPeriods,
                rates: rateService.history, now: now, calendar: calendar, locale: locale)
        }
        snapshot.protected = isLockEnabled || isAmountDisplayHidden
        if growthWidget && companionEnabled && !snapshot.protected && initializationError == nil {
            snapshot.growth = growth.widget(ledgerID: currentLedger?.id, now: now)
        }
        let legacy = UserDefaults(suiteName: WidgetSnapshot.group)
        for key in ["widget.info", "widget.day", "widget.snapshot.v2"] where legacy?.object(forKey: key) != nil {
            legacy?.removeObject(forKey: key)
        }
        do {
            if try snapshot.publish(to: url) || force {
                WidgetCenter.shared.reloadTimelines(ofKind: "NumiQuick")
                WidgetCenter.shared.reloadTimelines(ofKind: "NumiGrowth")
            }
            return initializationError == nil
        } catch {
            try? FileManager.default.removeItem(at: url)
            WidgetCenter.shared.reloadTimelines(ofKind: "NumiQuick")
            WidgetCenter.shared.reloadTimelines(ofKind: "NumiGrowth")
            return false
        }
    }

    // A reminder must never replace an in-progress record, edit sheet or system presentation.
    private var busyWithPresentation: Bool {
        if isAddingRecord || recordRoute != nil || isManagingLedgers || isAIRecordParsing ||
            aiRecordDraft != nil || pendingAIRequest != nil || pendingAIInput != nil ||
            isAIQuickRecordFailurePresented || isAIQuickRecordConfigurationPresented ||
            membershipPaywallContext != nil || isTransactionSearchPresented || shareSheetPayload != nil ||
            widgetRoute != nil || confirmPlanSwitch || planUnavailable || planArchived || showingBackup { return true }
        return UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .contains { $0.keyWindow?.rootViewController?.presentedViewController != nil }
    }

    private func receiveReminderTap(_ target: ReminderDestination) {
        if target == .backup && showingBackup { return }
        reminderNavigation = ReminderNavigation(target, busy: busyWithPresentation)
        guard case .waiting = reminderNavigation else { return }
        if isLockEnabled { isLocked = true }
        else { finishReminderTap() }
    }

    private func finishReminderTap() {
        guard case .waiting = reminderNavigation,
              let target = reminderNavigation.takeIfReady(active: scenePhase == .active,
                                                         shielded: isLocked || isBlurred,
                                                         busy: busyWithPresentation) else { return }
        switch target {
        case .plan(let id):
            openReminder(id)
        case .backup:
            openBackup()
        }
    }

    private func openBackup() {
        // Never expose the fallback store for backup or restore.
        guard initializationError == nil, scenePhase == .active, !isLocked, !isBlurred else { return }
        showingBackup = true
    }

    private func openReminder(_ target: PlanReminderID, confirmedLedgerID: UUID? = nil) {
        guard !isLocked, !isBlurred, scenePhase == .active else { reminderNavigation = .deferred(.plan(target)); return }
        guard initializationError == nil, let data = try? store.reminderPlans() else {
            planUnavailable = true
            return
        }
        let directory = PlanReminderDirectory(ledgers: store.ledgers, subscriptions: data.subscriptions,
                                              plans: data.plans, periods: data.periods)
        switch directory.destination(for: target, currentLedgerID: currentLedger?.id, confirmedLedgerID: confirmedLedgerID) {
        case .archived:
            planArchived = true
        case .unavailable:
            planUnavailable = true
        case .confirm(let ledger):
            ledgerSwitch = (target, ledger)
            confirmPlanSwitch = true
        case .open(let ledgerID):
            currentLedgerIDString = ledgerID.uuidString
            openUpcoming = false
            planTarget = target
            planEntryID = UUID()
            withAnimation(NumiMotion.feedback(reduce: reduceMotion)) { selectedTab = .plans }
        }
    }

    @ViewBuilder
    private var deferredReminderBanner: some View {
        if case .deferred(let target) = reminderNavigation, !isLocked, !isBlurred, !isAddingRecord, !isAIRecordParsing {
            DeferredPlanReminderBanner(backup: target == .backup, open: { receiveReminderTap(target) },
                                       dismiss: { reminderNavigation = .idle })
                .padding(.horizontal, NumiSpacing.s4)
                .padding(.bottom, 108)
                .transition(.opacity)
        }
    }

    private func finishWidgetRoute() {
        guard let route = widgetRoute, !isLocked, !isBlurred, !isAddingRecord else { return }
        if route != .refresh && isTransactionSearchPresented {
            isTransactionSearchPresented = false
            return
        }
        widgetRoute = nil
        switch route {
        case .growth:
            growth.presented = true
        case .refresh:
            let success = refreshWidget(force: true)
            showToast(NumiLocalized.string(success ? "nm.widget.requested" : "nm.widget.failed"), isError: !success)
        case .quick, .templates:
            openTemplates = route == .templates
            entryDraft = nil
            isAddingRecord = true
        case .today, .week, .month, .category, .yesterday, .throughYesterday:
            let now = Date()
            guard var filter = route.spendingFilter(now: now, calendar: calendar) else { return }
            if route == .category, showWidgetAmounts, !isAmountDisplayHidden, !isLockEnabled,
               let ledger = currentLedger, let range = filter.dateInterval {
                let rows = store.visibleTransactions(for: ledger.id, in: DateInterval(start: range.start, end: now))
                if let leading = WidgetSnapshot.leadingExpense(in: rows, currency: ledger.currencyCode, rates: rateService.history),
                   store.categories.contains(where: { $0.id == leading.categoryID && !$0.isHidden }) {
                    filter.categoryID = leading.categoryID
                }
            }
            searchStart = filter
            isTransactionSearchPresented = true
        case .budget, .upcoming:
            planTarget = nil
            openUpcoming = route == .upcoming
            planEntryID = UUID()
            withAnimation(NumiMotion.feedback(reduce: reduceMotion)) { selectedTab = .plans }
        }
    }

    private func handleIncomingURL(_ url: URL) {
        guard !isAddingRecord, recordRoute == nil, !isManagingLedgers, !isAIRecordParsing,
              aiRecordDraft == nil, pendingAIRequest == nil, pendingAIInput == nil, afterAddRecordDismissal == nil,
              !isAIQuickRecordFailurePresented, !isAIQuickRecordConfigurationPresented,
              membershipPaywallContext == nil else { return }
        if let route = WidgetDestination(url: url) {
            widgetRoute = route
            if isLockEnabled { isLocked = true }
            finishWidgetRoute()
            return
        }
        guard url.scheme == "numi", url.host == "record" else { return }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        guard !isTransactionSearchPresented, widgetRoute == nil else { return }
        guard let value = components?.queryItems?.first(where: { $0.name == "text" })?.value,
              let text = AIQuickRecordPrompt.normalized(value) else {
            showToast(NumiLocalized.string( "error.missing.text"), isError: true)
            return
        }
        // External URLs are untrusted input, even for a previously approved provider.
        pendingAIInput = text
        if isLockEnabled { isLocked = true }
        finishAIInput()
    }

    private var canPresentAI: Bool {
        !isLocked && !isBlurred && UIApplication.shared.applicationState == .active
    }

    private func finishAIInput() {
        guard let text = pendingAIInput, canPresentAI, !isAddingRecord else { return }
        pendingAIInput = nil
        aiComposerSeed = text
        isAddingRecord = true
    }

    private func beginAIQuickRecord(text: String, dismissingAddRecord: Bool = false) {
        guard let normalizedText = AIQuickRecordPrompt.normalized(text) else {
            showToast(NumiLocalized.string("error.missing.text"), isError: true)
            return
        }

        if membership.hasResolvedStatus {
            routeAIQuickRecord(normalizedText, dismissingAddRecord: dismissingAddRecord)
        } else {
            Task {
                await membership.start()
                routeAIQuickRecord(normalizedText, dismissingAddRecord: dismissingAddRecord)
            }
        }
    }

    private func routeAIQuickRecord(_ text: String, dismissingAddRecord: Bool) {
        guard canPresentAI, !isAIRecordParsing else { return }
        let destination = AIQuickRecordLaunchPolicy.destination(
            accessDecision: membership.decision(for: .openAIRecord),
            hasConfiguredProvider: AIRecordService() != nil
        )

        switch destination {
        case .upgrade(let context):
            presentAfterAddRecordDismissal(dismissingAddRecord) {
                membershipPaywallContext = context
            }
        case .configureProvider:
            presentAfterAddRecordDismissal(dismissingAddRecord) {
                isAIQuickRecordConfigurationPresented = true
            }
        case .parse:
            presentAfterAddRecordDismissal(dismissingAddRecord) {
                beginAIPrivacyCheckedRecord(text: text)
            }
        }
    }

    private func presentAfterAddRecordDismissal(_ dismissingAddRecord: Bool, action: @escaping () -> Void) {
        guard dismissingAddRecord else {
            action()
            return
        }

        guard isAddingRecord, afterAddRecordDismissal == nil else { return }
        afterAddRecordDismissal = action
        isAddingRecord = false
    }

    private func beginAIPrivacyCheckedRecord(text: String) {
        guard canPresentAI, !isAIRecordParsing else { return }
        guard let service = AIRecordService() else {
            isAIQuickRecordConfigurationPresented = true
            return
        }
        guard let context = aiRecordContext else {
            presentAIQuickRecordFailure(message: NumiLocalized.string("error.ai.no.ledger"), prompt: text)
            return
        }
        let request = AIRecordRequest(text: text, service: service, context: context)
        if AIRecordPrivacyPolicy.requiresDisclosure(
            providerID: service.provider.rawValue,
            acknowledgedProviderID: acknowledgedAIPrivacyProviderID
        ) {
            pendingAIRequest = request
            isAIPrivacyDisclosurePresented = true
            return
        }
        startAIRecord(request, acknowledging: false)
    }

    private func startAIRecord(_ request: AIRecordRequest, acknowledging: Bool) {
        guard canPresentAI, !isAIRecordParsing, membership.decision(for: .openAIRecord) == .granted else { return }
        guard request.service == AIRecordService() else {
            presentAIQuickRecordFailure(message: NumiLocalized.string("ai.review.serviceChanged"), prompt: request.text)
            return
        }
        if acknowledging { acknowledgedAIPrivacyProviderID = request.service.provider.rawValue }
        activeAIInput = request.text
        aiRecordTask = Task { @MainActor in
            defer {
                if !Task.isCancelled {
                    activeAIInput = nil
                    aiRecordTask = nil
                }
            }
            do {
                let draft = try await request.execute(
                    using: parser(for: request.service), currentService: { AIRecordService() },
                    currentContext: { aiRecordContext },
                    permitted: {
                        canPresentAI && membership.decision(for: .openAIRecord) == .granted &&
                            (acknowledging || acknowledgedAIPrivacyProviderID == request.service.provider.rawValue)
                    }
                )
                aiRecordDraft = AIReview(context: request.context, draft: draft)
            } catch {
                guard !Task.isCancelled, canPresentAI else { return }
                presentAIQuickRecordFailure(message: AIRecordRequest.feedback(for: error), prompt: request.text)
            }
        }
    }

    private func cancelAIRecord(resumeEditing: Bool) {
        guard let task = aiRecordTask else { return }
        task.cancel()
        aiRecordTask = nil
        if resumeEditing { pendingAIInput = activeAIInput }
        activeAIInput = nil
        if backgroundTime == nil { finishAIInput() }
    }

    private func parser(for service: AIRecordService) -> TransactionLLMService {
        #if DEBUG
        if let id = ProcessInfo.processInfo.environment["NUMI_UI_TEST_STORE_ID"], !id.isEmpty {
            return UITestAIParser()
        }
        #endif
        return service.parser
    }

    #if DEBUG
    /// Isolated UI stores must never send test entries to a live provider.
    private struct UITestAIParser: TransactionLLMService {
        func parseTransaction(_ text: String, categories: [String], accounts: [String]) async throws -> ParsedTransaction {
            if text == "Offline" { throw URLError(.notConnectedToInternet) }
            if text == "Slow" {
                // A busy simulator must not complete the fixture before the cancel tap.
                while !Task.isCancelled { try await Task.sleep(for: .seconds(60)) }
                throw CancellationError()
            }
            guard let category = categories.first else { throw LLMError.emptyResponse }
            return ParsedTransaction(type: .expense, amount: 18.50, categoryName: category, note: text)
        }
    }
    #endif

    private var aiRecordContext: AIRecordContext? {
        currentLedger.map { AIRecordContext(ledger: $0, categories: store.categories, accounts: store.accounts) }
    }

    private func presentAIQuickRecordFailure(message: String, prompt: String) {
        failedAIQuickRecordPrompt = prompt
        aiQuickRecordFailureMessage = message
        isAIQuickRecordFailurePresented = true
    }

    private func saveAIRecordDraft(
        context: AIRecordContext,
        type: TransactionType,
        money: Money,
        category: NumiCore.Category?,
        account: Account?,
        targetAccount: Account?,
        occurredAt: Date,
        note: String
    ) -> Bool {
        guard !isLocked, !isBlurred, let accountID = account?.id else { return false }
        guard aiRecordContext == context else {
            aiRecordDraft = nil
            showToast(AIRecordContext.Failure.changed.message, isError: true)
            return false
        }
        let ledgerID = context.ledger.id
        do {
            _ = try store.createTransaction(
                type: type,
                amount: money,
                categoryID: type == .transfer ? nil : category?.id,
                accountID: accountID,
                targetAccountID: type == .transfer ? targetAccount?.id : nil,
                ledgerID: ledgerID,
                note: note,
                occurredAt: occurredAt,
                convertedAmountAtRecord: convertedAmountCapturedAtRecord(for: money, occurredAt: occurredAt)
            )
            alignHomeAnchorDate(to: occurredAt)
            let symbol = switch type {
            case .income: "+"
            case .expense: "-"
            case .transfer: ""
            }
            let categoryName = type == .transfer
                ? NumiLocalized.string("other.transfer")
                : (category?.localizedDisplayName ?? NumiLocalized.string("empty.no.category"))
            showToast(NumiLocalized.string(
                "error.ai.record.success",
                categoryName,
                symbol,
                isAmountDisplayHidden ? "••••" : money.formatted(locale: NumiLocalized.currentLocale)
            ))
            return true
        } catch {
            showToast(NumiLocalized.string("error.record.save.failed"), isError: true)
            return false
        }
    }

    private func showToast(_ message: String, isError: Bool = false) {
        aiRecordToast = NumiToastMessage(message, isError: isError)
    }

    private func consumePendingLanguageToastIfNeeded() {
        guard !pendingLanguageToastCode.isEmpty else { return }
        let languageName = NumiAppLanguage.displayName(for: pendingLanguageToastCode)
        pendingLanguageToastCode = ""
        showToast(NumiLocalized.string("language.switch.success", languageName))
    }

    private static func makeStore() throws -> SwiftDataBookkeepingStore {
        let environment = ProcessInfo.processInfo.environment
        if let storeID = environment["NUMI_UI_TEST_STORE_ID"], !storeID.isEmpty {
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("NumiUITests", isDirectory: true)
                .appendingPathComponent(storeID, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            return try SwiftDataBookkeepingStore(storeURL: directory.appendingPathComponent("Numi.store"))
        }
        if let storeID = environment["NUMI_DEV_STORE_ID"], !storeID.isEmpty {
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("NumiDevStores", isDirectory: true)
                .appendingPathComponent(storeID, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            return try SwiftDataBookkeepingStore(storeURL: directory.appendingPathComponent("Numi.store"))
        }
        let cloudSync = UserDefaults.standard.bool(forKey: "app.sync.icloudEnabled")
        if cloudSync {
            return try SwiftDataBookkeepingStore(enableCloudSync: true)
        }

        let fileManager = FileManager.default
        let legacyStoreURL = try appStoreDirectoryURL(fileManager: fileManager)
            .appendingPathComponent(SharedBookkeepingStoreLocation.storeFileName)

        if let sharedStoreURL = SharedBookkeepingStoreLocation.storeURL(fileManager: fileManager) {
            _ = try SharedBookkeepingStoreLocation.migrateLegacyStoreIfNeeded(
                legacyStoreURL: legacyStoreURL,
                sharedStoreURL: sharedStoreURL,
                fileManager: fileManager
            )
            return try SwiftDataBookkeepingStore(storeURL: sharedStoreURL)
        }

        // Keep the main app usable in environments without App Group entitlement.
        return try SwiftDataBookkeepingStore(storeURL: legacyStoreURL)
    }

    static func appStoreDirectoryURL(fileManager: FileManager) throws -> URL {
        let baseDirectory = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directory = baseDirectory.appendingPathComponent("Numi", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private static func makeFallbackStore() -> SwiftDataBookkeepingStore {
        do {
            let store = try SwiftDataBookkeepingStore(inMemory: true)
            try store.seedDefaultsIfNeeded()
            try seedDemoDataIfNeeded(store: store)
            return store
        } catch {
            fatalError("Unable to create in-memory fallback store: \(error)")
        }
    }

    private static func seedDemoDataIfNeeded(store: SwiftDataBookkeepingStore) throws {
        let environment = ProcessInfo.processInfo.environment
        #if DEBUG
        if let id = environment["NUMI_UI_TEST_STORE_ID"], !id.isEmpty,
           environment["NUMI_UI_TEST_PLAN_FIXTURE"] == "1" {
            try DemoDataSeeder.seedReminderPlans(into: store)
            return
        }
        #endif
        guard let profile = DemoDataSeeder.profile(from: environment) else { return }
        try DemoDataSeeder.seed(
            profile: profile,
            into: store,
            resetBeforeSeeding: DemoDataSeeder.shouldReset(from: environment)
        )
    }

    private var showsBottomActionAccessory: Bool {
        !isAddingRecord && !isTransactionSearchPresented && !isLocked && !isBlurred && !isAIRecordParsing
    }

    private var bottomAccessoryShouldBeHidden: Bool {
        isBottomAccessoryHiddenByPage || !showsBottomActionAccessory
    }

    private func reuseTransaction(_ record: NumiCore.Transaction, copyAmount: Bool) {
        guard record.ledgerID == currentLedger?.id,
              let draft = RecordShortcut.draft(from: record, copyAmount: copyAmount,
                                              categories: store.categories, accounts: store.accounts) else {
            showToast(NumiLocalized.string("record.shortcut.unavailable"), isError: true)
            return
        }
        entryDraft = draft
        isAddingRecord = true
    }

    private func offerSharedReceipt() {
        guard scenePhase == .active, !isLocked, !isBlurred, !batchPresented, !busyWithPresentation,
              currentLedger != nil, initializationError == nil, let receipt = ReceiptInbox.pending() else { return }
        sharedReceipt = receipt
        isAddingRecord = true
    }

    private func openQuickEntry() {
        let accounts = store.accounts
        let categories = store.categories
        let ledger = currentLedger
        let available = RecordShortcut.Availability(categories: categories, accounts: accounts)
        entryDraft = ledger.flatMap {
            store.latestExpense(for: $0.id, matching: available.canReuse)
        }.flatMap {
            RecordShortcut.draft(from: $0, copyAmount: false, categories: categories, accounts: accounts)
        } ?? categories.first { !$0.isHidden && $0.kind == .expense }.map {
            TransactionDraft(type: .expense, categoryID: $0.id,
                             amount: .zero(currencyCode: ledger?.currencyCode ?? defaultCurrencyCode))
        }
        isAddingRecord = true
    }

    private func saveConfirmation(_ saved: NumiCore.Transaction) -> some View {
        HStack(spacing: 12) {
            NumiCompanion(savedMoment.illustration, size: 44).id(saved.id)
            Text((companionEnabled ? savedMoment : .saved).title).font(NumiFont.bodyStrong)
                .accessibilityIdentifier("moment.saved")
            Button(NumiLocalized.string("record.undo")) {
                defer { undoableSave = nil }
                guard saved == transaction(id: saved.id) else { return }
                do { try store.softDeleteTransaction(id: saved.id) }
                catch { showToast(error.localizedDescription, isError: true) }
            }
            .foregroundStyle(NumiColor.accentDeep)
            .frame(minHeight: 44)
            .accessibilityIdentifier("action.undoSave")
        }
        .padding(.horizontal, 16)
        .numiCard(radius: NumiRadius.xl)
        .padding(.bottom, homeActionHeight > 0 ? 128 + homeActionHeight : 100)
        .animation(NumiMotion.press(reduce: reduceMotion), value: homeActionHeight)
        .transition(reduceMotion ? .identity : .scale(scale: 0.92).combined(with: .opacity))
        .accessibilityElement(children: .contain)
    }

    private var bottomNavigationBar: some View {
        NumiBottomNavigationBar(
            items: Tab.allCases.map {
                NumiBottomNavigationBar.Item(
                    id: $0.rawValue,
                    title: $0.title,
                    systemImage: $0.systemImage
                )
            },
            selectedID: selectedTab.rawValue,
            onSelect: { selectedID in
                guard let tab = Tab(rawValue: selectedID) else { return }
                if tab == .transactions {
                    let now = Date()
                    if let lastHomeTap, now.timeIntervalSince(lastHomeTap) < 0.5 { homeScrollRequest += 1 }
                    lastHomeTap = now
                } else {
                    lastHomeTap = nil
                }
                withAnimation(NumiMotion.feedback(reduce: reduceMotion)) {
                    selectedTab = tab
                }
            },
            trailingActionTitle: NumiLocalized.string( "common.newBill"),
            trailingActionSystemImage: "pencil",
            quickAction: openQuickEntry,
            trailingAction: {
                guard !isAddingRecord else { return }
                entryDraft = nil
                isAddingRecord = true
            }
        )
        .background(NumiColor.surfacePage)
        .background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear {
                        bottomAccessoryMeasuredHeight = proxy.size.height
                    }
                    .onChange(of: proxy.size.height) { _, newValue in
                        bottomAccessoryMeasuredHeight = newValue
                    }
            }
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }

    private func bottomAccessoryHiddenDistance(bottomSafeAreaInset: CGFloat) -> CGFloat {
        let measuredHeight = max(bottomAccessoryMeasuredHeight, NumiChromeMetrics.bottomAccessoryMinimumHeight)
        return measuredHeight + bottomSafeAreaInset + NumiChromeMetrics.bottomAccessoryHiddenAdditionalTravel
    }

    private func animateBottomAccessoryVisibility() {
        withAnimation(NumiMotion.feedback(reduce: reduceMotion)) {
            bottomAccessoryHiddenProgress = bottomAccessoryShouldBeHidden ? 1 : 0
        }
    }

}

private extension RootShellView {
    var blurOverlay: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()

            if isLocked {
                NumiLockScreen(isLocked: Binding(
                    get: { isLocked },
                    set: { newValue in
                        withAnimation(NumiMotion.panel(reduce: reduceMotion)) {
                            isLocked = newValue
                            if !newValue {
                                isBlurred = false
                            }
                        }
                    }
                ))
            } else {
                VStack(spacing: NumiSpacing.s4) {
                    PicnicIcon(name: "hidden", size: 48)
                        .foregroundStyle(NumiColor.textSecondary)

                    Text(NumiLocalized.string("security.app.blurred"))
                        .font(NumiFont.bodyStrong)
                        .foregroundStyle(NumiColor.textPrimary)
                }
            }
        }
    }

    func authenticateUser(completion: @escaping (Bool) -> Void) {
        let context = LAContext()
        var error: NSError?

        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) {
            let reason = NumiLocalized.string( "security.verify.to.unlock")
            context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) { success, _ in
                DispatchQueue.main.async {
                    completion(success)
                }
            }
        } else if context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) {
            let reason = NumiLocalized.string( "security.verify.to.unlock")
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
}

private struct ShareSheetPayload: Identifiable {
    let id = UUID()
    let text: String
}

private struct RecordRoute: Identifiable {
    let transaction: NumiCore.Transaction
    var editImmediately = false
    var id: UUID { transaction.id }
}

/// One presentation stays attached to the screen that opened the record.
private struct RecordPanel: View {
    let route: RecordRoute
    @ObservedObject var store: SwiftDataBookkeepingStore
    let history: ExchangeRateHistory
    let saveEdit: (NumiCore.Transaction) -> EditRecordView.SaveAction
    var didSave: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var editingRecord: NumiCore.Transaction?

    var body: some View {
        let editor = route.editImmediately || editingRecord != nil
        let rows = editor ? [] : store.visibleTransactions(for: route.transaction.ledgerID)
        let record = rows.first { $0.id == route.id } ?? route.transaction
        let expanded = editor || typeSize.isAccessibilitySize || record.splitID != nil ||
            record.pendingRefund == true || record.reimbursementID != nil
        let currency = store.ledgers.first { $0.id == record.ledgerID }?.currencyCode
        let foreign = currency != nil && currency != record.amount.currencyCode && record.type != .transfer
        let compactHeight: CGFloat = 48 + (foreign ? 490 : (record.type == .transfer ? 416 : 384)) + (record.type == .expense && record.loanID == nil ? 116 : 0)
        let transition: AnyTransition = reduceMotion ? .identity : .opacity.combined(with: .offset(y: 12))
        Group {
            if editor {
                let original = editingRecord ?? record
                EditRecordView(transaction: original, categories: store.categories, accounts: store.accounts,
                               onCancel: {
                    if route.editImmediately { dismiss() } else { editingRecord = nil }
                }, onSave: { type, money, category, account, target, date, note in
                    try saveEdit(original)(type, money, category, account, target, date, note)
                    didSave()
                })
                .transition(transition)
            } else {
                RecordDetailView(transaction: record, categories: store.categories, accounts: store.accounts,
                                 ledgerCurrency: currency, history: history,
                                 onConversion: { expected, code, amount in
                                     try store.setLedgerConversion(amount, for: expected, ledgerCurrency: code)
                                     didSave()
                                 },
                                 collectionRecords: rows, onCollection: { try store.updateCollection(expenseID: record.id, action: $0) },
                                 planReceipt: PlanReceipt(record: record, subscriptions: store.subscriptions,
                                    plans: store.installmentPlans, periods: store.installmentPeriods,
                                    ledgers: store.ledgers, records: rows),
                                 extras: RecordExtrasActions(load: { try store.proofPages(for: $0) },
                                     save: { expected, original, tags, pages in
                                         try store.saveExtras(for: expected, original: original, tags: tags, pages: pages)
                                         didSave()
                                     }),
                                 onClose: { dismiss() }, onEdit: { editingRecord = record })
                    .transition(transition)
            }
        }
        .animation(NumiMotion.panel(reduce: reduceMotion), value: editor)
        .presentationDetents(expanded ? [.large] : [.height(compactHeight), .large])
        .presentationDragIndicator(.visible)
    }
}

private struct LedgerSearchPage: View {
    @ObservedObject var store: SwiftDataBookkeepingStore
    let ledger: Ledger?
    let history: ExchangeRateHistory
    let initialFilter: TransactionSearchFilter
    let saveEdit: (NumiCore.Transaction) -> EditRecordView.SaveAction
    @State private var recordRoute: RecordRoute?
    @Environment(\.locale) private var locale
    @State private var rows: [TransactionSearchRow] = []
    @State private var loaded: Load?
    @State private var savedID: UUID?
    @State private var loading = true
    @State private var failed = false
    @State private var retry = 0

    private struct Load: Equatable {
        let ledgerID: UUID?
        let revision: Int
        let locale: Locale
        let retry: Int

        func follows(_ previous: Load?) -> Bool {
            guard let previous else { return false }
            return ledgerID == previous.ledgerID && locale == previous.locale && retry == previous.retry
                && revision == previous.revision + 1
        }
    }

    var body: some View {
        let categories = store.categories
        let accounts = store.accounts
        let load = Load(ledgerID: ledger?.id, revision: store.changeRevision, locale: locale, retry: retry)
        TransactionSearchView(rows: rows, categories: categories, accounts: accounts,
                              ledgerID: ledger?.id, currency: ledger?.currencyCode, history: history, initialFilter: initialFilter, loading: loading) { transaction in
            recordRoute = RecordRoute(transaction: transaction)
        }
        .numiSheet(item: $recordRoute) { route in
            RecordPanel(route: route, store: store, history: history, saveEdit: saveEdit) {
                savedID = route.id
            }
        }
        .task(id: load) {
            guard let ledgerID = load.ledgerID else {
                rows = []
                loading = false
                loaded = nil
                return
            }
            let builder = TransactionListBuilder(categories: categories, accounts: accounts)
            let editedID = savedID
            savedID = nil
            loading = true
            defer { if !Task.isCancelled { loading = false } }
            do {
                if let editedID, load.follows(loaded), let edited = store.visibleTransaction(id: editedID),
                   edited.ledgerID == ledgerID, let result = try await builder.applyingEdit(edited, to: rows) {
                    try Task.checkCancellation()
                    rows = result
                } else {
                    rows = []
                    let records = try await store.transactionHistory(for: ledgerID)
                    try Task.checkCancellation()
                    let result = try await builder.prepareSearchRows(records)
                    try Task.checkCancellation()
                    rows = result
                }
                loaded = load
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
        .numiPrompt(
            NumiLocalized.string("search.load.failed"), isPresented: $failed,
            confirm: NumiLocalized.string("search.load.retry"), icon: "alert",
            action: { retry += 1 }
        )
    }
}
