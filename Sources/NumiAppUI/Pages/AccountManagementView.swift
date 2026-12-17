import SwiftUI
import Foundation
import NumiCore

public struct AccountManagementView: View {
    @ObservedObject private var themeController = NumiThemeController.shared
    @Environment(\.privacyAmountDisplayPolicy) private var privacyAmountDisplayPolicy
    @AppStorage("app.currency.default") private var defaultCurrencyCode = "CNY"
    @ObservedObject private var membership = MembershipController.shared
    @State private var localAccounts: [Account]
    @State private var editingDraft: AccountDraft?
    @State private var pendingDelete: Account?
    @State private var membershipPaywallContext: MembershipPaywallContext?

    private let accounts: [Account]
    private let transactions: [NumiCore.Transaction]
    private let categories: [NumiCore.Category]
    private let exchangeRateHistory: ExchangeRateHistory
    private let onVisibilityChange: (Account, Bool) -> Void
    private let onCreate: (AccountDraft) -> Void
    private let onUpdate: (Account, AccountDraft) -> Void
    private let onDelete: ((Account) -> Void)?

    public init(
        accounts: [Account],
        transactions: [NumiCore.Transaction] = [],
        categories: [NumiCore.Category] = [],
        exchangeRateHistory: ExchangeRateHistory = ExchangeRateHistory(),
        onVisibilityChange: @escaping (Account, Bool) -> Void,
        onCreate: @escaping (AccountDraft) -> Void = { _ in },
        onUpdate: @escaping (Account, AccountDraft) -> Void = { _, _ in },
        onDelete: ((Account) -> Void)? = nil
    ) {
        self.accounts = accounts
        self.transactions = transactions
        self.categories = categories
        self.exchangeRateHistory = exchangeRateHistory
        self._localAccounts = State(initialValue: accounts)
        self.onVisibilityChange = onVisibilityChange
        self.onCreate = onCreate
        self.onUpdate = onUpdate
        self.onDelete = onDelete
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NumiSpacing.s5) {
                assetTotalCard
                MembershipLimitNotice(request: creationRequest)

                VStack(alignment: .leading, spacing: NumiSpacing.s3) {
                    Text(NumiLocalized.string("account.section"))
                        .font(NumiFont.rounded(size: 18, weight: .semibold))
                        .foregroundStyle(NumiColor.textSecondary)

                    VStack(spacing: 0) {
                        ForEach(visibleRows) { account in
                            NavigationLink {
                                AccountDetailView(
                                    account: account,
                                    transactions: transactionsForAccount(account),
                                    categories: categories
                                ) { amount, reason in
                                    var draft = AccountDraft.existing(account)
                                    draft.balanceText = AccountDraft.decimalText(for: amount)
                                    draft.checkReason = reason
                                    save(draft)
                                }
                            } label: {
                                accountRow(account)
                            }
                            .buttonStyle(NumiPressStyle())
                            if account.id != visibleRows.last?.id {
                                NumiInsetDivider(leadingInset: 36 + NumiSpacing.s3)
                            }
                        }
                    }
                    .numiCard()
                }
            }
            .padding(.horizontal, NumiSpacing.s5)
            .padding(.top, NumiSpacing.s4)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .accessibilityIdentifier("scroll.accountManagement")
        .background(NumiColor.surfacePage)
        .navigationTitle(NumiLocalized.string("account.title"))
        .modifier(LargeTitleNavigationChrome())
        .tint(NumiColor.accentDeep)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    startCreatingAccount()
                } label: {
                    NumiSymbol(systemName: "plus", size: 22)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(NumiLocalized.string("account.add"))
                .accessibilityIdentifier("action.addAccount")
            }
        }
        .numiSheet(item: $editingDraft) { draft in
            AccountFormView(draft: draft, creation: draft.sourceAccount == nil ? creationRequest : nil,
                            defaultCurrencyCode: defaultCurrencyCode) { savedDraft in
                save(savedDraft)
            }
        }
        .membershipPaywall(context: $membershipPaywallContext)
        .numiPrompt(
            NumiLocalized.string("account.delete.confirm"),
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            message: pendingDelete?.localizedDisplayName,
            confirm: NumiLocalized.string("common.delete"), destructive: true,
            action: { [pendingDelete] in
                if let account = pendingDelete { onDelete?(account) }
            }
        )
        .onChange(of: accounts) { _, newValue in
            localAccounts = newValue
        }
    }

    private var visibleRows: [Account] {
        localAccounts.sortedForLocalizedDisplay()
    }

    private var assetTotalCard: some View {
        let summary = assetSummary
        return VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            Text(NumiLocalized.string("account.total.asset"))
                .font(NumiFont.bodySmall)
                .foregroundStyle(NumiColor.textSecondary)
            Text(privacyAmountDisplayPolicy.display(summary.total))
                .font(NumiFont.title)
                .foregroundStyle(NumiColor.textPrimary)
                .monospacedDigit()

            if summary.includedAccountCount > 0 {
                Text(assetSummaryStatus(for: summary))
                    .font(NumiFont.footnote)
                    .foregroundStyle(assetSummaryColor(for: summary))
                    .padding(.top, NumiSpacing.s1)
            }

            Text(NumiLocalized.string("account.info.desc"))
                .font(NumiFont.footnote)
                .foregroundStyle(NumiColor.textTertiary)
                .padding(.top, NumiSpacing.s1)
        }
        .padding(NumiSpacing.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .numiCard()
    }

    private var creationRequest: MembershipFeatureRequest { .createAccount(currentCount: localAccounts.count) }

    private func startCreatingAccount() {
        switch membership.decision(for: creationRequest) {
        case .granted:
            editingDraft = .new(currencyCode: defaultCurrencyCode)
        case .blocked(let context):
            membershipPaywallContext = context
        }
    }

    private var assetSummary: AccountAssetSummary {
        AccountAssetSummary.calculate(
            accounts: localAccounts,
            targetCurrencyCode: defaultCurrencyCode,
            exchangeRateHistory: exchangeRateHistory,
            at: Date()
        )
    }

    private func assetSummaryStatus(for summary: AccountAssetSummary) -> String {
        if summary.unavailableAccountCount == 0 {
            return NumiLocalized.string(
                "account.total.asset.converted",
                summary.convertedAccountCount
            )
        }
        return NumiLocalized.string(
            "account.total.asset.unavailable",
            summary.convertedAccountCount,
            summary.includedAccountCount,
            summary.unavailableAccountCount
        )
    }

    private func assetSummaryColor(for summary: AccountAssetSummary) -> Color {
        summary.unavailableAccountCount == 0 ? NumiColor.textTertiary : NumiColor.negativeText
    }

    private func accountRow(_ account: Account) -> some View {
        HStack(spacing: NumiSpacing.s3) {
            NumiSymbol(systemName: account.type.picnicSymbol, size: 22)
                .numiIconTile(size: 36)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: NumiSpacing.s1) {
                    Text(account.localizedDisplayName)
                        .font(NumiFont.rounded(size: 17, weight: .medium))
                        .foregroundStyle(NumiColor.textPrimary)

                    if isAccountHidden(account.id) {
                        Text(NumiLocalized.string("account.hidden"))
                            .numiBadge(tint: NumiColor.textSecondary, fill: NumiColor.surfaceCardSubtle)
                    }
                }

                HStack(spacing: NumiSpacing.s1) {
                    Text(typeName(for: account.type))
                    Text("·")
                    Text(account.isIncludedInAssets ? NumiLocalized.string( "account.count.asset") : NumiLocalized.string( "account.not.count.asset"))
                        .accessibilityIdentifier("account.includedStatus.\(account.id.uuidString)")
                        .accessibilityValue(account.isIncludedInAssets ? "included" : "excluded")
                }
                .font(NumiFont.footnote)
                .foregroundStyle(NumiColor.textTertiary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(NumiLocalized.string("account.balance"))
                    .font(NumiFont.caption)
                    .foregroundStyle(NumiColor.textTertiary)
                Text(privacyAmountDisplayPolicy.display(account.balance))
                    .font(NumiFont.bodyStrong)
                    .foregroundStyle(NumiColor.textPrimary)
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, NumiSpacing.s4)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NumiColor.surfaceCard)
        .contentShape(Rectangle())
        .contextMenu {
            Button {
                editingDraft = .existing(account)
            } label: {
                Label(NumiLocalized.string("common.edit"), picnicSymbol: "square.and.pencil")
            }
            .accessibilityIdentifier("action.editAccount")

            Button {
                let nextHidden = !isAccountHidden(account.id)
                setAccountHidden(account, isHidden: nextHidden)
                onVisibilityChange(account, nextHidden)
            } label: {
                Label(isAccountHidden(account.id) ? NumiLocalized.string( "category.show") : NumiLocalized.string( "category.hide"),
                      picnicSymbol: isAccountHidden(account.id) ? "eye" : "eye.slash")
            }
            .accessibilityIdentifier("action.visibilityAccount")

            Divider()

            Button(role: .destructive) {
                pendingDelete = account
            } label: {
                Label(NumiLocalized.string("common.delete"), picnicSymbol: "trash")
            }
        }
        .accessibilityIdentifier("account.\(account.id.uuidString)")
    }

    private func transactionsForAccount(_ account: Account) -> [NumiCore.Transaction] {
        transactions
            .filter { $0.accountID == account.id || $0.targetAccountID == account.id }
            .sorted { $0.occurredAt > $1.occurredAt }
    }

    private func save(_ draft: AccountDraft) {
        guard let balance = try? Money(decimalString: draft.balanceText, currencyCode: draft.currencyCode),
              !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return }

        var sanitized = draft.sanitized(balance: balance)
        sanitized.checkReason = draft.checkReason
        if let sourceAccount = draft.sourceAccount {
            updateLocalAccount(sourceAccount, with: sanitized)
            onUpdate(sourceAccount, sanitized)
        } else {
            onCreate(sanitized)
        }
        editingDraft = nil
    }

    private func updateLocalAccount(_ account: Account, with draft: AccountDraft) {
        guard let balance = try? Money(decimalString: draft.balanceText, currencyCode: draft.currencyCode),
              let index = localAccounts.firstIndex(where: { $0.id == account.id })
        else { return }

        localAccounts[index].name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        localAccounts[index].type = draft.type
        localAccounts[index].balance = balance
        localAccounts[index].isIncludedInAssets = draft.isIncludedInAssets
        localAccounts[index].isHidden = draft.isHidden
    }

    private func isAccountHidden(_ accountID: UUID) -> Bool {
        localAccounts.first { $0.id == accountID }?.isHidden ?? true
    }

    private func setAccountHidden(_ account: Account, isHidden: Bool) {
        guard let index = localAccounts.firstIndex(where: { $0.id == account.id }) else {
            return
        }
        localAccounts[index].isHidden = isHidden
    }

    private func typeName(for type: AccountType) -> String {
        switch type {
        case .cash: NumiLocalized.string( "account.type.cash")
        case .debitCard: NumiLocalized.string( "account.type.debitCard")
        case .creditCard: NumiLocalized.string( "account.type.creditCard")
        case .wechat: NumiLocalized.string( "account.type.wechat")
        case .alipay: NumiLocalized.string( "account.type.alipay")
        case .virtual: NumiLocalized.string( "account.type.virtual")
        case .liability: NumiLocalized.string( "account.type.liability")
        case .other: NumiLocalized.string( "account.type.other")
        }
    }
}

public struct AccountDraft: Identifiable {
    public let id: UUID
    public let sourceAccount: Account?
    public var checkReason: String?
    public var name: String
    public var type: AccountType
    public var balanceText: String
    public var currencyCode: String
    public var isIncludedInAssets: Bool
    public var isHidden: Bool

    public init(
        id: UUID = UUID(),
        sourceAccount: Account? = nil,
        name: String,
        type: AccountType,
        balanceText: String,
        currencyCode: String,
        isIncludedInAssets: Bool,
        isHidden: Bool
    ) {
        self.id = id
        self.sourceAccount = sourceAccount
        self.name = name
        self.type = type
        self.balanceText = balanceText
        self.currencyCode = currencyCode
        self.isIncludedInAssets = isIncludedInAssets
        self.isHidden = isHidden
    }

    static func new(currencyCode: String) -> AccountDraft {
        AccountDraft(
            name: "",
            type: .cash,
            balanceText: "0",
            currencyCode: currencyCode,
            isIncludedInAssets: true,
            isHidden: false
        )
    }

    static func existing(_ account: Account) -> AccountDraft {
        AccountDraft(
            sourceAccount: account,
            name: account.name,
            type: account.type,
            balanceText: decimalText(for: account.balance),
            currencyCode: account.balance.currencyCode,
            isIncludedInAssets: account.isIncludedInAssets,
            isHidden: account.isHidden
        )
    }

    func sanitized(balance: Money) -> AccountDraft {
        AccountDraft(
            id: id,
            sourceAccount: sourceAccount,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            type: type,
            balanceText: Self.decimalText(for: balance),
            currencyCode: currencyCode,
            isIncludedInAssets: isIncludedInAssets,
            isHidden: isHidden
        )
    }

    static func decimalText(for money: Money) -> String {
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

private struct AccountFormView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var membership = MembershipController.shared
    @State private var draft: AccountDraft
    @State private var membershipPaywallContext: MembershipPaywallContext?

    private let onSave: (AccountDraft) -> Void

    private let creation: MembershipFeatureRequest?
    private let defaultCurrencyCode: String

    init(draft: AccountDraft, creation: MembershipFeatureRequest?, defaultCurrencyCode: String, onSave: @escaping (AccountDraft) -> Void) {
        self.creation = creation
        self.defaultCurrencyCode = defaultCurrencyCode
        self._draft = State(initialValue: draft)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            NumiForm {
                Section {
                    TextField(NumiLocalized.string("account.name"), text: $draft.name)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("input.accountName")

                    Picker(NumiLocalized.string("account.type"), selection: $draft.type) {
                        ForEach(accountTypes, id: \.self) { type in
                            Label(typeName(for: type), picnicSymbol: type.picnicSymbol)
                                .tag(type)
                        }
                    }
                    .accessibilityIdentifier("picker.accountType")
                } header: {
                    Text(NumiLocalized.string("account.info")).numiSectionHeading()
                }

                Section {
                    TextField(NumiLocalized.string("account.current.balance"), text: $draft.balanceText)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .monospacedDigit()
                        .accessibilityIdentifier("input.accountBalance")

                    if draft.type.supportsCredit {
                        Button {
                            if draft.balanceText.hasPrefix("-") { draft.balanceText.removeFirst() }
                            else { draft.balanceText = "-" + draft.balanceText }
                        } label: {
                            HStack {
                                NumiCheck(selected: draft.balanceText.hasPrefix("-"))
                                Text(NumiLocalized.string("credit.debt"))
                            }
                        }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("credit.debt")
                    }
                    if draft.sourceAccount == nil {
                        NumiCurrencyPickerRow(
                            title: NumiLocalized.string("ledger.currency"),
                            options: currencyOptions,
                            selectedCode: $draft.currencyCode,
                            accessibilityIdentifier: "picker.accountCurrency",
                            onSelectionAttempt: canSelectCurrency
                        )
                    } else {
                        LabeledContent(NumiLocalized.string("ledger.currency")) {
                            Text(draft.currencyCode)
                                .foregroundStyle(NumiColor.textSecondary)
                        }
                    }

                    toggleRow(
                        title: NumiLocalized.string( "account.count.total"),
                        subtitle: NumiLocalized.string( "account.info.desc"),
                        isOn: $draft.isIncludedInAssets,
                        accessibilityIdentifier: "toggle.accountIncludedInAssets"
                    )

                    toggleRow(
                        title: NumiLocalized.string( "account.hide"),
                        subtitle: NumiLocalized.string( "account.info.desc"),
                        isOn: $draft.isHidden,
                        accessibilityIdentifier: "toggle.accountHidden"
                    )
                } header: {
                    Text(NumiLocalized.string("account.balance")).numiSectionHeading()
                } footer: {
                    Text(NumiLocalized.string("account.balance.adjust.desc"))
                }
            }
            .scrollContentBackground(.hidden)
            .background(NumiColor.surfacePage)
            .navigationTitle(draft.sourceAccount == nil ? Text(NumiLocalized.string("account.add")) : Text(NumiLocalized.string("account.edit")))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NumiLocalized.string("common.cancel")) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    MembershipSaveButton(
                        title: NumiLocalized.string("common.save"), creation: creation,
                        additionalRequirement: currencyRequest(draft.currencyCode), paywall: $membershipPaywallContext
                    ) {
                        onSave(draft)
                    }
                    .disabled(!canSave)
                    .accessibilityIdentifier("action.saveAccount")
                }
            }
        }
        .membershipPaywall(context: $membershipPaywallContext, returnToDraft: true)
    }

    private var canSave: Bool {
        !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (try? Money(decimalString: draft.balanceText, currencyCode: draft.currencyCode)) != nil
    }

    private var currencyOptions: [NumiCurrencyOption] {
        CurrencyDefinition.common.map {
            NumiCurrencyOption(code: $0.code, title: $0.name, symbol: $0.symbol)
        }
    }

    private func currencyRequest(_ selectedCurrencyCode: String) -> MembershipFeatureRequest? {
        AccountCurrencySelectionPolicy.featureRequest(
            currentCurrencyCode: defaultCurrencyCode, selectedCurrencyCode: selectedCurrencyCode
        )
    }

    private func canSelectCurrency(_ selectedCurrencyCode: String) -> Bool {
        guard let request = currencyRequest(selectedCurrencyCode) else { return true }

        switch membership.decision(for: request) {
        case .granted:
            return true
        case .blocked(let context):
            membershipPaywallContext = context
            return false
        }
    }

    private func toggleRow(
        title: String,
        subtitle: String,
        isOn: Binding<Bool>,
        accessibilityIdentifier: String
    ) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            HStack(spacing: NumiSpacing.s3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(subtitle)
                        .font(NumiFont.footnote)
                        .foregroundStyle(NumiColor.textTertiary)
                }
                Spacer()
                Toggle(title, isOn: isOn)
                    .toggleStyle(NumiSwitchStyle(showsLabel: false))
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityIdentifier(accessibilityIdentifier)
    }

    private var accountTypes: [AccountType] {
        [.cash, .debitCard, .creditCard, .wechat, .alipay, .virtual, .liability, .other]
    }

    private func typeName(for type: AccountType) -> String {
        switch type {
        case .cash: NumiLocalized.string( "account.type.cash")
        case .debitCard: NumiLocalized.string( "account.type.debitCard")
        case .creditCard: NumiLocalized.string( "account.type.creditCard")
        case .wechat: NumiLocalized.string( "account.type.wechat")
        case .alipay: NumiLocalized.string( "account.type.alipay")
        case .virtual: NumiLocalized.string( "account.type.virtual")
        case .liability: NumiLocalized.string( "account.type.liability")
        case .other: NumiLocalized.string( "account.type.other")
        }
    }
}

// MARK: - AccountDetailView

struct AccountDetailView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ObservedObject private var themeController = NumiThemeController.shared
    @Environment(\.privacyAmountDisplayPolicy) private var privacyAmountDisplayPolicy
    let account: Account
    let transactions: [NumiCore.Transaction]
    let categories: [NumiCore.Category]

    let reconcile: (Money, String) -> Void

    private var expenseTotal: Money {
        let filtered = transactions.filter { $0.type == .expense && $0.reimbursementID == nil }
        guard let first = filtered.first else { return .zero(currencyCode: account.balance.currencyCode) }
        return filtered.dropFirst().reduce(first.amount) { partial, tx in
            (try? partial.adding(tx.amount)) ?? partial
        }
    }

    private var incomeTotal: Money {
        let filtered = transactions.filter { $0.type == .income && $0.reimbursementID == nil }
        guard let first = filtered.first else { return .zero(currencyCode: account.balance.currencyCode) }
        return filtered.dropFirst().reduce(first.amount) { partial, tx in
            (try? partial.adding(tx.amount)) ?? partial
        }
    }

    var body: some View {
        let history = try? AccountHistory(accountID: account.id, current: account.balance, newestFirst: transactions, checks: account.checks ?? [])
        ScrollView {
            VStack(alignment: .leading, spacing: NumiSpacing.s5) {
                // 账户信息卡片
                VStack(alignment: .leading, spacing: NumiSpacing.s3) {
                    HStack(spacing: NumiSpacing.s3) {
                        NumiSymbol(systemName: account.type.picnicSymbol, size: 34)
                            .numiIconTile(size: 48)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(account.localizedDisplayName)
                                .font(NumiFont.title)
                                .foregroundStyle(NumiColor.textPrimary)
                            Text(typeName)
                                .font(NumiFont.bodySmall)
                                .foregroundStyle(NumiColor.textTertiary)
                        }
                    }

                    VStack(alignment: .leading, spacing: NumiSpacing.s2) {
                        Text(NumiLocalized.string("account.current.balance"))
                            .font(NumiFont.bodySmall)
                            .foregroundStyle(NumiColor.textSecondary)
                        Text(privacyAmountDisplayPolicy.display(account.balance))
                            .font(NumiFont.amountLarge)
                            .foregroundStyle(NumiColor.textPrimary)
                            .lineLimit(1).minimumScaleFactor(0.5)
                            .monospacedDigit()
                    }

                    NumiInsetDivider(leadingInset: 0, trailingInset: 0)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 1 : 2),
                              alignment: .leading, spacing: NumiSpacing.s3) {
                        metric("account.initial.amount", history.map { privacyAmountDisplayPolicy.display($0.initial) } ?? "—")
                        metric("account.transaction.count", String(transactions.count))
                        metric("account.total.expense", privacyAmountDisplayPolicy.display(expenseTotal), color: NumiColor.expenseText)
                        metric("account.total.income", privacyAmountDisplayPolicy.display(incomeTotal), color: NumiColor.incomeText)
                    }
                }
                .padding(NumiSpacing.s5)
                .numiCard()

                CreditEntry(account: account)
                ReconcileCard(account: account, transactions: transactions, save: reconcile)

                // 最近交易记录
                if !transactions.isEmpty {
                    VStack(alignment: .leading, spacing: NumiSpacing.s3) {
                        Text(NumiLocalized.string("account.recent.transactions"))
                            .numiSectionHeading()

                        VStack(spacing: 0) {
                            ForEach(Array(transactions.prefix(20).enumerated()), id: \.element.id) { index, tx in
                                transactionRow(tx, balance: history?.after[tx.id])
                                if index < min(transactions.count, 20) - 1 {
                                    NumiInsetDivider(leadingInset: 48 + NumiSpacing.s3)
                                }
                            }
                        }
                        .numiCard()
                    }
                }
            }
            .padding(.horizontal, NumiSpacing.s5)
            .padding(.top, NumiSpacing.s4)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .accessibilityIdentifier("scroll.accountDetail")
        .background(NumiColor.surfacePage)
        .navigationTitle(NumiLocalized.string("account.detail"))
        .modifier(LargeTitleNavigationChrome())
    }

    private func metric(_ key: String, _ value: String, color: Color = NumiColor.textPrimary) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(NumiLocalized.string(key))
                .font(NumiFont.caption)
                .foregroundStyle(NumiColor.textSecondary)
            Text(value)
                .font(NumiFont.bodyStrong.monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func transactionRow(_ tx: NumiCore.Transaction, balance: Money?) -> some View {
        let category = categories.first { $0.id == tx.categoryID }
        let isIncome = tx.type == .income
        let prefix = isIncome ? "+" : (tx.type == .transfer ? "" : "-")

        return HStack(spacing: NumiSpacing.s3) {
            MerchantIcon(record: tx, fallback: tx.type == .transfer ? "arrow.left.arrow.right" : category?.icon ?? "ellipsis.circle", size: 36)
                .numiIconTile(size: 36, tint: NumiColor.textPrimary, fill: NumiColor.surfaceCardSubtle)

            VStack(alignment: .leading, spacing: 2) {
                Text(category?.localizedDisplayName ?? (tx.type == .transfer ? NumiLocalized.string( "record.transfer") : NumiLocalized.string( "other.fallback")))
                    .font(NumiFont.bodyStrong)
                    .foregroundStyle(NumiColor.textPrimary)
                Text(dateFormatter.string(from: tx.occurredAt) + (tx.note.isEmpty ? "" : " · " + tx.note))
                    .font(NumiFont.footnote)
                    .foregroundStyle(NumiColor.textSecondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)

            VStack(alignment: .trailing, spacing: 2) {
                Text(privacyAmountDisplayPolicy.display(tx.amount, prefix: prefix))
                    .font(NumiFont.bodyStrong)
                    .foregroundStyle(NumiColor.textPrimary)
                    .monospacedDigit()
                if let balance {
                    Text("\(NumiLocalized.string( "account.balance")) \(privacyAmountDisplayPolicy.display(balance))")
                        .font(NumiFont.caption)
                        .foregroundStyle(NumiColor.textTertiary)
                        .monospacedDigit()
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .layoutPriority(1)
        }
        .padding(.horizontal, NumiSpacing.s4)
        .padding(.vertical, 12)
    }

    private var typeName: String {
        switch account.type {
        case .cash: NumiLocalized.string( "account.type.cash")
        case .debitCard: NumiLocalized.string( "account.type.debitCard")
        case .creditCard: NumiLocalized.string( "account.type.creditCard")
        case .wechat: NumiLocalized.string( "account.type.wechat")
        case .alipay: NumiLocalized.string( "account.type.alipay")
        case .virtual: NumiLocalized.string( "account.type.virtual")
        case .liability: NumiLocalized.string( "account.type.liability")
        case .other: NumiLocalized.string( "account.type.other")
        }
    }

    private var dateFormatter: DateFormatter {
        let f = DateFormatter()
        f.locale = NumiLocalized.currentLocale
        f.setLocalizedDateFormatFromTemplate("MMMdjm")
        return f
    }
}

#Preview {
    NavigationStack {
        AccountManagementView(
            accounts: NumiPreviewData.store().accounts,
            onVisibilityChange: { _, _ in }
        )
    }
}
