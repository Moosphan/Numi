import SwiftUI
import NumiCore

struct TransactionSearchFilterSheet: View {
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @Binding var filter: TransactionSearchFilter
    let categories: [NumiCore.Category]
    let accounts: [Account]

    let choices: [String]
    let hasProofs: Bool
    @State private var tags: [String]
    @State private var needsProof: Bool
    private let codes: [String]
    private let defaultCurrency: String
    @State private var currencyCode: String
    @State private var type: TransactionType?
    @State private var netSpending = false
    @State private var categoryID: UUID?
    @State private var accountID: UUID?
    @State private var useDateRange = false
    @State private var lastShortcut: TransactionSearchFilter.Period?
    @State private var startDate = Date()
    @State private var endDate = Date()
    @State private var minimumAmountText = ""
    @State private var maximumAmountText = ""

    init(filter: Binding<TransactionSearchFilter>, categories: [NumiCore.Category], accounts: [Account], currency: String?, codes: Set<String>, choices: [String], hasProofs: Bool) {
        self._filter = filter
        self.categories = categories.filter { !$0.isHidden }
        self.accounts = accounts.filter { !$0.isHidden }
        let value = filter.wrappedValue
        self.choices = choices + value.tags.filter { value in !choices.contains { $0.lowercased() == value.lowercased() } }
        self.hasProofs = hasProofs || value.needsProof
        _tags = State(initialValue: value.tags)
        _needsProof = State(initialValue: value.needsProof)
        _lastShortcut = State(initialValue: value.shortcut)
        let base = currency ?? accounts.first?.balance.currencyCode ?? "CNY"
        let accountCode = accounts.first { $0.id == value.accountID }?.balance.currencyCode
        let selected = value.minimumAmount?.currencyCode ?? value.maximumAmount?.currencyCode ?? accountCode ?? base
        defaultCurrency = base
        self.codes = codes.union(accounts.map { $0.balance.currencyCode }).union([base, selected]).sorted()
        _currencyCode = State(initialValue: selected)
        _type = State(initialValue: value.type)
        _netSpending = State(initialValue: value.netSpendingThrough != nil)
        _categoryID = State(initialValue: value.categoryID)
        _accountID = State(initialValue: value.accountID)
        _useDateRange = State(initialValue: value.dateInterval != nil)
        _startDate = State(initialValue: value.dateInterval?.start ?? Date())
        _endDate = State(initialValue: value.dateInterval?.end.addingTimeInterval(-1) ?? Date())
        _minimumAmountText = State(initialValue: value.minimumAmount.map(Self.decimalText) ?? "")
        _maximumAmountText = State(initialValue: value.maximumAmount.map(Self.decimalText) ?? "")
    }

    private var validCategories: [NumiCore.Category] {
        categories.filter { item in
            switch type {
            case .expense: return item.kind == .expense
            case .income: return item.kind == .income
            case .transfer: return false
            case nil: return true
            }
        }
    }

    private var amountError: String? {
        guard !privacy.isHidden else { return nil }
        do {
            _ = try TransactionSearchFilter.bounds(minimum: minimumAmountText, maximum: maximumAmountText, currency: currencyCode)
            return nil
        } catch TransactionSearchFilter.AmountError.reversed {
            return NumiLocalized.string("search.amount.reversed")
        } catch {
            return NumiLocalized.string("search.amount.invalid", currencyCode, Money.fractionDigits(for: currencyCode))
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { reader in
                    filterForm
                        #if os(iOS)
                        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
                            if !privacy.isHidden { reader.scrollTo("search.amountFields", anchor: .bottom) }
                        }
                        #endif
                        .onChange(of: amountError) {
                            if amountError != nil {
                                withAnimation(NumiMotion.press(reduce: reduceMotion)) {
                                    reader.scrollTo("search.amountFields", anchor: .bottom)
                                }
                            }
                        }
                }
                Button(NumiLocalized.string("common.reset")) { reset() }
                    .buttonStyle(NumiActionStyle(primary: false, icon: "restore"))
                    .accessibilityIdentifier("action.resetTransactionFilters")
                    .padding(.horizontal, NumiSpacing.s4)
                    .padding(.vertical, NumiSpacing.s2)
                    .background(NumiColor.surfacePage)
            }
            .background(NumiColor.surfacePage)
            .navigationTitle(NumiLocalized.string("search.filters"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NumiLocalized.string("common.cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(NumiLocalized.string("common.apply")) {
                        apply()
                    }
                    .disabled(amountError != nil)
                    .accessibilityIdentifier("action.applyTransactionFilters")
                }
            }
        }
    }

    private var filterForm: some View {
        NumiForm {
            Section(NumiLocalized.string("search.filter.type")) {
                NumiTabs(selection: $type, values: [nil, .expense, .income, .transfer], prefix: "filter.type.") { value in
                    if let value { return NumiLocalized.string("record." + value.rawValue) }
                    return NumiLocalized.string("search.filter.allTypes")
                }
                .accessibilityElement(children: .contain)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .accessibilityIdentifier("picker.transactionFilterType")
                if type == .expense {
                    Toggle(NumiLocalized.string("search.netMode"), isOn: $netSpending)
                        .toggleStyle(NumiSwitchStyle())
                        .accessibilityIdentifier("search.netMode")
                }
            }
            Section(NumiLocalized.string("search.filter.scope")) {
                let category = validCategories.first { $0.id == categoryID }
                selectionMenu("search.filter.category", symbol: "square.grid.2x2", category: category,
                              value: category?.localizedDisplayName ?? NumiLocalized.string("search.filter.allCategories")) {
                    Picker(NumiLocalized.string("search.filter.category"), selection: $categoryID) {
                        Text(NumiLocalized.string("search.filter.allCategories")).tag(UUID?.none)
                        ForEach(validCategories) { item in
                            Label(category: item).tag(Optional(item.id))
                        }
                    }
                }
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                .disabled(type == .transfer)
                .accessibilityIdentifier("picker.transactionFilterCategory")
                let account = accounts.first { $0.id == accountID }
                selectionMenu("search.filter.account", symbol: account?.type.picnicSymbol ?? "wallet.pass",
                              value: account?.localizedDisplayName ?? NumiLocalized.string("search.filter.allAccounts")) {
                    Picker(NumiLocalized.string("search.filter.account"), selection: $accountID) {
                        Text(NumiLocalized.string("search.filter.allAccounts")).tag(UUID?.none)
                        ForEach(accounts) { item in
                            Label(item.localizedDisplayName, picnicSymbol: item.type.picnicSymbol).tag(Optional(item.id))
                        }
                    }
                }
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                .accessibilityIdentifier("picker.transactionFilterAccount")
            }
            if !choices.isEmpty || hasProofs {
                Section(NumiLocalized.string("extras.title")) {
                    if !choices.isEmpty {
                        VStack(alignment: .leading, spacing: 2) {
                            TagChoices(choices: choices, selected: $tags)
                            Text(NumiLocalized.string("extras.any")).font(NumiFont.footnote)
                                .foregroundStyle(NumiColor.textSecondary)
                        }
                    }
                    if hasProofs {
                        Toggle(NumiLocalized.string("extras.only"), isOn: $needsProof)
                            .toggleStyle(NumiSwitchStyle()).accessibilityIdentifier("extras.only")
                    }
                }
            }
            Section(NumiLocalized.string("search.filter.date")) {
                Toggle(NumiLocalized.string("search.filter.enableDate"), isOn: $useDateRange)
                    .toggleStyle(NumiSwitchStyle())
                    .accessibilityIdentifier("toggle.transactionFilterDate")
                dateShortcuts
                if useDateRange {
                    DatePicker(NumiLocalized.string("search.filter.from"), selection: $startDate, displayedComponents: .date)
                    DatePicker(NumiLocalized.string("search.filter.to"), selection: $endDate, displayedComponents: .date)
                }
            }
            if !privacy.isHidden {
                Section(NumiLocalized.string("search.filter.amount")) {
                    VStack(alignment: .leading, spacing: NumiSpacing.s2) {
                        selectionMenu("search.amount.currency", symbol: "banknote", value: currencyCode) {
                            Picker(NumiLocalized.string("search.amount.currency"), selection: $currencyCode) {
                                ForEach(codes, id: \.self) { Text($0).tag($0) }
                            }
                        }
                        .disabled(accountID != nil || codes.count < 2)
                        .accessibilityIdentifier("picker.searchCurrency")
                        if let amountError {
                            Label(amountError, picnicSymbol: "exclamationmark.triangle")
                                .font(NumiFont.footnote)
                                .labelStyle(.titleAndIcon)
                                .foregroundStyle(NumiColor.negativeText)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("search.amount.error")
                        } else {
                            Text(NumiLocalized.string("search.amount.hint"))
                                .font(NumiFont.footnote)
                                .foregroundStyle(NumiColor.textSecondary)
                        }
                        let layout = textSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
                        layout {
                            amountField("search.filter.minimum", text: $minimumAmountText, id: "input.transactionFilterMinimum")
                            amountField("search.filter.maximum", text: $maximumAmountText, id: "input.transactionFilterMaximum")
                        }
                    }
                    .padding(.vertical, 4)
                    .id("search.amountFields")
                }
            }
        }
        #if os(iOS)
        .listSectionSpacing(14)
        #endif
        .onChange(of: type) {
            if !validCategories.contains(where: { $0.id == categoryID }) { categoryID = nil }
        }
        .onChange(of: accountID) {
            if let account = accounts.first(where: { $0.id == accountID }) {
                currencyCode = account.balance.currencyCode
            }
        }
        .animation(NumiMotion.panel(reduce: reduceMotion), value: useDateRange)
    }

    private func selectionMenu<Options: View>(
        _ key: String, symbol: String, category: NumiCore.Category? = nil,
        value: String, @ViewBuilder options: () -> Options
    ) -> some View {
        Menu {
            options().pickerStyle(.inline)
        } label: {
            HStack(spacing: NumiSpacing.s2) {
                if let category {
                    CategoryIconView(category: category, size: 24)
                } else {
                    NumiSymbol(systemName: symbol, size: 21)
                }
                Text(NumiLocalized.string(key)).foregroundStyle(NumiColor.textPrimary)
                Spacer(minLength: 0)
                Text(value).foregroundStyle(NumiColor.accentDeep).lineLimit(2)
                NumiSymbol(systemName: "chevron.up.chevron.down", size: 15)
            }
            .font(NumiFont.body)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(NumiLocalized.string(key))
        .accessibilityValue(value)
    }

    private func amountField(_ key: String, text: Binding<String>, id: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(NumiLocalized.string(key))
                .font(NumiFont.footnote)
                .foregroundStyle(NumiColor.textSecondary)
                .accessibilityHidden(true)
            TextField(NumiLocalized.string(key), text: text, prompt: Text("—"))
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
                .accessibilityIdentifier(id)
        }
    }

    private var dateShortcuts: some View {
        let current = useDateRange ? TransactionSearchFilter.days(from: startDate, through: endDate) : nil
        let now = Date()
        // On the 1st and 7th, two shortcuts can describe the same interval.
        let matching = TransactionSearchFilter.Period.allCases.filter { useDateRange && $0.interval(now: now) == current }
        let selectedPeriod = lastShortcut.flatMap { matching.contains($0) ? $0 : nil } ?? matching.first
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
        return layout {
            ForEach(TransactionSearchFilter.Period.allCases, id: \.self) { period in
                let interval = period.interval(now: now)
                let selected = selectedPeriod == period
                Button {
                    guard let interval else { return }
                    lastShortcut = period
                    startDate = interval.start
                    endDate = interval.end.addingTimeInterval(-1)
                    useDateRange = true
                } label: {
                    Text(NumiLocalized.string("search.period." + period.rawValue))
                        .font(NumiFont.bodySmall).lineLimit(2).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(NumiPaper(fill: selected ? NumiColor.tabMark : NumiColor.surfaceCardSubtle))
                        .contentShape(Rectangle())
                }
                .buttonStyle(NumiPressStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("search.period." + period.rawValue)
            }
        }
    }

    private func apply() {
        var next = TransactionSearchFilter(type: type, categoryID: categoryID, accountID: accountID)
        next.tags = tags
        next.needsProof = needsProof
        if type == .expense && netSpending { next.netSpendingThrough = Date() }
        if useDateRange {
            next.dateInterval = TransactionSearchFilter.days(from: startDate, through: endDate)
            if let lastShortcut, lastShortcut.interval(now: Date()) == next.dateInterval { next.shortcut = lastShortcut }
        }
        if !privacy.isHidden {
            guard let bounds = try? TransactionSearchFilter.bounds(
                minimum: minimumAmountText, maximum: maximumAmountText, currency: currencyCode
            ) else { return }
            next.minimumAmount = bounds.min
            next.maximumAmount = bounds.max
        }
        filter = next
        dismiss()
    }

    private func reset() {
        tags = []
        needsProof = false
        type = nil
        netSpending = false
        categoryID = nil
        accountID = nil
        useDateRange = false
        lastShortcut = nil
        startDate = Date()
        endDate = startDate
        currencyCode = defaultCurrency
        minimumAmountText = ""
        maximumAmountText = ""
    }

    private static func decimalText(_ money: Money) -> String {
        let scale = Money.scale(for: money.currencyCode).magnitude
        let whole = money.minorUnits.magnitude / scale
        let fractionDigits = Money.fractionDigits(for: money.currencyCode)
        guard fractionDigits > 0 else { return "\(whole)" }
        let fraction = money.minorUnits.magnitude % scale
        return "\(whole).\(String(format: "%0\(fractionDigits)llu", fraction))"
    }
}

struct SearchFilterTags: View {
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Binding var filter: TransactionSearchFilter
    let categories: [NumiCore.Category]
    let accounts: [Account]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if let type = filter.type {
                    let title = filter.netSpendingThrough == nil ? "record." + type.rawValue : "search.netExpense"
                    tag("type", NumiLocalized.string(title)) {
                        filter.netSpendingThrough = nil
                        filter.type = nil
                    }
                }
                if let id = filter.categoryID {
                    let name = categories.first { $0.id == id }?.localizedDisplayName
                    tag("category", name ?? NumiLocalized.string("search.filter.category")) { filter.categoryID = nil }
                }
                if let id = filter.accountID {
                    let name = accounts.first { $0.id == id }?.localizedDisplayName
                    tag("account", name ?? NumiLocalized.string("search.filter.account")) { filter.accountID = nil }
                }
                ForEach(filter.tags, id: \.self) { value in
                    tag("tag." + value, "#" + value) { filter.tags.removeAll { $0 == value } }
                }
                if filter.needsProof {
                    tag("proof", NumiLocalized.string("extras.only")) { filter.needsProof = false }
                }
                if let interval = filter.dateInterval {
                    tag("date", dateText(interval)) { filter.dateInterval = nil; filter.shortcut = nil }
                }
                if !privacy.isHidden, let money = filter.minimumAmount ?? filter.maximumAmount {
                    tag("amount", amountText(currency: money.currencyCode)) {
                        filter.minimumAmount = nil
                        filter.maximumAmount = nil
                    }
                }
            }
            .padding(.horizontal, NumiSpacing.s4)
        }
    }

    private func tag(_ id: String, _ text: String, remove: @escaping () -> Void) -> some View {
        Button { withAnimation(NumiMotion.press(reduce: reduce), remove) } label: {
            HStack(spacing: 6) {
                Text(text).font(NumiFont.bodySmall)
                PicnicIcon(name: "close", size: 14)
            }
            .foregroundStyle(NumiColor.textPrimary)
            .padding(.horizontal, 12)
            .frame(minHeight: 35)
            .background(NumiPaper(fill: NumiColor.tabMark, radius: NumiRadius.rail))
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityLabel(NumiLocalized.string("search.removeFilter", text))
        .accessibilityIdentifier("search.remove." + id)
    }

    private func dateText(_ interval: DateInterval) -> String {
        let now = Date()
        if let preset = filter.shortcut, preset.interval(now: now) == interval {
            return NumiLocalized.string("search.period." + preset.rawValue)
        }
        let first = interval.start.numiFormatted(.dateTime.year().month().day())
        let last = interval.end.addingTimeInterval(-1).numiFormatted(.dateTime.year().month().day())
        return first == last ? first : first + " – " + last
    }

    private func amountText(currency: String) -> String {
        let lower = filter.minimumAmount?.formatted()
        let upper = filter.maximumAmount?.formatted()
        if let lower, let upper { return "\(currency) \(lower) – \(upper)" }
        return currency + (lower.map { " ≥ " + $0 } ?? " ≤ " + (upper ?? ""))
    }
}
