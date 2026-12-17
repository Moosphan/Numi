import SwiftUI
import NumiCore

public struct BudgetCardModel: Identifiable, Equatable {
    public let id: UUID
    public let persistedBudgetID: UUID?
    public let cycle: BudgetCycle
    public let primary: Bool
    public let period: BudgetPeriod
    public let amount: Money
    public let spent: Money
    public let status: BudgetStatus
    public let isEnabled: Bool
    public let isRolloverEnabled: Bool
    public let carriedOverAmount: Money
    public let categoryID: UUID?
    public let accountID: UUID?
    public let scopeName: String?
    public let outlook: BudgetOutlook?
    let unavailable: Bool

    public init(
        period: BudgetPeriod,
        amount: Money,
        spent: Money,
        status: BudgetStatus,
        isEnabled: Bool,
        isRolloverEnabled: Bool = false,
        carriedOverAmount: Money? = nil,
        id: UUID = UUID(),
        persistedBudgetID: UUID? = nil,
        categoryID: UUID? = nil,
        accountID: UUID? = nil,
        scopeName: String? = nil,
        outlook: BudgetOutlook? = nil,
        unavailable: Bool = false, cycle: BudgetCycle = .init(), primary: Bool = false
    ) {
        self.cycle = cycle
        self.primary = primary
        self.period = period
        self.amount = amount
        self.spent = spent
        self.status = status
        self.isEnabled = isEnabled
        self.isRolloverEnabled = isRolloverEnabled
        self.carriedOverAmount = carriedOverAmount ?? .zero(currencyCode: amount.currencyCode)
        self.id = id
        self.persistedBudgetID = persistedBudgetID
        self.categoryID = categoryID
        self.accountID = accountID
        self.scopeName = scopeName
        self.outlook = outlook
        self.unavailable = unavailable
    }

    public static func defaultID(for period: BudgetPeriod) -> UUID {
        switch period {
        case .fortnight: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!
        case .trip, .holiday: UUID()
        case .week: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        case .month: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
        }
    }

    public var availableAmount: Money {
        (try? amount.adding(carriedOverAmount)) ?? amount
    }
}

public struct PlansView: View {
    @Environment(\.privacyAmountDisplayPolicy) private var privacyAmountDisplayPolicy
    @AppStorage("plans.forecast.horizon.days") private var forecastHorizonDays = PlanForecastHorizon.thirtyDays.rawValue
    @ObservedObject private var membership = MembershipController.shared
    @ObservedObject private var themeController = NumiThemeController.shared
    @Binding private var openUpcoming: Bool
    @Binding private var reminderTarget: PlanReminderID?
    @State private var editingDraft: BudgetDraft?
    @State private var statusFilter: Subscription.Status?
    @State private var proposal: Subscription?
    private let settlements: SettlementActions?
    private let calendarActions: FinancialActions?
    private let calendarRecords: (DateInterval) -> [NumiCore.Transaction]
    private let historyRevision: Int
    private let history: () -> [NumiCore.Transaction]
    @State private var showAddSubscription = false
    @State private var showAddInstallment = false
    @State private var editingSubscription: Subscription?
    @State private var editingInstallment: InstallmentPlan?
    @State private var selectedSubscription: Subscription?
    @State private var selectedInstallmentPlan: InstallmentPlan?
    @State private var pendingDeleteSubscription: Subscription?
    @State private var pendingSkipSubscription: Subscription?
    @State private var pendingDeleteInstallment: InstallmentPlan?
    @State private var membershipPaywallContext: MembershipPaywallContext?

    private let charges: (UUID) -> [NumiCore.Transaction]?
    private let openCharge: (UUID) -> Void
    @AppStorage("app.subscription.requiresConfirmation") private var globalConfirmation = false
    private let allowance: MonthlyAllowance?
    private let expenses: [NumiCore.Transaction]
    private let link: (UpcomingPlanCashflowItem, UUID) -> Void
    private let purchaseWish: (Wish, UUID, UUID) -> Bool
    private let ledger: Ledger?
    private let unassignedSubscriptions: [Subscription]
    private let unassignedPlans: [InstallmentPlan]
    private let budgets: [BudgetCardModel]
    private let subscriptions: [Subscription]
    private let installmentPlans: [InstallmentPlan]
    private let installmentPeriods: [InstallmentPeriod]
    private let categories: [NumiCore.Category]
    private let accounts: [Account]
    private let defaultCurrencyCode: String
    private let onSaveBudget: (BudgetSetting, Bool) throws -> Void
    private let onDeleteBudget: (UUID) throws -> Void
    private let onAddSubscription: (Subscription) -> Void
    private let onUpdateSubscription: (Subscription) -> Void
    private let onDeleteSubscription: (UUID) -> Void
    private let onSkipSubscriptionBilling: (UUID) -> Void
    private let onRecordSubscriptionBilling: (Subscription) -> Void
    private let onAddInstallmentPlan: (InstallmentPlan) -> Void
    private let onUpdateInstallmentPlan: (InstallmentPlan) -> Void
    private let onDeleteInstallmentPlan: (UUID) -> Void
    private let onUpdateInstallmentPeriod: (InstallmentPeriod) -> Void
    private let onRecordInstallmentPayment: (InstallmentPeriod, Date) -> Void
    private let onSettleInstallmentPlan: (InstallmentPlan) -> Void
    private let onSkipInstallmentPeriod: (InstallmentPeriod) -> Void

    public init(
        budgets: [BudgetCardModel],
        openUpcoming: Binding<Bool> = .constant(false),
        reminderTarget: Binding<PlanReminderID?> = .constant(nil),
        settlements: SettlementActions? = nil,
        calendarActions: FinancialActions? = nil,
        calendarRecords: @escaping (DateInterval) -> [NumiCore.Transaction] = { _ in [] },
        historyRevision: Int = 0,
        history: @escaping () -> [NumiCore.Transaction] = { [] },
        charges: @escaping (UUID) -> [NumiCore.Transaction]? = { _ in [] },
        openCharge: @escaping (UUID) -> Void = { _ in },
        allowance: MonthlyAllowance? = nil,
        expenses: [NumiCore.Transaction] = [],
        link: @escaping (UpcomingPlanCashflowItem, UUID) -> Void = { _, _ in },
        ledger: Ledger? = nil, ledgers: [Ledger] = [],
        purchaseWish: @escaping (Wish, UUID, UUID) -> Bool = { _, _, _ in false },
        subscriptions: [Subscription] = [],
        installmentPlans: [InstallmentPlan] = [],
        installmentPeriods: [InstallmentPeriod] = [],
        categories: [NumiCore.Category] = [],
        accounts: [Account] = [],
        defaultCurrencyCode: String = "CNY",
        onSaveBudget: @escaping (BudgetSetting, Bool) throws -> Void = { _, _ in },
        onDeleteBudget: @escaping (UUID) throws -> Void = { _ in },
        onAddSubscription: @escaping (Subscription) -> Void = { _ in },
        onUpdateSubscription: @escaping (Subscription) -> Void = { _ in },
        onDeleteSubscription: @escaping (UUID) -> Void = { _ in },
        onSkipSubscriptionBilling: @escaping (UUID) -> Void = { _ in },
        onRecordSubscriptionBilling: @escaping (Subscription) -> Void = { _ in },
        onAddInstallmentPlan: @escaping (InstallmentPlan) -> Void = { _ in },
        onUpdateInstallmentPlan: @escaping (InstallmentPlan) -> Void = { _ in },
        onDeleteInstallmentPlan: @escaping (UUID) -> Void = { _ in },
        onUpdateInstallmentPeriod: @escaping (InstallmentPeriod) -> Void = { _ in },
        onRecordInstallmentPayment: @escaping (InstallmentPeriod, Date) -> Void = { _, _ in },
        onSettleInstallmentPlan: @escaping (InstallmentPlan) -> Void = { _ in },
        onSkipInstallmentPeriod: @escaping (InstallmentPeriod) -> Void = { _ in }
    ) {
        _openUpcoming = openUpcoming
        _reminderTarget = reminderTarget
        self.budgets = budgets
        self.settlements = settlements
        self.calendarActions = calendarActions
        self.calendarRecords = calendarRecords
        self.historyRevision = historyRevision
        self.history = history
        self.charges = charges
        self.openCharge = openCharge
        self.allowance = allowance
        self.expenses = expenses
        self.link = link
        self.purchaseWish = purchaseWish
        self.ledger = ledger
        let valid = Set(ledgers.map(\.id))
        func unassigned(_ id: UUID?) -> Bool {
            guard ledger != nil else { return false }
            return id.map { !valid.contains($0) } ?? (valid.count > 1)
        }
        self.unassignedSubscriptions = subscriptions.filter { unassigned($0.ledgerID) }
        self.unassignedPlans = installmentPlans.filter { unassigned($0.ledgerID) }
        self.subscriptions = subscriptions.filter { !unassigned($0.ledgerID) && ($0.ledgerID ?? ledger?.id) == ledger?.id }
        self.installmentPlans = installmentPlans.filter { !unassigned($0.ledgerID) && ($0.ledgerID ?? ledger?.id) == ledger?.id }
        self.installmentPeriods = installmentPeriods
        self.categories = categories
        self.accounts = accounts
        self.defaultCurrencyCode = defaultCurrencyCode
        self.onSaveBudget = onSaveBudget
        self.onDeleteBudget = onDeleteBudget
        self.onUpdateSubscription = onUpdateSubscription
        self.onAddSubscription = onAddSubscription
        self.onDeleteSubscription = onDeleteSubscription
        self.onSkipSubscriptionBilling = onSkipSubscriptionBilling
        self.onRecordSubscriptionBilling = onRecordSubscriptionBilling
        self.onAddInstallmentPlan = onAddInstallmentPlan
        self.onUpdateInstallmentPlan = onUpdateInstallmentPlan
        self.onDeleteInstallmentPlan = onDeleteInstallmentPlan
        self.onUpdateInstallmentPeriod = onUpdateInstallmentPeriod
        self.onRecordInstallmentPayment = onRecordInstallmentPayment
        self.onSettleInstallmentPlan = onSettleInstallmentPlan
        self.onSkipInstallmentPeriod = onSkipInstallmentPeriod
    }

    public var body: some View {
        NumiBottomAccessoryTrackingScrollView(accessibilityIdentifier: "scroll.plansHome") {
            VStack(alignment: .leading, spacing: NumiSpacing.s5) {
                if let monthlyBudget {
                    BudgetProgressCard(
                        model: monthlyBudget,
                        style: .hero,
                        accessibilityIdentifier: "plans.hero.monthBudget",
                        flexible: allowance
                    ) {
                        editingDraft = BudgetDraft(model: monthlyBudget)
                    }
                } else {
                    NumiPicnicHeader(scene: .savings) {
                        Text(NumiLocalized.string("budget.title")).font(NumiFont.title)
                            .foregroundStyle(NumiColor.textPrimary)
                    }
                }
                if let allowance {
                    AllowanceCard(model: allowance, expenses: expenses, link: link)
                }
                if let ledger {
                    ForEach(unassignedSubscriptions) { sub in
                        assignButton(sub.name, ledger: ledger, currency: sub.amount.currencyCode) {
                            var copy = sub
                            copy.ledgerID = ledger.id
                            onUpdateSubscription(copy)
                        }
                    }
                    ForEach(unassignedPlans) { plan in
                        assignButton(plan.name, ledger: ledger, currency: plan.totalAmount.currencyCode) {
                            var copy = plan
                            copy.ledgerID = ledger.id
                            onUpdateInstallmentPlan(copy)
                        }
                    }
                }
                if let ledger, let calendarActions {
                    VStack(spacing: 0) {
                        calendarLink(ledger, calendarActions)
                        if let settlements {
                            NumiInsetDivider(leadingInset: 58, trailingInset: 14)
                            NavigationLink {
                                SettlementsView(ledger: ledger, accounts: accounts, categories: categories,
                                                revision: historyRevision, actions: settlements, open: openCharge).id(ledger.id)
                            } label: {
                                planLink("settle", icon: "arrow.left.arrow.right")
                            }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("settle.entry")
                        }
                    }.numiCard()
                }
                budgetOverviewSection
                cashflowForecastSection
                subscriptionsSection
                installmentsSection
                if let ledger {
                    WishList(ledger: ledger, accounts: accounts, categories: categories, purchase: purchaseWish)
                        .id(LedgerBackup.wishesKey(ledger.id))
                    SavingsCard(ledger: ledger, accounts: accounts).id(ledger.id)
                }
            }
            .padding(NumiSpacing.s5)
            .padding(.bottom, 96)
        }
        .background(NumiColor.surfacePage)
        .navigationTitle(NumiLocalized.string("tab.plans"))
        .modifier(LargeTitleNavigationChrome())
        .task {
            if let target = reminderTarget {
                reminderTarget = nil
                switch target {
                case .subscription(let id):
                    selectedSubscription = subscriptions.first { $0.id == id && $0.isEnabled }
                case .installment(let id):
                    selectedInstallmentPlan = installmentPlans.first { $0.id == id }
                }
                return
            }
            guard openUpcoming else { return }
            openUpcoming = false
            let calendar = Calendar(identifier: .gregorian)
            guard let next = UpcomingPlanCashflowForecast.nextPayment(
                subscriptions: subscriptions, plans: installmentPlans, periods: installmentPeriods,
                currencyCode: defaultCurrencyCode, now: Date(), calendar: calendar
            ), let id = next.sourceID else { return }
            switch next.kind {
            case .subscription: selectedSubscription = subscriptions.first { $0.id == id }
            case .installment:
                let planID = installmentPeriods.first { $0.id == id }?.planID
                selectedInstallmentPlan = installmentPlans.first { $0.id == planID }
            }
        }
        .navigationDestination(item: $selectedSubscription) { selected in
            let sub = subscriptions.first { $0.id == selected.id } ?? selected
            SubscriptionDetailView(
                subscription: sub,
                charges: charges(sub.id),
                openCharge: openCharge,
                recordDue: { onRecordSubscriptionBilling(sub) },
                categories: categories,
                accounts: accounts,
                onEdit: {
                    selectedSubscription = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        editingSubscription = sub
                    }
                },
                onDelete: {
                    onDeleteSubscription(sub.id)
                    selectedSubscription = nil
                }
            )
        }
        .navigationDestination(item: $selectedInstallmentPlan) { plan in
            let periods = installmentPeriods.filter { $0.planID == plan.id }
            InstallmentDetailView(
                plan: plan,
                periods: periods,
                openCharge: openCharge,
                categories: categories,
                accounts: accounts,
                onUpdatePeriod: onUpdateInstallmentPeriod,
                onRecordPayment: onRecordInstallmentPayment,
                onSettlePlan: onSettleInstallmentPlan,
                onSkipPeriod: onSkipInstallmentPeriod,
                onEdit: {
                    selectedInstallmentPlan = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        editingInstallment = plan
                    }
                },
                onDelete: {
                    onDeleteInstallmentPlan(plan.id)
                    selectedInstallmentPlan = nil
                }
            )
        }
        .toolbar {
            ToolbarItem(placement: .trailingBar) {
                Menu {
                    Button {
                        startAddingAdvancedBudget()
                    } label: {
                        Label(NumiLocalized.string("budget.add.advanced"), picnicSymbol: "chart.bar.doc.horizontal")
                    }
                    .accessibilityIdentifier("action.addBudget")
                    Button {
                        startAddingSubscription()
                    } label: {
                        Label(NumiLocalized.string("subscription.add"), picnicSymbol: "repeat")
                    }
                    .accessibilityIdentifier("action.addSubscription")
                    Button {
                        startAddingInstallment()
                    } label: {
                        Label(NumiLocalized.string("installment.add"), picnicSymbol: "creditcard")
                    }
                    .accessibilityIdentifier("action.addInstallment")
                } label: {
                    NumiSymbol(systemName: "plus", size: 23)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(NumiLocalized.string("common.add"))
                .accessibilityIdentifier("action.addPlan")
            }
        }
        .numiSheet(item: $editingDraft) { draft in
            BudgetFormView(
                draft: draft,
                categories: categories,
                accounts: accounts,
                otherBudgets: budgets.filter { $0.id != draft.id },
                suggestions: draft.requiresScope ? RecordTags.suggestions(history()) : [],
                onDelete: onDeleteBudget
            ) { saved in
                guard let ledger, let amount = try? Money(decimalString: saved.amountText, currencyCode: saved.currencyCode)
                else { throw CocoaError(.coderInvalidValue) }
                let value = BudgetSetting(id: saved.persistedBudgetID ?? UUID(), period: saved.period, amount: amount,
                    isEnabled: saved.isEnabled, isRolloverEnabled: saved.rollover, ledgerID: ledger.id,
                    categoryID: saved.categoryID, accountID: saved.accountID, cycle: saved.cycle)
                try onSaveBudget(value, saved.persistedBudgetID == nil)
            }
            .presentationDetents([.large])
        }
        .numiSheet(isPresented: $showAddSubscription) {
            SubscriptionFormView(categories: categories, accounts: accounts, defaultCurrencyCode: defaultCurrencyCode,
                                 proposal: proposal, creation: subscriptionRequest) { sub in
                var copy = sub
                copy.ledgerID = ledger?.id
                statusFilter = nil
                onAddSubscription(copy)
                showAddSubscription = false
            }
            .presentationDetents([.large])
        }
        .numiSheet(isPresented: $showAddInstallment) {
            InstallmentFormView(categories: categories, accounts: accounts, defaultCurrencyCode: defaultCurrencyCode,
                                 creation: installmentRequest) { plan in
                var copy = plan
                copy.ledgerID = ledger?.id
                onAddInstallmentPlan(copy)
                showAddInstallment = false
            }
            .presentationDetents([.large])
        }
        .numiSheet(item: $editingSubscription) { sub in
            SubscriptionFormView(
                categories: categories,
                accounts: accounts,
                defaultCurrencyCode: defaultCurrencyCode,
                existing: sub
            ) { updated in
                onUpdateSubscription(updated)
                editingSubscription = nil
            }
            .presentationDetents([.large])
        }
        .numiSheet(item: $editingInstallment) { plan in
            InstallmentFormView(
                categories: categories,
                accounts: accounts,
                defaultCurrencyCode: defaultCurrencyCode,
                existing: plan,
                minimumCount: plan.minimumPeriodCount(in: installmentPeriods)
            ) { updated in
                onUpdateInstallmentPlan(updated)
                editingInstallment = nil
            }
            .presentationDetents([.large])
        }
        .membershipPaywall(context: $membershipPaywallContext)
    }

    private func assignButton(_ name: String, ledger: Ledger, currency: String,
                              action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s2) {
            Text(name + " · " + currency).font(NumiFont.bodyStrong)
            Button(NumiLocalized.string("nm.claim", ledger.name), action: action)
                .disabled(currency != ledger.currencyCode)
        }.padding(NumiSpacing.s3).numiCard()
    }

    private func paymentSource(_ accountID: UUID?) -> some View {
        let account = accounts.first { $0.id == accountID && !$0.isHidden }
        return Text([ledger?.name, account?.localizedDisplayName ?? NumiLocalized.string("nm.unavailable")]
            .compactMap { $0 }.joined(separator: " · "))
            .font(NumiFont.caption).foregroundStyle(NumiColor.textSecondary)
    }

    private var budgetOverviewSection: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            PlanSectionHeader(
                title: NumiLocalized.string( "budget.title"),
                trailingText: secondaryBudgets.isEmpty ? NumiLocalized.string("budget.no.other") : NumiLocalized.string("budget.count", secondaryBudgets.count),
                accessibilityIdentifier: "plans.section.budgetOverview"
            )

            ForEach(secondaryBudgets) { budget in
                BudgetProgressCard(model: budget, style: .regular, accessibilityIdentifier: nil) {
                    editingDraft = BudgetDraft(model: budget)
                }
            }
        }
    }

    @State private var nextWeekOnly = false

    private var cashflowForecastSection: some View {
        let today = Calendar.current.startOfDay(for: Date())
        let days = nextWeekOnly ? 7 : forecastHorizon.rawValue
        let end = Calendar.current.date(byAdding: .day, value: days, to: today) ?? today

        return VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            PlanSectionHeader(
                title: NumiLocalized.string("plans.forecast.title.days", Int64(days)),
                trailingText: "Pro",
                accessibilityIdentifier: "plans.section.cashflowForecast"
            )

            switch membership.decision(for: .openAdvancedPlans) {
            case .granted:
                let forecast = UpcomingPlanCashflowForecast.make(
                    subscriptions: subscriptions,
                    installmentPlans: installmentPlans,
                    installmentPeriods: installmentPeriods,
                    from: today,
                    through: Date(timeIntervalSinceReferenceDate: end.timeIntervalSinceReferenceDate.nextDown),
                    currencyCode: defaultCurrencyCode
                )
                VStack(alignment: .leading, spacing: NumiSpacing.s3) {
                    NumiTabs(selection: $nextWeekOnly, values: [true, false], prefix: "forecast.week.") { week in
                        NumiLocalized.string("pace.days", week ? 7 : forecastHorizon.rawValue)
                    }
                    Label(NumiLocalized.string("plans.forecast.total", defaultCurrencyCode), picnicSymbol: "calendar.badge.clock")
                        .font(NumiFont.caption)
                        .foregroundStyle(NumiColor.textSecondary)
                    Text(forecast.total.map { privacyAmountDisplayPolicy.display($0) } ?? (privacyAmountDisplayPolicy.isHidden ? PrivacyAmountDisplayPolicy.placeholder : "—"))
                        .font(NumiFont.title)
                        .foregroundStyle(NumiColor.textPrimary)
                    if forecast.excludedCurrencyItemCount > 0 && !forecast.items.isEmpty {
                        Label(NumiLocalized.string("plans.forecast.excluded", Int64(forecast.excludedCurrencyItemCount)), picnicSymbol: "exclamationmark.triangle.fill")
                            .font(NumiFont.caption)
                            .foregroundStyle(NumiColor.negativeText)
                    }
                    Text(NumiLocalized.string("plans.forecast.detail"))
                        .font(NumiFont.caption)
                        .foregroundStyle(NumiColor.textSecondary)

                    if forecast.items.isEmpty {
                        if forecast.excludedCurrencyItemCount > 0 {
                            Text(NumiLocalized.string(
                                "plans.forecast.excluded.only.days",
                                Int64(days),
                                Int64(forecast.excludedCurrencyItemCount),
                                defaultCurrencyCode
                            ))
                            .font(NumiFont.bodySmall)
                            .foregroundStyle(NumiColor.textSecondary)
                        } else {
                            Text(NumiLocalized.string("plans.forecast.empty"))
                                .font(NumiFont.bodySmall)
                                .foregroundStyle(NumiColor.textSecondary)
                        }
                    } else {
                        ForEach(forecast.items.prefix(nextWeekOnly ? forecast.items.count : 3)) { item in
                            HStack(spacing: NumiSpacing.s2) {
                                PlanSymbolBadge(iconName: item.kind == .subscription ? "repeat" : "creditcard",
                                                logo: item.logo, size: 28)
                                Text(item.title)
                                    .font(NumiFont.bodySmall)
                                    .foregroundStyle(NumiColor.textPrimary)
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(item.dueDate.numiFormatted(.dateTime.month().day()))
                                        .font(NumiFont.caption)
                                        .foregroundStyle(NumiColor.textTertiary)
                                    Text(privacyAmountDisplayPolicy.display(item.amount))
                                        .font(NumiFont.bodySmall)
                                        .foregroundStyle(NumiColor.textPrimary)
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }

                        if !nextWeekOnly && forecast.items.count > 3 {
                            Text(NumiLocalized.string(
                                "plans.forecast.showing.nearest",
                                Int64(forecast.items.count),
                                Int64(3)
                            ))
                            .font(NumiFont.caption)
                            .foregroundStyle(NumiColor.textSecondary)
                        }

                    }
                }
                .padding(NumiSpacing.s4)
                .numiCard()
            case .blocked(let context):
                Button {
                    membershipPaywallContext = context
                } label: {
                    HStack(spacing: NumiSpacing.s3) {
                        PlanSymbolBadge(iconName: "calendar.badge.clock", tint: NumiColor.accentDeep, background: NumiColor.iconBackground, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(NumiLocalized.string("plans.forecast.locked"))
                                .font(NumiFont.bodyStrong)
                                .foregroundStyle(NumiColor.textPrimary)
                            Text(NumiLocalized.string("plans.forecast.detail"))
                                .font(NumiFont.caption)
                                .foregroundStyle(NumiColor.textSecondary)
                        }
                        Spacer()
                        NumiSymbol(systemName: "lock.fill", size: 22)
                            .foregroundStyle(NumiColor.textTertiary)
                    }
                    .padding(NumiSpacing.s4)
                    .numiCard()
                }
                .buttonStyle(NumiPressStyle())
                .accessibilityLabel("\(NumiLocalized.string("plans.forecast.locked")). \(NumiLocalized.string("plans.forecast.detail"))")
                .accessibilityHint(NumiLocalized.string("theme.requires.pro.hint"))
            }
        }
    }

    private var forecastHorizon: PlanForecastHorizon {
        PlanForecastHorizon.resolve(rawValue: forecastHorizonDays)
    }

    private func forecastHorizonTitle(for horizon: PlanForecastHorizon) -> String {
        NumiLocalized.string("plans.forecast.horizon.\(horizon.rawValue)")
    }

    private func calendarLink(_ ledger: Ledger, _ actions: FinancialActions) -> some View {
        NavigationLink {
            FinancialCalendarView(ledger: ledger, actions: actions, subscriptions: subscriptions, plans: installmentPlans,
                periods: installmentPeriods, accounts: accounts, categories: categories, revision: historyRevision,
                records: calendarRecords) { target in
                switch target {
                case .record(let id): openCharge(id)
                case .subscription(let id): selectedSubscription = subscriptions.first { $0.id == id }
                case .installment(let id): selectedInstallmentPlan = installmentPlans.first { $0.id == id }
                case .recurring: break
                }
            }.id(ledger.id)
        } label: {
            planLink("flow", icon: "calendar.badge.clock")
        }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("flow.open")
    }

    private func planLink(_ key: String, icon: String) -> some View {
        HStack {
            PlanSymbolBadge(iconName: icon)
            VStack(alignment: .leading, spacing: 3) {
                Text(NumiLocalized.string(key + ".title")).font(NumiFont.bodyStrong)
                Text(NumiLocalized.string(key + ".subtitle")).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
            }
            Spacer()
            NumiSymbol(systemName: "chevron.right", size: 16)
        }.foregroundStyle(NumiColor.textPrimary).padding(14).contentShape(Rectangle())
    }

    private var subscriptionsSection: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            PlanSectionHeader(
                title: NumiLocalized.string( "subscription.title"),
                trailingText: nil,
                accessibilityIdentifier: "plans.section.subscriptions"
            )

            if let ledger {
                SubscriptionCenter(plans: subscriptions, ledger: ledger, revision: historyRevision, records: history, filter: $statusFilter) {
                    startAddingSubscription(proposal: $0)
                }.id(ledger.id)
            }
            MembershipLimitNotice(request: subscriptionRequest)

            if subscriptions.isEmpty {
                PlanEmptyStateCard(
                    iconName: "repeat",
                    title: NumiLocalized.string( "subscription.empty.title"),
                    message: NumiLocalized.string( "subscription.add.desc"),
                    accessibilityIdentifier: "plans.empty.subscriptions",
                    actionTitle: NumiLocalized.string("subscription.add"),
                    actionAccessibilityIdentifier: "action.addSubscription.empty",
                    action: { startAddingSubscription() }
                )
            } else {
                let filtered = subscriptions.filter { statusFilter == nil || $0.status() == statusFilter }
                if filtered.isEmpty { Text(NumiLocalized.string("renew.none")).font(NumiFont.bodySmall) }
                ForEach(filtered) { sub in
                    subscriptionRow(sub)
                }
            }
        }
    }

    private func subscriptionRow(_ sub: Subscription) -> some View {
        Button {
            selectedSubscription = sub
        } label: {
            HStack(spacing: NumiSpacing.s3) {
                PlanSymbolBadge(
                    iconName: "repeat", logo: sub.logo,
                    tint: sub.isEnabled ? NumiColor.accentDeep : NumiColor.textTertiary,
                    background: sub.isEnabled ? NumiColor.iconBackground : NumiColor.surfaceCardSubtle,
                    size: 36
                )

                VStack(alignment: .leading, spacing: 2) {
                    paymentSource(sub.accountID)
                    Text(sub.name)
                        .font(NumiFont.bodyStrong)
                        .foregroundStyle(sub.isEnabled ? NumiColor.textPrimary : NumiColor.textTertiary)
                    let priceLabel = sub.terms?.nextPrice == nil ? sub.billingCycleLabel : NumiLocalized.string("renew.next")
                    Text("\(priceLabel) · \(privacyAmountDisplayPolicy.display(sub.nextPrice))")
                        .font(NumiFont.bodySmall)
                        .foregroundStyle(NumiColor.textSecondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    let awaiting = sub.scheduled(sub.nextBillingDate) && sub.nextBillingDate <= Date() && sub.requiresConfirmation(global: globalConfirmation)
                    let state = sub.status()
                    Text(NumiLocalized.string(state == .active ? (awaiting ? "plan.dueNow" : "subscription.next.billing") : "renew." + state.rawValue))
                        .font(NumiFont.caption)
                        .foregroundStyle(NumiColor.textTertiary)
                    if sub.scheduled(sub.nextBillingDate) {
                        Text(sub.nextBillingDate.numiFormatted(.dateTime.month().day()))
                            .font(NumiFont.bodySmall)
                            .foregroundStyle(NumiColor.textPrimary)
                    }
                }
            }
            .padding(NumiSpacing.s4)
            .numiCard()
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityIdentifier("plans.subscription.\(sub.id.uuidString)")
        .contextMenu {
            Button {
                selectedSubscription = sub
            } label: {
                Label(NumiLocalized.string("subscription.detail"), picnicSymbol: "info.circle")
            }

            Button {
                editingSubscription = sub
            } label: {
                Label(NumiLocalized.string("common.edit"), picnicSymbol: "square.and.pencil")
            }

            if sub.status() != .cancelled && sub.status() != .expired {
                let pause = sub.status() != .paused
                Button {
                    var updated = sub
                    updated.terms?.resumeOn = nil
                    if pause { updated.isEnabled = false } else { updated.resume(on: Date()) }
                    onUpdateSubscription(updated)
                } label: {
                    Label(NumiLocalized.string(pause ? "subscription.pause" : "subscription.resume"),
                          picnicSymbol: pause ? "pause.circle" : "play.circle")
                }
            }

            if sub.scheduled(sub.nextBillingDate) {
                if sub.nextBillingDate <= Date() {
                    Button {
                        onRecordSubscriptionBilling(sub)
                    } label: {
                        Label(NumiLocalized.string("subscription.record.billing"), picnicSymbol: "checkmark.circle")
                    }
                }

                PlanReminderMenuAction(id: .subscription(sub.id))

                Button {
                    pendingSkipSubscription = sub
                } label: {
                    Label(NumiLocalized.string("subscription.skip.next"), picnicSymbol: "forward.end")
                }
            }

            Button {
#if canImport(UIKit)
                UIPasteboard.general.string = shareText(sub)
#endif
            } label: {
                Label(NumiLocalized.string("common.share"), picnicSymbol: "square.and.arrow.up")
            }

            Divider()

            Button(role: .destructive) {
                pendingDeleteSubscription = sub
            } label: {
                Label(NumiLocalized.string("common.delete"), picnicSymbol: "trash")
            }
        }
        .numiPrompt(
            NumiLocalized.string("subscription.delete.confirm", sub.name),
            isPresented: Binding(
                get: { pendingDeleteSubscription?.id == sub.id },
                set: { if !$0 { pendingDeleteSubscription = nil } }
            ),
            message: NumiLocalized.string("subscription.delete.msg"),
            confirm: NumiLocalized.string("subscription.delete.title"), destructive: true,
            action: { onDeleteSubscription(sub.id) }
        )
        .numiPrompt(
            NumiLocalized.string("subscription.skip.confirm", sub.name),
            isPresented: Binding(
                get: { pendingSkipSubscription?.id == sub.id },
                set: { if !$0 { pendingSkipSubscription = nil } }
            ),
            message: NumiLocalized.string("subscription.skip.msg"),
            confirm: NumiLocalized.string("subscription.skip.next"), destructive: false,
            action: { onSkipSubscriptionBilling(sub.id) }
        )
    }

    private var installmentsSection: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            PlanSectionHeader(
                title: NumiLocalized.string( "installment.title"),
                trailingText: nil,
                accessibilityIdentifier: "plans.section.installments"
            )

            MembershipLimitNotice(request: installmentRequest)

            if installmentPlans.isEmpty {
                PlanEmptyStateCard(
                    iconName: "creditcard",
                    title: NumiLocalized.string( "installment.empty.title"),
                    message: NumiLocalized.string( "installment.empty.desc"),
                    accessibilityIdentifier: "plans.empty.installments",
                    actionTitle: NumiLocalized.string("installment.add"),
                    actionAccessibilityIdentifier: "action.addInstallment.empty",
                    action: { startAddingInstallment() }
                )
            } else {
                ForEach(installmentPlans) { plan in
                    installmentRow(plan)
                }
            }
        }
    }

    private func installmentRow(_ plan: InstallmentPlan) -> some View {
        let periods = installmentPeriods.filter { $0.planID == plan.id }
        let paidCount = periods.filter { $0.isPaid }.count
        let progress = plan.periodCount > 0 ? CGFloat(paidCount) / CGFloat(plan.periodCount) : 0

        return Button {
            selectedInstallmentPlan = plan
        } label: {
            VStack(alignment: .leading, spacing: NumiSpacing.s3) {
                HStack(spacing: NumiSpacing.s3) {
                    PlanSymbolBadge(
                        iconName: "creditcard", logo: plan.logo,
                        tint: NumiColor.accentDeep,
                        background: NumiColor.iconBackground,
                        size: 36
                    )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(plan.name)
                            .font(NumiFont.bodyStrong)
                            .foregroundStyle(NumiColor.textPrimary)
                        paymentSource(plan.accountID)
                        Text(NumiLocalized.string("nm.payment", privacyAmountDisplayPolicy.display(plan.nextAmount(in: periods))))
                            .font(NumiFont.bodySmall)
                            .foregroundStyle(NumiColor.textSecondary)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(NumiLocalized.string("installment.progress.n", paidCount, plan.periodCount))
                            .font(NumiFont.bodyStrong)
                            .foregroundStyle(NumiColor.textPrimary)
                        Text(NumiLocalized.string("installment.remaining", plan.periodCount - paidCount))
                            .font(NumiFont.caption)
                            .foregroundStyle(NumiColor.textTertiary)
                    }
                }

                // Progress bar
                NumiBudgetTrack(progress: progress, color: NumiColor.accentPrimary, showMarker: false)
            }
        .padding(NumiSpacing.s4)
        .numiCard()
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityIdentifier("plans.installment.\(plan.id.uuidString)")
        .contextMenu {
            Button {
                selectedInstallmentPlan = plan
            } label: {
                Label(NumiLocalized.string("subscription.detail"), picnicSymbol: "info.circle")
            }

            Button {
                editingInstallment = plan
            } label: {
                Label(NumiLocalized.string("common.edit"), picnicSymbol: "square.and.pencil")
            }

            if periods.contains(where: { $0.planID == plan.id && !$0.isPaid && !$0.isSkipped }) {
                PlanReminderMenuAction(id: .installment(plan.id))
            }

            Button {
#if canImport(UIKit)
                UIPasteboard.general.string = shareText(plan)
#endif
            } label: {
                Label(NumiLocalized.string("common.share"), picnicSymbol: "square.and.arrow.up")
            }

            Divider()

            Button(role: .destructive) {
                pendingDeleteInstallment = plan
            } label: {
                Label(NumiLocalized.string("common.delete"), picnicSymbol: "trash")
            }
        }
        .numiPrompt(
            NumiLocalized.string("installment.delete.confirm", plan.name),
            isPresented: Binding(
                get: { pendingDeleteInstallment?.id == plan.id },
                set: { if !$0 { pendingDeleteInstallment = nil } }
            ),
            message: NumiLocalized.string("installment.delete.msg"),
            confirm: NumiLocalized.string("installment.delete.title"), destructive: true,
            action: { onDeleteInstallmentPlan(plan.id) }
        )
    }

    private var subscriptionRequest: MembershipFeatureRequest { .createSubscription(currentCount: subscriptions.count) }
    private var installmentRequest: MembershipFeatureRequest { .createInstallment(currentCount: installmentPlans.count) }

    private func startAddingSubscription(proposal: Subscription? = nil) {
        self.proposal = proposal
        switch membership.decision(for: subscriptionRequest) {
        case .granted:
            showAddSubscription = true
        case .blocked(let context):
            membershipPaywallContext = context
        }
    }

    private func startAddingAdvancedBudget() {
        switch membership.decision(for: .openAdvancedBudget) {
        case .granted:
            editingDraft = BudgetDraft.newAdvanced(currencyCode: defaultCurrencyCode)
        case .blocked(let context):
            membershipPaywallContext = context
        }
    }

    private func startAddingInstallment() {
        switch membership.decision(for: installmentRequest) {
        case .granted:
            showAddInstallment = true
        case .blocked(let context):
            membershipPaywallContext = context
        }
    }

    // MARK: - Share Text

    private func shareText(_ sub: Subscription) -> String {
        """
        \(NumiLocalized.string( "share.note"))【\(NumiLocalized.string( "subscription.title"))】\(sub.name)
        \(NumiLocalized.string( "record.amount"))：\(privacyAmountDisplayPolicy.display(sub.nextPrice))
        \(NumiLocalized.string( "subscription.cycle"))：\(sub.billingCycleLabel)
        \(NumiLocalized.string( "subscription.next.billing"))：\(sub.nextBillingDate.numiFormatted(.dateTime.year().month().day()))
        """
    }

    private func shareText(_ plan: InstallmentPlan) -> String {
        let periods = installmentPeriods.filter { $0.planID == plan.id }
        let paid = periods.filter { $0.isPaid }.count
        return """
        \(NumiLocalized.string( "share.note"))【\(NumiLocalized.string( "installment.title"))】\(plan.name)
        \(NumiLocalized.string( "installment.total"))：\(privacyAmountDisplayPolicy.display(plan.totalAmount))
        \(NumiLocalized.string("nm.payment", privacyAmountDisplayPolicy.display(plan.nextAmount(in: periods))))
        \(NumiLocalized.string("installment.progress.n", paid, plan.periodCount))
        """
    }

    private var orderedBudgets: [BudgetCardModel] {
        budgets.sorted { lhs, rhs in
            periodOrder(lhs.period) < periodOrder(rhs.period)
        }
    }

    private var monthlyBudget: BudgetCardModel? {
        orderedBudgets.first { $0.primary }
            ?? orderedBudgets.first { $0.period == .month && $0.categoryID == nil && $0.accountID == nil }
            ?? orderedBudgets.first { $0.period == .month }
            ?? orderedBudgets.first
    }

    private var secondaryBudgets: [BudgetCardModel] {
        orderedBudgets.filter { budget in
            guard let monthlyBudget else { return true }
            return budget.id != monthlyBudget.id
        }
    }

    private func periodOrder(_ period: BudgetPeriod) -> Int {
        switch period {
        case .trip, .holiday: 0
        case .week, .fortnight: 1
        case .month: 2
        }
    }

}

private struct PlanSectionHeader: View {
    let title: String
    let trailingText: String?
    let accessibilityIdentifier: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(NumiFont.bodyStrong)
                .foregroundStyle(NumiColor.textPrimary)
                .accessibilityIdentifier(accessibilityIdentifier)
            Spacer()
            if let trailingText {
                Text(trailingText)
                    .font(NumiFont.footnote)
                    .foregroundStyle(NumiColor.textTertiary)
            }
        }
    }
}

private enum BudgetCardStyle {
    case hero
    case regular
}

private struct BudgetProgressCard: View {
    @ObservedObject private var themeController = NumiThemeController.shared
    @Environment(\.privacyAmountDisplayPolicy) private var privacyAmountDisplayPolicy
    let model: BudgetCardModel
    let style: BudgetCardStyle
    let accessibilityIdentifier: String?
    var flexible: MonthlyAllowance? = nil
    let onEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            topRow
            if model.unavailable {
                Label(NumiLocalized.string("currency.summary.unavailable"), picnicSymbol: "exclamationmark.triangle")
                    .font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
            } else {
                budgetContent
            }
        }
        .padding(style == .hero ? 0 : NumiSpacing.s4)
        .background {
            if style == .regular { NumiPaper(radius: 18) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(accessibilityIdentifier ?? "budget.card.\(model.period.rawValue)")
    }

    @ViewBuilder private var budgetContent: some View {
        if style == .hero {
            NumiPicnicHeader(scene: .savings) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(remainingLabel).font(NumiFont.bodySmall)
                    Text(privacyAmountDisplayPolicy.display(model.status.remaining))
                        .font(NumiFont.amountLarge).lineLimit(1).minimumScaleFactor(0.48)
                        .foregroundStyle(remainingColor)
                        .accessibilityIdentifier("budget.\(model.period.rawValue).remaining")
                }
            }
        }
        amountBlock
        if !privacyAmountDisplayPolicy.isHidden { progressBlock }
        if style == .hero, model.isEnabled, let outlook = model.outlook, !privacyAmountDisplayPolicy.isHidden {
            BudgetGuidance(outlook: outlook, nearLimit: progress >= 0.85, flexible: flexible)
        }
    }

    private var topRow: some View {
        HStack(alignment: .top, spacing: NumiSpacing.s3) {
            PlanSymbolBadge(
                iconName: iconName,
                tint: iconTint,
                background: iconBackground,
                size: style == .hero ? 40 : 36
            )

            VStack(alignment: .leading, spacing: NumiSpacing.s1) {
                HStack(spacing: NumiSpacing.s2) {
                    Text(title)
                        .font(style == .hero ? NumiFont.bodyStrong : NumiFont.body)
                        .foregroundStyle(NumiColor.textPrimary)
                    if style == .hero && !model.unavailable && !privacyAmountDisplayPolicy.isHidden {
                        statusBadge
                    }
                }
                Text(subtitle)
                    .font(NumiFont.footnote)
                    .foregroundStyle(NumiColor.textTertiary)
            }

            Spacer(minLength: NumiSpacing.s3)

            Button {
                onEdit()
            } label: {
                NumiSymbol(systemName: "slider.horizontal.3", size: 23)
                    .foregroundStyle(NumiColor.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(NumiPaper(fill: NumiColor.surfaceCardSubtle, radius: NumiRadius.rail))
            }
            .buttonStyle(NumiPressStyle())
            .accessibilityLabel(NumiLocalized.string( "common.edit") + title)
            .accessibilityIdentifier("action.editBudget.\(model.period.rawValue)")
        }
    }

    private var amountBlock: some View {
        HStack(alignment: .top, spacing: NumiSpacing.s3) {
            VStack(alignment: .leading, spacing: NumiSpacing.s1) {
                HStack(alignment: .firstTextBaseline, spacing: NumiSpacing.s2) {
                    Text(privacyAmountDisplayPolicy.display(model.spent))
                        .font(style == .hero ? NumiFont.bodyStrong : NumiFont.amount)
                        .foregroundStyle(primaryAmountColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.76)
                        .accessibilityIdentifier("budget.\(model.period.rawValue).spent")
                    Text("/")
                        .font(style == .hero ? NumiFont.body : NumiFont.bodySmall)
                        .foregroundStyle(NumiColor.textTertiary)
                    Text(privacyAmountDisplayPolicy.display(model.availableAmount))
                        .font(style == .hero ? NumiFont.body : NumiFont.bodySmall)
                        .foregroundStyle(NumiColor.textTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .accessibilityIdentifier("budget.\(model.period.rawValue).amount")
                }
                Text(NumiLocalized.string(
                    model.carriedOverAmount.minorUnits != 0 ? "budget.used.available" : "budget.used.budget"
                ))
                    .font(NumiFont.footnote)
                    .foregroundStyle(NumiColor.textTertiary)
                if model.carriedOverAmount.minorUnits != 0 && !privacyAmountDisplayPolicy.isHidden {
                    Text(NumiLocalized.string(
                        "budget.rollover.base",
                        privacyAmountDisplayPolicy.display(model.amount)
                    ))
                    .font(NumiFont.caption)
                    .foregroundStyle(NumiColor.textTertiary)
                    Label(
                        NumiLocalized.string(
                            model.carriedOverAmount.minorUnits < 0 ? "cycle.deducted" : "budget.rollover.carried",
                            privacyAmountDisplayPolicy.display(model.carriedOverAmount)
                        ),
                        picnicSymbol: "arrow.turn.down.right"
                    )
                    .font(NumiFont.caption)
                    .foregroundStyle(NumiColor.accentDeep)
                    .accessibilityIdentifier("budget.\(model.period.rawValue).rollover")
                }
            }
            if style == .regular {
                Spacer(minLength: NumiSpacing.s3)
                VStack(alignment: .trailing, spacing: NumiSpacing.s1) {
                    Text(privacyAmountDisplayPolicy.display(model.status.remaining))
                        .font(style == .hero ? NumiFont.bodyStrong.monospacedDigit() : NumiFont.bodySmall.monospacedDigit())
                        .foregroundStyle(remainingColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.76)
                        .accessibilityIdentifier("budget.\(model.period.rawValue).remaining")
                    Text(remainingLabel)
                        .font(NumiFont.footnote)
                        .foregroundStyle(NumiColor.textTertiary)
                }
            }
        }
    }

    private var progressBlock: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s2) {
            if !privacyAmountDisplayPolicy.isHidden {
                NumiBudgetTrack(progress: progress, color: progressColor, showMarker: style == .hero)
            }

            HStack {
                Text(progressSummary)
                    .font(NumiFont.footnote)
                    .foregroundStyle(NumiColor.textSecondary)
                Spacer()
                if style == .regular {
                    Text(stateLabel)
                        .font(NumiFont.footnote)
                        .foregroundStyle(model.status.isOverBudget ? NumiColor.negativeText : NumiColor.textTertiary)
                }
            }
        }
    }

    private var title: String {
        if let scopeName = model.scopeName {
            return scopeName
        }
        return model.period.displayTitle
    }

    private var subtitle: String {
        var parts = [String]()
        if model.scopeName != nil || model.period.isProject { parts.append(model.period.displayTitle) }
        if let dates = model.outlook?.interval { parts.append(dates.budgetDates) }
        if let tag = model.cycle.tag { parts.append("#" + tag) }
        return parts.joined(separator: " · ")
    }

    private var iconName: String {
        switch model.period {
        case .trip: "airplane"
        case .holiday: "gift-box"
        default: "wallet.bifold"
        }
    }

    private var progress: CGFloat {
        guard model.availableAmount.minorUnits > 0 else { return model.status.isOverBudget ? 1 : 0 }
        let spent = max(model.spent.minorUnits, 0)
        return min(CGFloat(Double(spent) / Double(model.availableAmount.minorUnits)), 1)
    }

    private var progressColor: Color {
        model.status.isOverBudget ? NumiColor.negativeText : NumiColor.accentPrimary
    }

    private var cornerRadius: CGFloat {
        style == .hero ? NumiRadius.xl : NumiRadius.lg
    }

    private var borderColor: Color {
        model.status.isOverBudget ? NumiColor.negativeText.opacity(0.2) : NumiColor.textPrimary.opacity(style == .hero ? 0.08 : 0.04)
    }

    private var primaryAmountColor: Color {
        model.isEnabled ? NumiColor.textPrimary : NumiColor.textSecondary
    }

    private var remainingColor: Color {
        model.status.isOverBudget ? NumiColor.negativeText : NumiColor.textPrimary
    }

    private var remainingLabel: String {
        !privacyAmountDisplayPolicy.isHidden && model.status.isOverBudget ? NumiLocalized.string( "budget.exceeded") : NumiLocalized.string( "budget.remaining")
    }

    private var progressSummary: String {
        if model.status.isOverBudget {
            return NumiLocalized.string("budget.exceeded.amount", privacyAmountDisplayPolicy.display(overBudgetAmount))
        }
        return NumiLocalized.string("budget.used.percent", usedPercent)
    }

    private var usedPercent: Int {
        guard model.availableAmount.minorUnits > 0 else { return 0 }
        let ratio = Double(max(model.spent.minorUnits, 0)) / Double(model.availableAmount.minorUnits)
        return Int(min(ratio, 1) * 100)
    }

    private var stateLabel: String {
        if !model.isEnabled {
            return NumiLocalized.string( "budget.disabled")
        }
        if model.period.isProject, let range = model.outlook?.interval {
            if Date() < range.start { return NumiLocalized.string("cycle.soon") }
            if Date() >= range.end { return NumiLocalized.string("cycle.ended") }
        }
        return model.status.isOverBudget ? NumiLocalized.string( "budget.over") : NumiLocalized.string( "budget.normal")
    }

    private var statusBadge: some View {
        Text(stateLabel)
            .numiBadge(tint: model.status.isOverBudget ? NumiColor.negativeText : NumiColor.accentDeep,
                       fill: model.status.isOverBudget ? NumiColor.negativeBackground : NumiColor.controlFill)
    }

    private var iconTint: Color {
        model.status.isOverBudget ? NumiColor.negativeText : NumiColor.accentDeep
    }

    private var iconBackground: Color {
        model.status.isOverBudget ? NumiColor.negativeBackground.opacity(0.9) : NumiColor.surfaceCardSubtle
    }

    private var overBudgetAmount: Money {
        Money(
            minorUnits: Int64(clamping: model.status.remaining.minorUnits.magnitude),
            currencyCode: model.status.remaining.currencyCode
        )
    }
}

private struct PlanEmptyStateCard: View {
    let iconName: String
    let title: String
    let message: String
    let accessibilityIdentifier: String
    let actionTitle: String?
    let actionAccessibilityIdentifier: String?
    let action: (() -> Void)?

    init(
        iconName: String,
        title: String,
        message: String,
        accessibilityIdentifier: String,
        actionTitle: String? = nil,
        actionAccessibilityIdentifier: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.iconName = iconName
        self.title = title
        self.message = message
        self.accessibilityIdentifier = accessibilityIdentifier
        self.actionTitle = actionTitle
        self.actionAccessibilityIdentifier = actionAccessibilityIdentifier
        self.action = action
    }

    var body: some View {
        HStack(alignment: .top, spacing: NumiSpacing.s3) {
            PlanSymbolBadge(
                iconName: iconName,
                tint: NumiColor.textSecondary,
                background: NumiColor.surfaceCardSubtle,
                size: 40
            )

            VStack(alignment: .leading, spacing: NumiSpacing.s1) {
                Text(title)
                    .font(NumiFont.bodyStrong)
                    .foregroundStyle(NumiColor.textPrimary)
                Text(message)
                    .font(NumiFont.bodySmall)
                    .foregroundStyle(NumiColor.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                if let actionTitle, let action {
                    Button(actionTitle, action: action)
                        .font(NumiFont.bodySmall.weight(.semibold))
                        .foregroundStyle(NumiColor.accentDeep)
                        .padding(.top, NumiSpacing.s1)
                        .accessibilityIdentifier(actionAccessibilityIdentifier ?? "action.emptyState")
                }
            }

            Spacer(minLength: NumiSpacing.s3)
        }
        .padding(NumiSpacing.s4)
        .numiCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}

private struct BudgetDraft: Identifiable {
    let id: UUID
    let persistedBudgetID: UUID?
    let requiresScope: Bool
    var schedule = BudgetScheduleDraft()
    var rollover: Bool { !period.isProject && isRolloverEnabled }
    var cycle: BudgetCycle { schedule.value(period: period, carry: rollover) }
    var period: BudgetPeriod
    var amountText: String
    var currencyCode: String
    var isEnabled: Bool
    var isRolloverEnabled: Bool
    var carriedOverAmount: Money
    var categoryID: UUID?
    var accountID: UUID?

    init(model: BudgetCardModel) {
        self.id = model.id
        self.persistedBudgetID = model.persistedBudgetID
        self.requiresScope = model.period.isProject || model.categoryID != nil || model.accountID != nil
        self.schedule = BudgetScheduleDraft(model.cycle)
        self.period = model.period
        self.amountText = AccountDraft.decimalText(for: model.amount)
        self.currencyCode = model.amount.currencyCode
        self.isEnabled = model.isEnabled
        self.isRolloverEnabled = model.isRolloverEnabled
        self.carriedOverAmount = model.carriedOverAmount
        self.categoryID = model.categoryID
        self.accountID = model.accountID
    }

    static func newAdvanced(currencyCode: String) -> BudgetDraft {
        BudgetDraft(
            id: UUID(),
            persistedBudgetID: nil,
            requiresScope: true,
            period: .month,
            amountText: "",
            currencyCode: currencyCode,
            isEnabled: true,
            isRolloverEnabled: false,
            carriedOverAmount: .zero(currencyCode: currencyCode),
            categoryID: nil,
            accountID: nil
        )
    }

    private init(
        id: UUID,
        persistedBudgetID: UUID?,
        requiresScope: Bool,
        period: BudgetPeriod,
        amountText: String,
        currencyCode: String,
        isEnabled: Bool,
        isRolloverEnabled: Bool,
        carriedOverAmount: Money,
        categoryID: UUID?,
        accountID: UUID?
    ) {
        self.id = id
        self.persistedBudgetID = persistedBudgetID
        self.requiresScope = requiresScope
        self.period = period
        self.amountText = amountText
        self.currencyCode = currencyCode.uppercased()
        self.isEnabled = isEnabled
        self.isRolloverEnabled = isRolloverEnabled
        self.carriedOverAmount = carriedOverAmount
        self.categoryID = categoryID
        self.accountID = accountID
    }
}

private struct BudgetFormView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var membership = MembershipController.shared
    @State private var draft: BudgetDraft
    @State private var membershipPaywallContext: MembershipPaywallContext?
    @State private var showsScopeConflict = false
    @State private var showsRolloverDisableConfirmation = false

    private let originalCategoryID: UUID?
    private let originalAccountID: UUID?
    @State private var deleting = false
    @State private var failed = false
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    private let suggestions: [String]
    private let otherBudgets: [BudgetCardModel]
    private let onDelete: (UUID) throws -> Void
    private let onSave: (BudgetDraft) throws -> Void
    private let categories: [NumiCore.Category]
    private let accounts: [Account]

    init(
        draft: BudgetDraft,
        categories: [NumiCore.Category],
        accounts: [Account],
        otherBudgets: [BudgetCardModel],
        suggestions: [String],
        onDelete: @escaping (UUID) throws -> Void,
        onSave: @escaping (BudgetDraft) throws -> Void
    ) {
        self._draft = State(initialValue: draft)
        self.originalCategoryID = draft.categoryID
        self.originalAccountID = draft.accountID
        self.categories = categories.filter { $0.kind == .expense && !$0.isHidden }
        self.accounts = accounts.filter { !$0.isHidden }
        self.otherBudgets = otherBudgets
        self.suggestions = suggestions
        self.onDelete = onDelete
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            NumiEditorContent {
                NumiFormGroup(heading: title) {
                    NumiEntryRow(title: NumiLocalized.string("budget.amount"), text: $draft.amountText,
                                 id: "input.budgetAmount", currency: draft.currencyCode)
                    Divider()
                    Toggle(NumiLocalized.string("budget.enable"), isOn: $draft.isEnabled)
                        .frame(minHeight: 48).accessibilityIdentifier("toggle.budgetEnabled")
                }
                BudgetCycleFields(period: $draft.period, schedule: $draft.schedule,
                                  advanced: draft.requiresScope, suggestions: suggestions)
                NumiFormGroup(heading: NumiLocalized.string("budget.scope")) {
                    NumiMenuRow(title: NumiLocalized.string("budget.category"), icon: "square.grid.2x2",
                                selection: $draft.categoryID, values: [nil] + categories.map { Optional($0.id) },
                                id: "budget.category") { id in
                        categories.first { $0.id == id }?.localizedDisplayName
                            ?? NumiLocalized.string(id == nil ? "budget.all.categories" : "goal.relink")
                    }
                    Divider()
                    NumiMenuRow(title: NumiLocalized.string("budget.account"), icon: "wallet.pass",
                                selection: $draft.accountID, values: [nil] + accounts.map { Optional($0.id) },
                                id: "budget.account") { id in
                        accounts.first { $0.id == id }?.localizedDisplayName
                            ?? NumiLocalized.string(id == nil ? "budget.all.accounts" : "goal.relink")
                    }
                }
                if !draft.period.isProject { rolloverFields }
                if draft.requiresScope, draft.persistedBudgetID != nil {
                    Button(NumiLocalized.string("cycle.delete")) { deleting = true }
                        .buttonStyle(NumiActionStyle(destructive: true)).accessibilityIdentifier("budget.delete")
                }
            }
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .onChange(of: draft.categoryID) { _, _ in
                validateScopeSelection()
            }
            .onChange(of: draft.accountID) { _, _ in
                validateScopeSelection()
            }
            .navigationTitle(NumiLocalized.string("budget.edit"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NumiLocalized.string("common.cancel")) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(NumiLocalized.string("common.save")) {
                        save()
                    }
                    .disabled(!canSave)
                    .opacity(canSave ? 1 : 0.45)
                    .accessibilityIdentifier("action.saveBudget")
                }
            }
        }
        .numiPrompt(
            NumiLocalized.string("budget.scope.conflict.title"), isPresented: $showsScopeConflict,
            message: NumiLocalized.string("budget.scope.conflict.message"), icon: "alert"
        )
        .numiPrompt(
            NumiLocalized.string("budget.rollover.disable.title"), isPresented: $showsRolloverDisableConfirmation,
            message: NumiLocalized.string("budget.rollover.disable.message", privacy.display(draft.carriedOverAmount)),
            confirm: NumiLocalized.string("budget.rollover.disable.confirm"), icon: "alert", destructive: true,
            action: { draft.isRolloverEnabled = false }
        )
        .numiPrompt(NumiLocalized.string("cycle.deleteTitle"), isPresented: $deleting,
                    confirm: NumiLocalized.string("common.delete"), destructive: true, action: {
            guard let id = draft.persistedBudgetID else { return }
            do { try onDelete(id); dismiss() } catch { failed = true }
        })
        .numiPrompt(NumiLocalized.string("nm.unavailable"), isPresented: $failed, icon: "alert")
        .membershipPaywall(context: $membershipPaywallContext)
    }

    private var title: String { draft.period.displayTitle }

    private var rolloverFields: some View {
        NumiFormGroup {
            Toggle(isOn: Binding(get: { draft.isRolloverEnabled }, set: setRollover)) {
                HStack {
                    NumiSymbol(systemName: "arrow.turn.down.right", size: 21)
                    Text(NumiLocalized.string("budget.rollover.title"))
                    Text("Pro").numiBadge()
                }
            }
            .frame(minHeight: 48).disabled(!draft.isEnabled)
            .accessibilityIdentifier("toggle.budgetRollover")
            if draft.isRolloverEnabled {
                Divider()
                Toggle(NumiLocalized.string("cycle.overspend"), isOn: $draft.schedule.overspend)
                    .frame(minHeight: 48).disabled(!draft.isEnabled).accessibilityIdentifier("cycle.overspend")
            }
            Divider()
            DisclosureGroup(NumiLocalized.string("plan.rules")) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(NumiLocalized.string("budget.enable.desc"))
                    Text(NumiLocalized.string("budget.rollover.detail"))
                    Text(NumiLocalized.string("budget.local.desc"))
                }.font(NumiFont.footnote).padding(.vertical, 8)
            }.font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary).frame(minHeight: 44)
        }
    }

    private var canSave: Bool {
        guard let amount = try? Money(decimalString: draft.amountText, currencyCode: draft.currencyCode) else {
            return false
        }
        return amount.minorUnits >= 0 && draft.cycle.valid(for: draft.period)
            && (draft.categoryID == nil || categories.contains { $0.id == draft.categoryID })
            && (draft.accountID == nil || accounts.contains { $0.id == draft.accountID })
            && (!draft.requiresScope || draft.period.isProject || AdvancedBudgetCreationPolicy.hasScope(
                categoryID: draft.categoryID,
                accountID: draft.accountID
            ))
    }

    private func save() {
        let scopes = otherBudgets.filter { !draft.period.isProject || $0.cycle == draft.cycle }
            .map { BudgetScope(period: $0.period, categoryID: $0.categoryID, accountID: $0.accountID) }
        guard !BudgetScopeConflictPolicy.hasConflict(existingScopes: scopes, period: draft.period,
                                                      categoryID: draft.categoryID, accountID: draft.accountID) else {
            showsScopeConflict = true
            return
        }
        do { try onSave(draft); dismiss() } catch { failed = true }
    }

    private func validateScopeSelection() {
        guard let request = BudgetScopeMembershipPolicy.featureRequest(
            existingCategoryID: originalCategoryID,
            existingAccountID: originalAccountID,
            selectedCategoryID: draft.categoryID,
            selectedAccountID: draft.accountID
        ) else {
            return
        }
        switch membership.decision(for: request) {
        case .granted:
            return
        case .blocked(let context):
            draft.categoryID = originalCategoryID
            draft.accountID = originalAccountID
            membershipPaywallContext = context
        }
    }

    private func setRollover(_ isEnabled: Bool) {
        guard isEnabled else {
            if draft.isRolloverEnabled, draft.carriedOverAmount.minorUnits != 0 {
                showsRolloverDisableConfirmation = true
                return
            }
            draft.isRolloverEnabled = false
            return
        }
        switch membership.decision(for: .openAdvancedBudget) {
        case .granted:
            draft.isRolloverEnabled = true
        case .blocked(let context):
            membershipPaywallContext = context
        }
    }
}

// MARK: - Subscription Form

private struct SubscriptionFormView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("app.subscription.requiresConfirmation") private var needsConfirmation = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var draftID = UUID()
    @State private var name = ""
    @State private var logo: PlanLogo?
    @State private var note = ""
    @State private var amountText = ""
    @State private var cycle: SubscriptionCycle = .monthly
    @State private var customIntervalValueText = "1"
    @State private var customIntervalUnit: SubscriptionIntervalUnit = .month
    @State private var categoryID: UUID?
    @State private var renewal = RenewalDraft(nil)
    @State private var preference = BillingPreference.inherited

    private var suggestion: UUID? {
        PlanCategorySuggestion.resolve(name: name, logo: logo, installment: false, categories: categories)
    }
    @State private var accountID: UUID?
    @State private var nextBillingDate = Date()

    private let categories: [NumiCore.Category]
    private let accounts: [Account]
    private let defaultCurrencyCode: String
    private let existing: Subscription?
    private let onSave: (Subscription) -> Void
    private let creation: MembershipFeatureRequest?
    @State private var paywall: MembershipPaywallContext?

    init(categories: [NumiCore.Category], accounts: [Account], defaultCurrencyCode: String = "CNY",
         existing: Subscription? = nil, proposal: Subscription? = nil, creation: MembershipFeatureRequest? = nil, onSave: @escaping (Subscription) -> Void) {
        self.creation = existing == nil ? creation : nil
        self.categories = categories
        self.accounts = accounts
        self.defaultCurrencyCode = defaultCurrencyCode
        self.existing = existing
        _logo = State(initialValue: existing?.logo)
        self.onSave = onSave
        _renewal = State(initialValue: RenewalDraft(existing))
        if let sub = existing ?? proposal {
            _name = State(initialValue: sub.name)
            _amountText = State(initialValue: AccountDraft.decimalText(for: sub.amount))
            _cycle = State(initialValue: sub.cycle)
            _customIntervalValueText = State(initialValue: sub.customInterval.map { String($0.value) } ?? "1")
            _customIntervalUnit = State(initialValue: sub.customInterval?.unit ?? .month)
            _categoryID = State(initialValue: sub.categoryID)
            _preference = State(initialValue: BillingPreference(sub.confirmationOverride))
            _accountID = State(initialValue: sub.accountID)
            _nextBillingDate = State(initialValue: sub.nextBillingDate)
            _note = State(initialValue: sub.note)
        } else {
            _accountID = State(initialValue: PlanFormCurrencyResolver.compatibleAccounts(
                accounts, currencyCode: defaultCurrencyCode
            ).first?.id)
        }
    }

    var body: some View {
        let amount = PlanPaymentDraft.parse(amountText, currency: currencyCode)
        let draft = makeDraft(amount: amount ?? .zero(currencyCode: currencyCode))
        let hasValidInterval = cycle != .custom || (draft.customInterval != nil && draft.advanced() != nil)
        let validAmount = (amount?.minorUnits ?? 0) > 0
        let canSave = !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && categories.contains { $0.id == draft.categoryID && !$0.isHidden && $0.kind == .expense }
            && validAmount && renewal.valid(currency: currencyCode) && hasValidInterval && compatibleAccounts.contains { $0.id == accountID }
        NavigationStack {
            NumiEditorContent {
                PlanIdentityFields(installment: false, currency: currencyCode, name: $name,
                                   amount: $amountText, logo: $logo, note: $note)
                if !amountText.isEmpty && !validAmount {
                    Text(NumiLocalized.string("plan.invalidAmount")).font(NumiFont.footnote)
                        .foregroundStyle(NumiColor.negativeText)
                }
                NumiFormGroup(heading: NumiLocalized.string("subscription.billing.setting")) {
                    NumiMenuRow(title: NumiLocalized.string("subscription.cycle"), icon: "arrow.triangle.2.circlepath",
                                selection: $cycle, values: SubscriptionCycle.allCases, id: "picker.subscriptionCycle") {
                        $0.displayName
                    }
                    if cycle == .custom {
                        Divider()
                        NumiEntryRow(title: NumiLocalized.string("subscription.interval.value"),
                                     text: $customIntervalValueText, id: "input.subscriptionCustomIntervalValue", integer: true)
                        Divider()
                        NumiMenuRow(title: NumiLocalized.string("subscription.interval.unit"),
                                    selection: $customIntervalUnit, values: SubscriptionIntervalUnit.allCases,
                                    id: "picker.subscriptionCustomIntervalUnit") { $0.displayName }
                    }
                    Divider()
                    PlanAccountField(accounts: compatibleAccounts, selection: $accountID, id: "picker.subscriptionAccount")
                    Divider()
                    PlanCategoryField(categories: categories, suggestion: suggestion, selection: $categoryID,
                                      id: "picker.subscriptionCategory")
                    Divider()
                    if renewal.mode != .manual {
                        NumiMenuRow(title: NumiLocalized.string("plan.mode"), icon: "checkmark.circle",
                                    selection: $preference, values: BillingPreference.allCases, id: "picker.billingMode") {
                            $0.label(global: needsConfirmation)
                        }
                        Divider()
                    }
                    NumiDayRow(title: NumiLocalized.string(renewal.mode == .trial ? "renew.first" : "billing.start"), date: $nextBillingDate)
                        .accessibilityIdentifier("picker.subscriptionNextDate")
                }
                .animation(NumiMotion.tab(reduce: reduce), value: cycle)
                RenewalFields(draft: $renewal, currency: currencyCode)
                if !hasValidInterval {
                    Text(NumiLocalized.string("billing.invalid")).font(NumiFont.footnote)
                        .foregroundStyle(NumiColor.negativeText)
                } else if draft.scheduled(draft.nextBillingDate) {
                    SubscriptionSchedulePreview(subscription: draft)
                    Text(NumiLocalized.string(draft.requiresConfirmation(global: needsConfirmation) ? "billing.manual" : "billing.automatic"))
                        .font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                }
            }
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .navigationTitle(existing == nil ? Text(NumiLocalized.string("subscription.add")) : Text(NumiLocalized.string("subscription.edit")))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NumiLocalized.string("common.cancel")) { dismiss() }
                        .accessibilityIdentifier("action.cancelSubscription")
                }
                ToolbarItem(placement: .confirmationAction) {
                    MembershipSaveButton(
                        title: NumiLocalized.string(existing == nil ? "common.add" : "common.save"),
                        creation: creation, paywall: $paywall
                    ) {
                        guard canSave else { return }
                        onSave(draft)
                    }
                    .disabled(!canSave)
                    .opacity(canSave ? 1 : 0.45)
                    .accessibilityIdentifier("action.saveSubscription")
                }
            }
        }
        .membershipPaywall(context: $paywall, returnToDraft: true)
    }

    private var interval: SubscriptionInterval? {
        guard cycle == .custom, let value = Int(customIntervalValueText), value <= Int32.max else { return nil }
        return SubscriptionInterval(value: value, unit: customIntervalUnit)
    }

    private func makeDraft(amount: Money) -> Subscription {
        var sub = existing?.rescheduled(cycle: cycle, interval: interval, selection: nextBillingDate)
            ?? Subscription(id: draftID, name: name, amount: amount, cycle: cycle, customInterval: interval,
                            nextBillingDate: Subscription.firstBillingDate(onOrAfter: nextBillingDate, cycle: cycle))
        sub.name = name
        sub.amount = amount
        sub.categoryID = categoryID ?? suggestion
        sub.confirmationOverride = preference.overrideValue
        sub.accountID = accountID
        sub.note = note
        sub.logo = logo
        renewal.apply(to: &sub)
        return sub
    }

    private var currencyCode: String {
        PlanFormCurrencyResolver.currencyCode(
            existingCurrencyCode: existing?.amount.currencyCode,
            defaultCurrencyCode: defaultCurrencyCode
        )
    }

    private var compatibleAccounts: [Account] {
        PlanFormCurrencyResolver.compatibleAccounts(accounts, currencyCode: currencyCode)
    }
}

// MARK: - Installment Form

private struct InstallmentFormView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var logo: PlanLogo?
    @State private var draftID = UUID()
    @State private var totalAmountText = ""
    @State private var periodCountText = "12"
    @State private var feePerPeriodText = ""
    @State private var note = ""
    @State private var firstPaymentDate = Date()
    @State private var accountID: UUID?
    @State private var categoryID: UUID?

    private let categories: [NumiCore.Category]
    private let existing: InstallmentPlan?
    private let minimumCount: Int
    private let accounts: [Account]
    private let defaultCurrencyCode: String
    private let onSave: (InstallmentPlan) -> Void
    private let creation: MembershipFeatureRequest?
    @State private var paywall: MembershipPaywallContext?

    init(categories: [NumiCore.Category], accounts: [Account], defaultCurrencyCode: String = "CNY",
         existing: InstallmentPlan? = nil, minimumCount: Int = 1,
         creation: MembershipFeatureRequest? = nil, onSave: @escaping (InstallmentPlan) -> Void) {
        self.minimumCount = minimumCount
        self.creation = existing == nil ? creation : nil
        self.categories = categories
        self.accounts = accounts
        self.defaultCurrencyCode = defaultCurrencyCode
        self.existing = existing
        _logo = State(initialValue: existing?.logo)
        self.onSave = onSave
        if let plan = existing {
            _name = State(initialValue: plan.name)
            _totalAmountText = State(initialValue: AccountDraft.decimalText(for: plan.totalAmount))
            _periodCountText = State(initialValue: "\(plan.periodCount)")
            _feePerPeriodText = State(initialValue: AccountDraft.decimalText(for: plan.feePerPeriod))
            _note = State(initialValue: plan.note)
            _firstPaymentDate = State(initialValue: plan.firstPaymentDate)
            _accountID = State(initialValue: plan.accountID)
            _categoryID = State(initialValue: plan.categoryID)
        } else {
            _accountID = State(initialValue: PlanFormCurrencyResolver.compatibleAccounts(
                accounts, currencyCode: defaultCurrencyCode
            ).first?.id)
        }
    }

    private var suggestion: UUID? {
        PlanCategorySuggestion.resolve(name: name, logo: logo, installment: true, categories: categories)
    }

    private var expenses: [NumiCore.Category] {
        categories.filter { $0.kind == .expense && !$0.isHidden }
    }

    private func makePlan(_ payment: PlanPaymentDraft) -> InstallmentPlan {
        var plan = InstallmentPlan(id: existing?.id ?? draftID, ledgerID: existing?.ledgerID,
                                   name: name, totalAmount: payment.total, feePerPeriod: payment.fee,
                                   periodCount: payment.count, firstPaymentDate: firstPaymentDate,
                                   accountID: accountID, categoryID: categoryID ?? suggestion, note: note)
        plan.logo = logo
        return plan
    }

    var body: some View {
        let result = PlanPaymentDraft.validate(total: totalAmountText, fee: feePerPeriodText,
                                               count: periodCountText, currency: currencyCode)
        let payment = try? result.get()
        let belowMinimum = payment.map { $0.count < minimumCount } ?? false
        let plan = belowMinimum ? nil : payment.map(makePlan)
        let hasCategory = expenses.contains { $0.id == (categoryID ?? suggestion) }
        let canSave = plan != nil && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && hasCategory && compatibleAccounts.contains { $0.id == accountID }
        NavigationStack {
            NumiEditorContent {
                PlanIdentityFields(installment: true, currency: currencyCode, name: $name,
                                   amount: $totalAmountText, logo: $logo, note: $note)
                NumiFormGroup(heading: NumiLocalized.string("installment.setting")) {
                    NumiEntryRow(title: NumiLocalized.string("installment.periods"), text: $periodCountText,
                                 id: "input.installmentPeriods", integer: true)
                    if belowMinimum {
                        Text(NumiLocalized.string("plan.lockedCount", minimumCount))
                            .font(NumiFont.footnote).foregroundStyle(NumiColor.negativeText)
                            .fixedSize(horizontal: false, vertical: true).padding(.bottom, 8)
                    }
                    Divider()
                    NumiEntryRow(title: NumiLocalized.string("installment.fee"), text: $feePerPeriodText,
                                 id: "input.installmentFee", currency: currencyCode)
                    if case .failure(let issue) = result, !totalAmountText.isEmpty {
                        Text(NumiLocalized.string(issue.rawValue))
                            .font(NumiFont.footnote).foregroundStyle(NumiColor.negativeText)
                            .padding(.bottom, 8).accessibilityIdentifier("payment.error")
                    }
                    Divider()
                    PlanAccountField(accounts: compatibleAccounts, selection: $accountID, id: "picker.installmentAccount")
                    Divider()
                    PlanCategoryField(categories: expenses, suggestion: suggestion, selection: $categoryID,
                                      id: "picker.installmentCategory")
                    Divider()
                    NumiDayRow(title: NumiLocalized.string("installment.first.date"), date: $firstPaymentDate)
                        .accessibilityIdentifier("picker.installmentFirstDate")
                }
                if let payment, let plan {
                    InstallmentPreview(payment: payment, plan: plan)
                }
            }
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .navigationTitle(existing == nil ? Text(NumiLocalized.string("installment.add")) : Text(NumiLocalized.string("installment.edit")))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NumiLocalized.string("common.cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    MembershipSaveButton(
                        title: NumiLocalized.string(existing == nil ? "common.add" : "common.save"),
                        creation: creation, paywall: $paywall
                    ) {
                        guard canSave, let plan else { return }
                        onSave(plan)
                    }
                    .disabled(!canSave)
                    .opacity(canSave ? 1 : 0.45)
                    .accessibilityIdentifier("action.saveInstallment")
                }
            }
        }
        .membershipPaywall(context: $paywall, returnToDraft: true)
    }

    private var currencyCode: String {
        PlanFormCurrencyResolver.currencyCode(
            existingCurrencyCode: existing?.totalAmount.currencyCode,
            defaultCurrencyCode: defaultCurrencyCode
        )
    }

    private var compatibleAccounts: [Account] {
        PlanFormCurrencyResolver.compatibleAccounts(accounts, currencyCode: currencyCode)
    }
}

// MARK: - Subscription Detail View

private struct SubscriptionDetailView: View {
    @Environment(\.privacyAmountDisplayPolicy) private var privacyAmountDisplayPolicy
    let subscription: Subscription
    let charges: [NumiCore.Transaction]?
    let openCharge: (UUID) -> Void
    let recordDue: () -> Void
    @AppStorage("app.subscription.requiresConfirmation") private var globalConfirmation = false
    let categories: [NumiCore.Category]
    let accounts: [Account]
    let onEdit: () -> Void
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var showDeleteConfirm = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NumiSpacing.s5) {
                // Info card
                VStack(alignment: .leading, spacing: NumiSpacing.s3) {
                    HStack(spacing: NumiSpacing.s3) {
                        PlanSymbolBadge(
                            iconName: "repeat", logo: subscription.logo,
                            tint: subscription.isEnabled ? NumiColor.accentDeep : NumiColor.textTertiary,
                            background: subscription.isEnabled ? NumiColor.iconBackground : NumiColor.surfaceCardSubtle,
                            size: 48
                        )

                        VStack(alignment: .leading, spacing: 2) {
                            Text(subscription.name)
                                .font(NumiFont.title)
                                .foregroundStyle(NumiColor.textPrimary)
                            Text(NumiLocalized.string("renew." + subscription.status().rawValue))
                                .font(NumiFont.bodySmall)
                                .foregroundStyle(subscription.isEnabled ? NumiColor.positiveText : NumiColor.textTertiary)
                        }
                    }

                    NumiInsetDivider(leadingInset: 0, trailingInset: 0)

                    detailRow(NumiLocalized.string( "subscription.amount"), value: privacyAmountDisplayPolicy.display(subscription.amount))
                    detailRow(NumiLocalized.string( "subscription.cycle"), value: subscription.billingCycleLabel)
                    detailRow(NumiLocalized.string("plan.mode"),
                              value: BillingPreference(subscription.terms?.manual == true ? true : subscription.confirmationOverride).label(global: globalConfirmation))
                    if subscription.terms?.nextPrice != nil && subscription.scheduled(subscription.nextBillingDate) {
                        detailRow(NumiLocalized.string("renew.next"), value: privacyAmountDisplayPolicy.display(subscription.nextPrice))
                    }

                    if let cat = categories.first(where: { $0.id == subscription.categoryID }) {
                        detailRow(NumiLocalized.string( "record.category"), value: cat.localizedDisplayName)
                    }
                    if let acc = accounts.first(where: { $0.id == subscription.accountID }) {
                        detailRow(NumiLocalized.string( "record.account"), value: acc.localizedDisplayName)
                    }
                    if !subscription.note.isEmpty {
                        detailRow(NumiLocalized.string( "record.note"), value: subscription.note)
                    }
                }
                .padding(NumiSpacing.s5)
                .numiCard()

                if subscription.scheduled(subscription.nextBillingDate) && subscription.nextBillingDate <= Date() {
                    Button(NumiLocalized.string("subscription.record.billing"), action: recordDue)
                        .buttonStyle(NumiActionStyle())
                        .accessibilityIdentifier("plan.confirmDue")
                }
                PlanChargeHistory(records: charges) { openCharge($0.id) }

                if subscription.scheduled(subscription.nextBillingDate) {
                    SubscriptionSchedulePreview(subscription: subscription)
                        .padding(NumiSpacing.s4)
                        .numiCard()
                }

                if subscription.scheduled(subscription.nextBillingDate) {
                    PlanReminderRow(id: .subscription(subscription.id))
                }
                RenewalDetails(plan: subscription)

                // Delete button
                Button {
                    showDeleteConfirm = true
                } label: {
                    HStack {
                        Spacer()
                        Text(NumiLocalized.string("subscription.delete.title"))
                            .font(NumiFont.bodyStrong)
                            .foregroundStyle(NumiColor.negativeText)
                        Spacer()
                    }
                    .padding(.vertical, 14)
                    .numiCard()
                }
                .buttonStyle(NumiPressStyle())
            }
            .padding(NumiSpacing.s5)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .accessibilityIdentifier("scroll.subscriptionDetail")
        .background(NumiColor.surfacePage)
        .navigationTitle(NumiLocalized.string("subscription.detail"))
        #if os(iOS)
        // Keep the system back gesture without a fallback title in the device language.
        .toolbarRole(.editor)
        #endif
        .numiPrompt(
            NumiLocalized.string("subscription.delete.confirm", subscription.name),
            isPresented: $showDeleteConfirm,
            message: NumiLocalized.string("subscription.delete.msg"),
            confirm: NumiLocalized.string("subscription.delete.title"), destructive: true,
            action: onDelete
        )
        .modifier(LargeTitleNavigationChrome())
        .toolbar {
            ToolbarItem(placement: .trailingBar) {
                HStack(spacing: NumiSpacing.s3) {
                    Button {
                        onEdit()
                    } label: {
                        NumiSymbol(systemName: "square.and.pencil", size: 22)
                            .foregroundStyle(NumiColor.accentDeep)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel(NumiLocalized.string("common.edit"))
                    .accessibilityIdentifier("action.editSubscription")

                    ShareLink(item: shareText) {
                        NumiSymbol(systemName: "square.and.arrow.up", size: 22)
                            .foregroundStyle(NumiColor.accentDeep)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel(NumiLocalized.string("common.share"))
                }
            }
        }
    }

    private var shareText: String {
        """
        【\(NumiLocalized.string( "subscription.title"))】\(subscription.name)
        \(NumiLocalized.string( "record.amount"))：\(subscription.amount.formatted())
        \(NumiLocalized.string( "subscription.cycle"))：\(subscription.billingCycleLabel)
        \(NumiLocalized.string( "subscription.next.billing"))：\(subscription.nextBillingDate.numiFormatted(.dateTime.year().month().day()))
        """
    }

    private func detailRow(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
                .font(NumiFont.body)
                .foregroundStyle(NumiColor.textSecondary)
            Spacer()
            Text(value)
                .font(NumiFont.body)
                .foregroundStyle(NumiColor.textPrimary)
        }
    }
}

// MARK: - Installment Detail View

private struct InstallmentDetailView: View {
    @Environment(\.privacyAmountDisplayPolicy) private var privacyAmountDisplayPolicy
    let plan: InstallmentPlan
    let periods: [InstallmentPeriod]
    let openCharge: (UUID) -> Void
    let categories: [NumiCore.Category]
    let accounts: [Account]
    let onUpdatePeriod: (InstallmentPeriod) -> Void
    let onRecordPayment: (InstallmentPeriod, Date) -> Void
    let onSettlePlan: (InstallmentPlan) -> Void
    let onSkipPeriod: (InstallmentPeriod) -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var showDeleteConfirm = false
    @State private var showSettleConfirm = false
    @State private var editingPeriod: InstallmentPeriod?
    @State private var recordingPeriod: InstallmentPeriod?
    @State private var reopening: InstallmentPeriod?

    private var sortedPeriods: [InstallmentPeriod] {
        periods.sorted { $0.periodIndex < $1.periodIndex }
    }

    private var paidCount: Int {
        periods.filter { $0.isPaid }.count
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    private var periodLayout: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: NumiSpacing.s1))
            : AnyLayout(HStackLayout(spacing: NumiSpacing.s2))
    }

    private func periodSummary(_ period: InstallmentPeriod) -> some View {
        let pending = !period.isPaid && !period.isSkipped
        let overdue = pending && period.isOverdue()
        let status = period.isPaid ? "installment.paid" : (period.isSkipped ? "installment.skipped" : "installment.pending")
        let date = Text(period.dueDate.numiFormatted(.dateTime.year().month().day()))
            .font(NumiFont.footnote)
            .foregroundStyle(NumiColor.textSecondary)
        return VStack(alignment: .leading, spacing: NumiSpacing.s1) {
            HStack(spacing: NumiSpacing.s2) {
                Text(NumiLocalized.string("installment.period.n", period.periodIndex + 1))
                    .font(NumiFont.bodyStrong)
                    .foregroundStyle(period.isPaid ? NumiColor.textTertiary : NumiColor.textPrimary)
                Text(NumiLocalized.string(status))
                    .numiBadge(tint: period.isPaid ? NumiColor.positiveText : (overdue ? NumiColor.negativeText : NumiColor.textSecondary),
                               fill: period.isPaid ? NumiColor.positiveBackground : (overdue ? NumiColor.negativeBackground : NumiColor.surfaceCardSubtle))
            }
            if pending {
                let amount = Text(privacyAmountDisplayPolicy.display(plan.amount(for: period.periodIndex)))
                    .font(NumiFont.footnote).monospacedDigit()
                    .foregroundStyle(NumiColor.textPrimary)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: NumiSpacing.s2) { amount; date }
                        .fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 2) { amount; date }
                }
            } else {
                date
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func updateStatus(_ period: InstallmentPeriod) {
        var next = period
        next.isPaid = !period.isSkipped && !period.isPaid
        next.isSkipped = false
        next.isRecorded = next.isPaid
        onUpdatePeriod(next)
    }

    private func periodActions(_ period: InstallmentPeriod) -> some View {
        let pending = !period.isPaid && !period.isSkipped && period.transactionID == nil
        let id = "installment.period.\(period.periodIndex)"
        return HStack(spacing: 4) {
            if let transactionID = period.transactionID {
                Button(NumiLocalized.string("plan.recordView")) { openCharge(transactionID) }
                    .buttonStyle(NumiPressStyle()).font(NumiFont.bodySmall.weight(.bold))
                    .foregroundStyle(NumiColor.accentDeep).frame(minHeight: 44)
                    .accessibilityIdentifier(id + ".entry")
            }
            if pending, paymentAccount != nil {
                Button { recordingPeriod = period } label: {
                    Text(NumiLocalized.string("plan.record"))
                        .font(NumiFont.bodySmall.weight(.bold))
                        .foregroundStyle(NumiColor.accentDeep)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                    .buttonStyle(NumiPressStyle())
                    .accessibilityIdentifier(id + ".record")
            }
            Menu {
                Button(NumiLocalized.string(pending ? "plan.mark" : "plan.reopen")) {
                    if period.transactionID != nil { reopening = period }
                    else { updateStatus(period) }
                }
                .accessibilityIdentifier(id + ".toggle")
                if pending {
                    Button(NumiLocalized.string("installment.adjust.date")) { editingPeriod = period }
                        .accessibilityIdentifier(id + ".adjustDate")
                    Button(NumiLocalized.string("installment.skip")) { onSkipPeriod(period) }
                        .accessibilityIdentifier(id + ".skip")
                }
            } label: {
                NumiSymbol(systemName: "ellipsis.circle", size: 21)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(NumiLocalized.string("plan.actions", period.periodIndex + 1))
            .accessibilityIdentifier(id + ".more")
        }
    }

    private var paymentAccount: Account? {
        PlanFormCurrencyResolver.compatibleAccounts(accounts, currencyCode: plan.totalAmount.currencyCode)
            .first { $0.id == plan.accountID }
    }

    private func periodContext(_ period: InstallmentPeriod) -> String {
        [NumiLocalized.string("installment.period.n", period.periodIndex + 1),
         privacyAmountDisplayPolicy.display(plan.amount(for: period.periodIndex)),
         period.dueDate.numiFormatted(.dateTime.year().month().day())].joined(separator: " · ")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NumiSpacing.s5) {
                // Info card
                VStack(alignment: .leading, spacing: NumiSpacing.s3) {
                    HStack(spacing: NumiSpacing.s3) {
                        PlanSymbolBadge(
                            iconName: "creditcard", logo: plan.logo,
                            tint: NumiColor.accentDeep,
                            background: NumiColor.iconBackground,
                            size: 48
                        )

                        VStack(alignment: .leading, spacing: 2) {
                            Text(plan.name)
                                .font(NumiFont.title)
                                .foregroundStyle(NumiColor.textPrimary)
                            Text(NumiLocalized.string("installment.progress.n", paidCount, plan.periodCount))
                                .font(NumiFont.bodySmall)
                                .foregroundStyle(NumiColor.textTertiary)
                        }
                    }

                    NumiInsetDivider(leadingInset: 0, trailingInset: 0)

                    detailRow(NumiLocalized.string( "installment.total"), value: privacyAmountDisplayPolicy.display(plan.totalAmount))
                    detailRow(NumiLocalized.string( "subscription.amount"), value: privacyAmountDisplayPolicy.display(plan.nextAmount(in: periods)))
                    detailRow(NumiLocalized.string("installment.periods"), value: NumiLocalized.string("plan.periods", plan.periodCount))
                    if plan.feePerPeriod.minorUnits > 0 {
                        detailRow(NumiLocalized.string( "installment.fee"), value: privacyAmountDisplayPolicy.display(plan.feePerPeriod))
                    }
                    detailRow(NumiLocalized.string( "installment.first.date"), value: plan.firstPaymentDate.numiFormatted(.dateTime.year().month().day()))

                    if let paymentAccount {
                        detailRow(NumiLocalized.string("record.account"), value: paymentAccount.localizedDisplayName)
                    } else {
                        Button(NumiLocalized.string("plan.reselect"), action: onEdit)
                            .font(NumiFont.bodyStrong).foregroundStyle(NumiColor.accentDeep)
                            .frame(minHeight: 44)
                    }
                    if let cat = categories.first(where: { $0.id == plan.categoryID }) {
                        detailRow(NumiLocalized.string( "record.category"), value: cat.localizedDisplayName)
                    }
                    if !plan.note.isEmpty {
                        detailRow(NumiLocalized.string( "record.note"), value: plan.note)
                    }

                    // Progress
                    let progress = plan.periodCount > 0 ? CGFloat(paidCount) / CGFloat(plan.periodCount) : 0
                    VStack(alignment: .leading, spacing: NumiSpacing.s2) {
                        Text(NumiLocalized.string("installment.progress"))
                            .font(NumiFont.bodySmall)
                            .foregroundStyle(NumiColor.textSecondary)
                        NumiBudgetTrack(progress: progress, color: NumiColor.accentPrimary, showMarker: false)
                    }
                }
                .padding(NumiSpacing.s5)
                .numiCard()

                PlanReminderRow(id: .installment(plan.id))

                // Periods list
                VStack(alignment: .leading, spacing: NumiSpacing.s3) {
                    Text(NumiLocalized.string("installment.details"))
                        .font(NumiFont.bodyStrong)
                        .foregroundStyle(NumiColor.textPrimary)

                    VStack(spacing: 0) {
                        ForEach(Array(sortedPeriods.enumerated()), id: \.element.id) { index, period in
                            periodLayout {
                                periodSummary(period)
                                periodActions(period)
                            }
                            .padding(.horizontal, NumiSpacing.s4)
                            .padding(.vertical, 12)

                            if index < sortedPeriods.count - 1 {
                                NumiInsetDivider(leadingInset: NumiSpacing.s4)
                            }
                        }
                    }
                    .numiCard()
                }

                if paymentAccount != nil, plan.nextPendingInstallmentPeriod(from: periods) != nil {
                    Button {
                        showSettleConfirm = true
                    } label: {
                        HStack {
                            NumiSymbol(systemName: "checkmark.seal", size: 21)
                            Text(NumiLocalized.string("installment.settle"))
                            Spacer()
                        }
                        .font(NumiFont.bodyStrong)
                        .foregroundStyle(NumiColor.accentDeep)
                        .padding(.vertical, 14)
                        .padding(.horizontal, NumiSpacing.s4)
                        .numiCard()
                    }
                    .buttonStyle(NumiPressStyle())
                    .accessibilityIdentifier("action.settleInstallment")
                }

                // Delete button
                Button {
                    showDeleteConfirm = true
                } label: {
                    HStack {
                        Spacer()
                        Text(NumiLocalized.string("installment.delete.title"))
                            .font(NumiFont.bodyStrong)
                            .foregroundStyle(NumiColor.negativeText)
                        Spacer()
                    }
                    .padding(.vertical, 14)
                    .numiCard()
                }
                .buttonStyle(NumiPressStyle())
            }
            .padding(NumiSpacing.s5)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .accessibilityIdentifier("scroll.installmentDetail")
        .background(NumiColor.surfacePage)
        .navigationTitle(NumiLocalized.string("installment.detail"))
        .modifier(LargeTitleNavigationChrome())
        .numiSheet(item: $editingPeriod) { period in
            NumiDaySheet(title: NumiLocalized.string("installment.adjust.date"), initial: period.dueDate,
                         prefix: "adjust", confirm: NumiLocalized.string("common.save"),
                         context: periodContext(period)) { updatedDate in
                var updated = period
                updated.dueDate = updatedDate
                onUpdatePeriod(updated)
                editingPeriod = nil
            }
        }
        .numiSheet(item: $recordingPeriod) { period in
            NumiDaySheet(title: NumiLocalized.string("plan.record"), initial: period.dueDate,
                         prefix: "payment", confirm: NumiLocalized.string("common.confirm"),
                         context: [paymentAccount?.localizedDisplayName, periodContext(period)]
                            .compactMap { $0 }.joined(separator: " · ")) { occurredAt in
                onRecordPayment(period, occurredAt)
                recordingPeriod = nil
            }
        }
        .numiPrompt(NumiLocalized.string("plan.reopen"), isPresented: Binding(
            get: { reopening != nil }, set: { if !$0 { reopening = nil } }
        ), message: NumiLocalized.string("plan.reopenHint"), confirm: NumiLocalized.string("common.confirm"),
                    destructive: true, action: { [reopening] in
            if let reopening { updateStatus(reopening) }
        })
        .numiPrompt(
            NumiLocalized.string("installment.delete.confirm", plan.name),
            isPresented: $showDeleteConfirm,
            message: NumiLocalized.string("installment.delete.msg"),
            confirm: NumiLocalized.string("installment.delete.title"), destructive: true,
            action: onDelete
        )
        .numiPrompt(
            NumiLocalized.string("installment.settle.confirm", plan.name),
            isPresented: $showSettleConfirm,
            message: paymentAccount.map { NumiLocalized.string("plan.settleAccount", $0.localizedDisplayName) },
            confirm: NumiLocalized.string("installment.settle"),
            action: { onSettlePlan(plan) }
        )
        .toolbar {
            ToolbarItem(placement: .trailingBar) {
                HStack(spacing: NumiSpacing.s3) {
                    Button {
                        onEdit()
                    } label: {
                        NumiSymbol(systemName: "square.and.pencil", size: 22)
                            .foregroundStyle(NumiColor.accentDeep)
                    }
                    .accessibilityLabel(NumiLocalized.string("common.edit"))

                    ShareLink(item: shareText) {
                        NumiSymbol(systemName: "square.and.arrow.up", size: 22)
                            .foregroundStyle(NumiColor.accentDeep)
                    }
                    .accessibilityLabel(NumiLocalized.string("common.share"))
                }
            }
        }
    }

    private var shareText: String {
        """
        【\(NumiLocalized.string( "installment.title"))】\(plan.name)
        \(NumiLocalized.string( "installment.total"))：\(plan.totalAmount.formatted())
        \(NumiLocalized.string("nm.payment", plan.nextAmount(in: periods).formatted()))
        \(NumiLocalized.string("installment.progress.n", paidCount, plan.periodCount))
        """
    }

    private func detailRow(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
                .font(NumiFont.body)
                .foregroundStyle(NumiColor.textSecondary)
            Spacer()
            Text(value)
                .font(NumiFont.body)
                .foregroundStyle(NumiColor.textPrimary)
        }
    }
}
