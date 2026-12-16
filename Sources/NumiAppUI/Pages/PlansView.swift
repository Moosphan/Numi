import SwiftUI
import NumiCore

public struct BudgetCardModel: Identifiable, Equatable {
    public let id: UUID
    public let persistedBudgetID: UUID?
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
        unavailable: Bool = false
    ) {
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
    private let onSaveBudget: (UUID?, BudgetPeriod, Money, Bool, Bool, UUID?, UUID?) -> Void
    private let onAddSubscription: (Subscription) -> Void
    private let onUpdateSubscription: (Subscription) -> Void
    private let onDeleteSubscription: (UUID) -> Void
    private let onSkipSubscriptionBilling: (UUID) -> Void
    private let onRecordSubscriptionBilling: (UUID) -> Void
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
        onSaveBudget: @escaping (UUID?, BudgetPeriod, Money, Bool, Bool, UUID?, UUID?) -> Void = { _, _, _, _, _, _, _ in },
        onAddSubscription: @escaping (Subscription) -> Void = { _ in },
        onUpdateSubscription: @escaping (Subscription) -> Void = { _ in },
        onDeleteSubscription: @escaping (UUID) -> Void = { _ in },
        onSkipSubscriptionBilling: @escaping (UUID) -> Void = { _ in },
        onRecordSubscriptionBilling: @escaping (UUID) -> Void = { _ in },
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
        .navigationDestination(item: $selectedSubscription) { sub in
            SubscriptionDetailView(
                subscription: sub,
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
                categories: categories,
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
                otherBudgetScopes: budgets
                    .filter { $0.id != draft.id }
                    .map {
                        BudgetScope(
                            period: $0.period,
                            categoryID: $0.categoryID,
                            accountID: $0.accountID
                        )
                    }
            ) { savedDraft in
                guard let amount = try? Money(decimalString: savedDraft.amountText, currencyCode: savedDraft.currencyCode) else {
                    return
                }
                onSaveBudget(
                    savedDraft.persistedBudgetID,
                    savedDraft.period,
                    amount,
                    savedDraft.isEnabled,
                    savedDraft.isRolloverEnabled,
                    savedDraft.categoryID,
                    savedDraft.accountID
                )
                editingDraft = nil
            }
            .presentationDetents([.medium])
        }
        .numiSheet(isPresented: $showAddSubscription) {
            SubscriptionFormView(categories: categories, accounts: accounts, defaultCurrencyCode: defaultCurrencyCode,
                                 creation: subscriptionRequest) { sub in
                var copy = sub
                copy.ledgerID = ledger?.id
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
                existing: plan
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
        let account = accounts.first { $0.id == accountID } ?? (accountID == nil ? accounts.first : nil)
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

    private var subscriptionsSection: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            PlanSectionHeader(
                title: NumiLocalized.string( "subscription.title"),
                trailingText: nil,
                accessibilityIdentifier: "plans.section.subscriptions"
            )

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
                ForEach(subscriptions) { sub in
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
                    Text("\(sub.billingCycleLabel) · \(privacyAmountDisplayPolicy.display(sub.amount))")
                        .font(NumiFont.bodySmall)
                        .foregroundStyle(NumiColor.textSecondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(NumiLocalized.string("subscription.next.billing"))
                        .font(NumiFont.caption)
                        .foregroundStyle(NumiColor.textTertiary)
                    Text(sub.nextBillingDate.numiFormatted(.dateTime.month().day()))
                        .font(NumiFont.bodySmall)
                        .foregroundStyle(NumiColor.textPrimary)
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

            Button {
                var updated = sub
                updated.isEnabled.toggle()
                onUpdateSubscription(updated)
            } label: {
                Label(
                    sub.isEnabled ? "subscription.pause" : "subscription.resume",
                    picnicSymbol: sub.isEnabled ? "pause.circle" : "play.circle"
                )
            }

            if sub.isEnabled {
                if sub.nextBillingDate <= Date() {
                    Button {
                        onRecordSubscriptionBilling(sub.id)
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

    private func startAddingSubscription() {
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
        \(NumiLocalized.string( "record.amount"))：\(privacyAmountDisplayPolicy.display(sub.amount))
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
        orderedBudgets.first { $0.period == .month && $0.categoryID == nil && $0.accountID == nil }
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
        case .week: 0
        case .month: 1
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
                    model.carriedOverAmount.minorUnits > 0 ? "budget.used.available" : "budget.used.budget"
                ))
                    .font(NumiFont.footnote)
                    .foregroundStyle(NumiColor.textTertiary)
                if model.carriedOverAmount.minorUnits > 0 {
                    Text(NumiLocalized.string(
                        "budget.rollover.base",
                        privacyAmountDisplayPolicy.display(model.amount)
                    ))
                    .font(NumiFont.caption)
                    .foregroundStyle(NumiColor.textTertiary)
                    Label(
                        NumiLocalized.string(
                            "budget.rollover.carried",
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
        return switch model.period {
        case .week: NumiLocalized.string( "budget.weekly")
        case .month: NumiLocalized.string( "budget.monthly")
        }
    }

    private var subtitle: String {
        return periodSubtitle
    }

    private var periodSubtitle: String {
        switch model.period {
        case .week: NumiLocalized.string( "budget.this.week.expense")
        case .month: NumiLocalized.string( "budget.this.month.expense")
        }
    }

    private var iconName: String {
        "wallet.bifold"
    }

    private var progress: CGFloat {
        guard model.availableAmount.minorUnits > 0 else { return 0 }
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
            minorUnits: max(-model.status.remaining.minorUnits, 0),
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
        self.requiresScope = false
        self.period = model.period
        self.amountText = Self.decimalText(for: model.amount)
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

    private static func decimalText(for money: Money) -> String {
        let scale = Money.scale(for: money.currencyCode)
        let sign = money.minorUnits < 0 ? "-" : ""
        let absolute = abs(money.minorUnits)
        let whole = absolute / scale
        let fractionDigits = Money.fractionDigits(for: money.currencyCode)
        guard fractionDigits > 0 else { return "\(sign)\(whole)" }
        let fraction = absolute % scale
        return "\(sign)\(whole).\(String(format: "%0\(fractionDigits)lld", fraction))"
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
    private let otherBudgetScopes: [BudgetScope]
    private let onSave: (BudgetDraft) -> Void
    private let categories: [NumiCore.Category]
    private let accounts: [Account]

    init(
        draft: BudgetDraft,
        categories: [NumiCore.Category],
        accounts: [Account],
        otherBudgetScopes: [BudgetScope],
        onSave: @escaping (BudgetDraft) -> Void
    ) {
        self._draft = State(initialValue: draft)
        self.originalCategoryID = draft.categoryID
        self.originalAccountID = draft.accountID
        self.categories = categories.filter { $0.kind == .expense && !$0.isHidden }
        self.accounts = accounts.filter { !$0.isHidden }
        self.otherBudgetScopes = otherBudgetScopes
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            NumiForm {
                Section {
                    TextField(NumiLocalized.string("budget.amount"), text: $draft.amountText)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .monospacedDigit()
                        .accessibilityIdentifier("input.budgetAmount")

                    Button {
                        draft.isEnabled.toggle()
                    } label: {
                        HStack(spacing: NumiSpacing.s3) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(NumiLocalized.string("budget.enable"))
                                Text(NumiLocalized.string("budget.enable.desc"))
                                    .font(NumiFont.footnote)
                                    .foregroundStyle(NumiColor.textTertiary)
                            }
                            Spacer()
                            Toggle(NumiLocalized.string( "budget.enable"), isOn: $draft.isEnabled)
                                .toggleStyle(NumiSwitchStyle(showsLabel: false))
                                .allowsHitTesting(false)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(NumiPressStyle())
                    .accessibilityIdentifier("toggle.budgetEnabled")

                    Toggle(isOn: Binding(
                        get: { draft.isRolloverEnabled },
                        set: { setRollover($0) }
                    )) {
                        HStack(spacing: NumiSpacing.s3) {
                            NumiSymbol(systemName: "arrow.turn.down.right", size: 21)
                                .foregroundStyle(NumiColor.accentDeep)
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: NumiSpacing.s2) {
                                    Text(NumiLocalized.string("budget.rollover.title"))
                                        .foregroundStyle(NumiColor.textPrimary)
                                    Text("Pro")
                                        .numiBadge()
                                }
                                Text(NumiLocalized.string("budget.rollover.detail"))
                                    .font(NumiFont.footnote)
                                    .foregroundStyle(NumiColor.textTertiary)
                            }
                            Spacer()
                        }
                    }
                    .tint(NumiColor.accentDeep)
                    .disabled(!draft.isEnabled)
                    .accessibilityIdentifier("toggle.budgetRollover")
                } header: {
                    Text(title).numiSectionHeading()
                } footer: {
                    Text(NumiLocalized.string("budget.local.desc"))
                }

                Section(NumiLocalized.string("budget.scope")) {
                    Picker(NumiLocalized.string("budget.category"), selection: $draft.categoryID) {
                        Text(NumiLocalized.string("budget.all.categories")).tag(UUID?.none)
                        ForEach(categories) { category in
                            Text(category.localizedDisplayName).tag(Optional(category.id))
                        }
                    }
                    Picker(NumiLocalized.string("budget.account"), selection: $draft.accountID) {
                        Text(NumiLocalized.string("budget.all.accounts")).tag(UUID?.none)
                        ForEach(accounts) { account in
                            Text(account.localizedDisplayName).tag(Optional(account.id))
                        }
                    }
                }
            }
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
            message: NumiLocalized.string("budget.rollover.disable.message", draft.carriedOverAmount.formatted()),
            confirm: NumiLocalized.string("budget.rollover.disable.confirm"), icon: "alert", destructive: true,
            action: { draft.isRolloverEnabled = false }
        )
        .membershipPaywall(context: $membershipPaywallContext)
    }

    private var title: String {
        switch draft.period {
        case .week: NumiLocalized.string( "budget.weekly")
        case .month: NumiLocalized.string( "budget.monthly")
        }
    }

    private var canSave: Bool {
        guard let amount = try? Money(decimalString: draft.amountText, currencyCode: draft.currencyCode) else {
            return false
        }
        return amount.minorUnits >= 0
            && (!draft.requiresScope || AdvancedBudgetCreationPolicy.hasScope(
                categoryID: draft.categoryID,
                accountID: draft.accountID
            ))
    }

    private func save() {
        guard !BudgetScopeConflictPolicy.hasConflict(
            existingScopes: otherBudgetScopes,
            period: draft.period,
            categoryID: draft.categoryID,
            accountID: draft.accountID
        ) else {
            showsScopeConflict = true
            return
        }
        onSave(draft)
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
            if draft.isRolloverEnabled, draft.carriedOverAmount.minorUnits > 0 {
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
    @State private var draftID = UUID()
    @State private var name = ""
    @State private var logo: PlanLogo?
    @State private var note = ""
    @State private var amountText = ""
    @State private var cycle: SubscriptionCycle = .monthly
    @State private var customIntervalValueText = "1"
    @State private var customIntervalUnit: SubscriptionIntervalUnit = .month
    @State private var categoryID: UUID?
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
         existing: Subscription? = nil, creation: MembershipFeatureRequest? = nil, onSave: @escaping (Subscription) -> Void) {
        self.creation = existing == nil ? creation : nil
        self.categories = categories
        self.accounts = accounts
        self.defaultCurrencyCode = defaultCurrencyCode
        self.existing = existing
        _logo = State(initialValue: existing?.logo)
        self.onSave = onSave
        if let sub = existing {
            _name = State(initialValue: sub.name)
            _amountText = State(initialValue: Self.decimalText(for: sub.amount))
            _cycle = State(initialValue: sub.cycle)
            _customIntervalValueText = State(initialValue: sub.customInterval.map { String($0.value) } ?? "1")
            _customIntervalUnit = State(initialValue: sub.customInterval?.unit ?? .month)
            _categoryID = State(initialValue: sub.categoryID)
            _accountID = State(initialValue: sub.accountID)
            _nextBillingDate = State(initialValue: sub.nextBillingDate)
            _note = State(initialValue: sub.note)
        }
    }

    var body: some View {
        let amount = try? Money(decimalString: amountText, currencyCode: currencyCode)
        let draft = makeDraft(amount: amount ?? .zero(currencyCode: currencyCode))
        let hasValidInterval = cycle != .custom || (draft.customInterval != nil && draft.advanced() != nil)
        let canSave = !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && amount != nil && hasValidInterval
        NavigationStack {
            NumiForm {
                Section {
                    TextField(NumiLocalized.string("subscription.name"), text: $name)
                        .accessibilityIdentifier("input.subscriptionName")
                    TextField(NumiLocalized.string("subscription.amount"), text: $amountText)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .monospacedDigit()
                        .accessibilityIdentifier("input.subscriptionAmount")
                    TextField(NumiLocalized.string("record.note"), text: $note)
                        .accessibilityIdentifier("input.subscriptionNote")
                    PlanLogoField(logo: $logo, fallback: "repeat")
                } header: {
                    Text(NumiLocalized.string("subscription.info")).numiSectionHeading()
                }

                Section {
                    Picker(NumiLocalized.string("subscription.cycle"), selection: $cycle) {
                        ForEach(SubscriptionCycle.allCases, id: \.self) { c in
                            Text(c.displayName).tag(c)
                        }
                    }
                    .accessibilityIdentifier("picker.subscriptionCycle")

                    if cycle == .custom {
                        TextField(NumiLocalized.string("subscription.interval.value"), text: $customIntervalValueText)
                            #if os(iOS)
                            .keyboardType(.numberPad)
                            #endif
                            .monospacedDigit()
                            .accessibilityIdentifier("input.subscriptionCustomIntervalValue")

                        Picker(NumiLocalized.string("subscription.interval.unit"), selection: $customIntervalUnit) {
                            ForEach(SubscriptionIntervalUnit.allCases, id: \.self) { unit in
                                Text(unit.displayName).tag(unit)
                            }
                        }
                        .accessibilityIdentifier("picker.subscriptionCustomIntervalUnit")
                    }

                    NumiAccountPickerRow(
                        title: NumiLocalized.string("record.account"),
                        accounts: compatibleAccounts,
                        selectedAccountID: $accountID,
                        accessibilityIdentifier: "picker.subscriptionAccount"
                    )

                    DatePicker(NumiLocalized.string("billing.start"), selection: $nextBillingDate, displayedComponents: .date)
                        .accessibilityIdentifier("picker.subscriptionNextDate")
                    if !hasValidInterval {
                        Text(NumiLocalized.string("billing.invalid"))
                            .font(NumiFont.footnote)
                            .foregroundStyle(NumiColor.negativeText)
                    } else if draft.isEnabled {
                        SubscriptionSchedulePreview(subscription: draft)
                            .padding(.vertical, NumiSpacing.s1)
                    }
                } header: {
                    Text(NumiLocalized.string("subscription.billing.setting")).numiSectionHeading()
                } footer: {
                    if draft.isEnabled {
                        Text(NumiLocalized.string(needsConfirmation ? "billing.manual" : "billing.automatic"))
                    }
                }
            }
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
        sub.categoryID = categoryID
        sub.accountID = accountID
        sub.note = note
        sub.logo = logo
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

    private static func decimalText(for money: Money) -> String {
        let scale = Money.scale(for: money.currencyCode)
        let sign = money.minorUnits < 0 ? "-" : ""
        let absolute = abs(money.minorUnits)
        let whole = absolute / scale
        let fractionDigits = Money.fractionDigits(for: money.currencyCode)
        guard fractionDigits > 0 else { return "\(sign)\(whole)" }
        let fraction = absolute % scale
        return "\(sign)\(whole).\(String(format: "%0\(fractionDigits)lld", fraction))"
    }
}

// MARK: - Installment Form

private struct InstallmentFormView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var logo: PlanLogo?
    @State private var totalAmountText = ""
    @State private var periodCountText = "12"
    @State private var feePerPeriodText = "0"
    @State private var note = ""
    @State private var firstPaymentDate = Date()
    @State private var accountID: UUID?
    @State private var categoryID: UUID?

    private let categories: [NumiCore.Category]
    private let existing: InstallmentPlan?
    private let accounts: [Account]
    private let defaultCurrencyCode: String
    private let onSave: (InstallmentPlan) -> Void
    private let creation: MembershipFeatureRequest?
    @State private var paywall: MembershipPaywallContext?

    init(categories: [NumiCore.Category], accounts: [Account], defaultCurrencyCode: String = "CNY",
         existing: InstallmentPlan? = nil, creation: MembershipFeatureRequest? = nil, onSave: @escaping (InstallmentPlan) -> Void) {
        self.creation = existing == nil ? creation : nil
        self.categories = categories
        self.accounts = accounts
        self.defaultCurrencyCode = defaultCurrencyCode
        self.existing = existing
        _logo = State(initialValue: existing?.logo)
        self.onSave = onSave
        if let plan = existing {
            _name = State(initialValue: plan.name)
            _totalAmountText = State(initialValue: Self.decimalText(for: plan.totalAmount))
            _periodCountText = State(initialValue: "\(plan.periodCount)")
            _feePerPeriodText = State(initialValue: Self.decimalText(for: plan.feePerPeriod))
            _note = State(initialValue: plan.note)
            _firstPaymentDate = State(initialValue: plan.firstPaymentDate)
            _accountID = State(initialValue: plan.accountID)
            _categoryID = State(initialValue: plan.categoryID)
        } else {
            _accountID = State(initialValue: accounts.first?.id)
            _categoryID = State(initialValue: categories.first(where: { $0.kind == .expense })?.id)
        }
    }

    var body: some View {
        NavigationStack {
            NumiForm {
                Section {
                    TextField(NumiLocalized.string("installment.name"), text: $name)
                        .accessibilityIdentifier("input.installmentName")
                    TextField(NumiLocalized.string("installment.total"), text: $totalAmountText)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .monospacedDigit()
                        .accessibilityIdentifier("input.installmentTotal")
                    TextField(NumiLocalized.string("record.note"), text: $note)
                        .accessibilityIdentifier("input.installmentNote")
                    PlanLogoField(logo: $logo, fallback: "creditcard")
                } header: {
                    Text(NumiLocalized.string("installment.info")).numiSectionHeading()
                }

                Section {
                    TextField(NumiLocalized.string("installment.periods"), text: $periodCountText)
                        #if os(iOS)
                        .keyboardType(.numberPad)
                        #endif
                        .accessibilityIdentifier("input.installmentPeriods")
                    TextField(NumiLocalized.string("installment.fee"), text: $feePerPeriodText)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .monospacedDigit()
                        .accessibilityIdentifier("input.installmentFee")
                    NumiAccountPickerRow(
                        title: NumiLocalized.string("record.account"),
                        accounts: compatibleAccounts,
                        selectedAccountID: $accountID,
                        accessibilityIdentifier: "picker.installmentAccount"
                    )
                    DatePicker("installment.first.date", selection: $firstPaymentDate, displayedComponents: .date)
                        .accessibilityIdentifier("picker.installmentFirstDate")
                } header: {
                    Text(NumiLocalized.string("installment.setting")).numiSectionHeading()
                } footer: {
                    Text(NumiLocalized.string("installment.calc.desc"))
                }
            }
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
                        guard let total = try? Money(decimalString: totalAmountText, currencyCode: currencyCode),
                              let count = Int(periodCountText), count > 0 else { return }
                        let fee = (try? Money(decimalString: feePerPeriodText.isEmpty ? "0" : feePerPeriodText, currencyCode: currencyCode)) ?? .zero(currencyCode: currencyCode)
                        var plan = InstallmentPlan(
                            id: existing?.id ?? UUID(),
                            ledgerID: existing?.ledgerID,
                            name: name,
                            totalAmount: total,
                            feePerPeriod: fee,
                            periodCount: count,
                            firstPaymentDate: firstPaymentDate,
                            accountID: accountID,
                            categoryID: categoryID,
                            note: note
                        )
                        plan.logo = logo
                        onSave(plan)
                    }
                    .disabled(!canSave)
                    .accessibilityIdentifier("action.saveInstallment")
                }
            }
        }
        .membershipPaywall(context: $paywall, returnToDraft: true)
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (try? Money(decimalString: totalAmountText, currencyCode: currencyCode)) != nil
            && (Int(periodCountText) ?? 0) > 0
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

    private static func decimalText(for money: Money) -> String {
        let scale = Money.scale(for: money.currencyCode)
        let sign = money.minorUnits < 0 ? "-" : ""
        let absolute = abs(money.minorUnits)
        let whole = absolute / scale
        let fractionDigits = Money.fractionDigits(for: money.currencyCode)
        guard fractionDigits > 0 else { return "\(sign)\(whole)" }
        let fraction = absolute % scale
        return "\(sign)\(whole).\(String(format: "%0\(fractionDigits)lld", fraction))"
    }
}

private struct InstallmentPeriodDateEditor: View {
    let period: InstallmentPeriod
    let onSave: (Date) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var dueDate: Date

    init(period: InstallmentPeriod, onSave: @escaping (Date) -> Void) {
        self.period = period
        self.onSave = onSave
        _dueDate = State(initialValue: period.dueDate)
    }

    var body: some View {
        NavigationStack {
            NumiForm {
                DatePicker("installment.adjust.date", selection: $dueDate, displayedComponents: .date)
            }
            .navigationTitle(NumiLocalized.string("installment.adjust.date"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NumiLocalized.string("common.cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(NumiLocalized.string("installment.adjust.date.save")) {
                        onSave(dueDate)
                    }
                }
            }
        }
    }
}

private struct InstallmentPaymentDateEditor: View {
    let period: InstallmentPeriod
    let onSave: (Date) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var occurredAt: Date

    init(period: InstallmentPeriod, onSave: @escaping (Date) -> Void) {
        self.period = period
        self.onSave = onSave
        _occurredAt = State(initialValue: period.dueDate)
    }

    var body: some View {
        NavigationStack {
            NumiForm {
                DatePicker("record.date", selection: $occurredAt, displayedComponents: .date)
                    .accessibilityIdentifier("picker.installmentPaymentDate")
            }
            .navigationTitle(NumiLocalized.string("installment.record.payment"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NumiLocalized.string("common.cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(NumiLocalized.string("installment.record.payment")) {
                        onSave(occurredAt)
                    }
                    .accessibilityIdentifier("action.saveInstallmentPaymentDate")
                }
            }
        }
    }
}

// MARK: - Subscription Detail View

private struct SubscriptionDetailView: View {
    @Environment(\.privacyAmountDisplayPolicy) private var privacyAmountDisplayPolicy
    let subscription: Subscription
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
                            Text(subscription.isEnabled ? NumiLocalized.string( "budget.normal") : NumiLocalized.string( "budget.disabled"))
                                .font(NumiFont.bodySmall)
                                .foregroundStyle(subscription.isEnabled ? NumiColor.positiveText : NumiColor.textTertiary)
                        }
                    }

                    NumiInsetDivider(leadingInset: 0, trailingInset: 0)

                    detailRow(NumiLocalized.string( "subscription.amount"), value: privacyAmountDisplayPolicy.display(subscription.amount))
                    detailRow(NumiLocalized.string( "subscription.cycle"), value: subscription.billingCycleLabel)
                    if !subscription.isEnabled {
                        detailRow(NumiLocalized.string("subscription.next.billing"), value: subscription.nextBillingDate.numiFormatted(.dateTime.year().month().day()))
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

                if subscription.isEnabled {
                    SubscriptionSchedulePreview(subscription: subscription)
                        .padding(NumiSpacing.s4)
                        .numiCard()
                }

                PlanReminderRow(id: .subscription(subscription.id))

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
    let categories: [NumiCore.Category]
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
                    detailRow(NumiLocalized.string("installment.periods"), value: NumiLocalized.string("installment.progress.n", plan.periodCount, plan.periodCount))
                    if plan.feePerPeriod.minorUnits > 0 {
                        detailRow(NumiLocalized.string( "installment.fee"), value: privacyAmountDisplayPolicy.display(plan.feePerPeriod))
                    }
                    detailRow(NumiLocalized.string( "installment.first.date"), value: plan.firstPaymentDate.numiFormatted(.dateTime.year().month().day()))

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
                                Button {
                                    var updated = period
                                    if period.isSkipped {
                                        updated.isSkipped = false
                                        updated.isRecorded = false
                                    } else {
                                        updated.isPaid.toggle()
                                        updated.isRecorded = updated.isPaid
                                    }
                                    onUpdatePeriod(updated)
                                } label: {
                                    periodSummary(period)
                                }
                                .buttonStyle(NumiPressStyle())
                                .accessibilityIdentifier("installment.period.\(period.periodIndex).toggle")

                                if !period.isPaid && !period.isSkipped && period.transactionID == nil {
                                    HStack(spacing: 0) {
                                        Button {
                                            editingPeriod = period
                                        } label: {
                                            NumiSymbol(systemName: "calendar.badge.clock", size: 22)
                                                .foregroundStyle(NumiColor.textSecondary)
                                                .frame(width: 44, height: 44)
                                        }
                                        .buttonStyle(NumiPressStyle())
                                        .accessibilityLabel(NumiLocalized.string("installment.adjust.date"))
                                        .accessibilityIdentifier("installment.period.\(period.periodIndex).adjustDate")

                                        Button {
                                            recordingPeriod = period
                                        } label: {
                                            NumiSymbol(systemName: "checkmark.circle", size: 21)
                                                .foregroundStyle(NumiColor.accentDeep)
                                                .frame(width: 44, height: 44)
                                        }
                                        .buttonStyle(NumiPressStyle())
                                        .accessibilityLabel(NumiLocalized.string("installment.record.payment"))
                                        .accessibilityIdentifier("installment.period.\(period.periodIndex).record")

                                        Button {
                                            onSkipPeriod(period)
                                        } label: {
                                            NumiSymbol(systemName: "minus.circle", size: 21)
                                                .foregroundStyle(NumiColor.textSecondary)
                                                .frame(width: 44, height: 44)
                                        }
                                        .buttonStyle(NumiPressStyle())
                                        .accessibilityLabel(NumiLocalized.string("installment.skip"))
                                        .accessibilityIdentifier("installment.period.\(period.periodIndex).skip")
                                    }
                                }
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

                if paidCount < plan.periodCount {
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
            InstallmentPeriodDateEditor(period: period) { updatedDate in
                var updated = period
                updated.dueDate = updatedDate
                onUpdatePeriod(updated)
                editingPeriod = nil
            }
        }
        .numiSheet(item: $recordingPeriod) { period in
            InstallmentPaymentDateEditor(period: period) { occurredAt in
                onRecordPayment(period, occurredAt)
                recordingPeriod = nil
            }
        }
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
