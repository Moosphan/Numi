import SwiftUI
import NumiCore

public struct EditRecordView: View {
    @ObservedObject private var themeController = NumiThemeController.shared
    @Environment(\.dismiss) private var dismiss

    @State private var selectedType: TransactionType
    @State private var selectedCategoryID: UUID?
    @State private var selectedAccountID: UUID?
    @State private var selectedTargetAccountID: UUID?
    @State private var selectedDate: Date
    @State private var inputState: MoneyInputState
    @State private var note: String
    @State private var selectedCurrencyCode: String
    @State private var isDatePickerPresented = false
    @State private var pendingDate: Date
    @FocusState private var isNoteFocused: Bool

    private let categories: [NumiCore.Category]
    private let accounts: [Account]
    private let transaction: NumiCore.Transaction
    public typealias SaveAction = (TransactionType, Money, NumiCore.Category?, Account?, Account?, Date, String) throws -> Void
    public enum SaveError: Error { case changed }
    private let onSave: SaveAction
    private let onCancel: (() -> Void)?
    @State private var confirmingDiscard = false
    @State private var saveError: String?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        transaction: NumiCore.Transaction,
        categories: [NumiCore.Category],
        accounts: [Account],
        onCancel: (() -> Void)? = nil,
        onSave: @escaping SaveAction
    ) {
        self.transaction = transaction
        self.categories = categories
        self.accounts = accounts
        self.onCancel = onCancel
        self.onSave = onSave
        _selectedType = State(initialValue: transaction.type)
        _selectedCategoryID = State(initialValue: transaction.categoryID)
        _selectedAccountID = State(initialValue: transaction.accountID)
        _selectedTargetAccountID = State(initialValue: transaction.targetAccountID)
        _selectedDate = State(initialValue: transaction.occurredAt)
        _inputState = State(initialValue: MoneyInputState(money: transaction.amount))
        _note = State(initialValue: transaction.note)
        _selectedCurrencyCode = State(initialValue: transaction.amount.currencyCode)
        _pendingDate = State(initialValue: transaction.occurredAt)
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: NumiSpacing.s3) {
                    typeCard
                    amountCard
                }
                .padding(NumiSpacing.s4)
                .padding(.bottom, 24)
            }
            .accessibilityIdentifier("page.editRecord")
            .background(NumiColor.surfacePage)
            .navigationTitle(NumiLocalized.string("record.edit"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NumiLocalized.string("common.cancel")) {
                        isNoteFocused = false
                        if hasChanges { confirmingDiscard = true } else { cancel() }
                    }
                    .accessibilityIdentifier("action.cancelRecordEdit")
                    .confirmationDialog(NumiLocalized.string("edit.discard.title"),
                                        isPresented: $confirmingDiscard, titleVisibility: .visible) {
                        Button(NumiLocalized.string("edit.discard.action"), role: .destructive, action: cancel)
                        Button(NumiLocalized.string("edit.discard.keep"), role: .cancel) {}
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    saveButton
                        .accessibilityIdentifier("action.submitRecord")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Button(NumiLocalized.string( "common.collapse")) {
                        isNoteFocused = false
                    }
                    Spacer()
                    saveButton
                        .accessibilityIdentifier("action.keyboardSubmitRecord")
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .alert(NumiLocalized.string("record.edit"), isPresented: Binding(
                get: { saveError != nil }, set: { if !$0 { saveError = nil } }
            )) {
                Button(NumiLocalized.string("common.confirm")) { saveError = nil }
            } message: {
                Text(saveError ?? "")
            }
            .onChange(of: selectedType) { _, _ in
                ensureSelectedCategory()
                ensureSelectedAccounts()
            }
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
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
        .interactiveDismissDisabled(hasChanges)
    }

    private var saveButton: some View {
        let enabled = canSave
        return Button(NumiLocalized.string("common.save"), action: save)
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.45)
            .animation(NumiMotion.press(reduce: reduceMotion), value: enabled)
    }

    private var typeCard: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s2) {
            NumiTabs(selection: $selectedType, values: [.expense, .income, .transfer], prefix: "transactionType.") {
                NumiLocalized.string("record." + $0.rawValue)
            }.accessibilityElement(children: .contain)
            .accessibilityIdentifier("picker.transactionType")

            if selectedType == .transfer {
                HStack(spacing: NumiSpacing.s3) {
                    NumiSymbol(systemName: "arrow.left.arrow.right.circle.fill", size: 22)
                        .foregroundStyle(NumiColor.accentDeep)
                        .frame(width: 44, height: 44)
                        .background(NumiColor.surfaceCardSubtle)
                        .clipShape(RoundedRectangle(cornerRadius: NumiRadius.lg, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(NumiLocalized.string("record.transfer.title"))
                            .font(NumiFont.bodyStrong)
                            .foregroundStyle(NumiColor.textPrimary)
                        Text(NumiLocalized.string("editRecord.transfer.subtitle"))
                            .font(NumiFont.bodySmall)
                            .foregroundStyle(NumiColor.textTertiary)
                    }
                    Spacer()
                }
            } else {
                categoryPickerRow
            }
        }
        .padding(NumiSpacing.s3)
        .numiCard()
        .animation(NumiMotion.tab(reduce: reduceMotion), value: selectedType)
    }

    private var categoryPickerRow: some View {
        Menu {
            ForEach(visibleCategories) { category in
                Button {
                    selectedCategoryID = category.id
                } label: {
                    Label {
                        Text(category.localizedDisplayName)
                    } icon: {
                        CategoryIconView(category: category, size: 20)
                    }
                }
                .accessibilityIdentifier("category.\(category.id.uuidString)")
            }
        } label: {
            HStack(spacing: NumiSpacing.s3) {
                CategoryIconView(iconName: selectedCategory?.icon ?? "ellipsis.circle", size: 24)
                    .foregroundStyle(NumiColor.textTertiary)
                Text(NumiLocalized.string("record.category"))
                    .font(NumiFont.bodySmall)
                    .foregroundStyle(NumiColor.textSecondary)
                Spacer()
                Text(selectedCategory?.localizedDisplayName ?? NumiLocalized.string( "empty.no.selection"))
                    .font(NumiFont.bodyStrong)
                    .foregroundStyle(NumiColor.textPrimary)
                NumiSymbol(systemName: "chevron.up.chevron.down", size: 15)
                    .foregroundStyle(NumiColor.textTertiary)
            }
            .padding(.horizontal, NumiSpacing.s4)
            .frame(minHeight: 44)
            .background(NumiColor.surfaceCardSubtle)
            .clipShape(RoundedRectangle(cornerRadius: NumiRadius.lg, style: .continuous))
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityIdentifier("picker.editRecordCategory")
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
                        Label(
                            "\(option.symbol) \(option.code)",
                            picnicSymbol: selectedCurrencyCode == option.code ? "checkmark.circle.fill" : "circle"
                        )
                    }
                    .accessibilityIdentifier("currency.\(option.code)")
                }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(selectedCurrencySymbol)
                        .font(NumiFont.rounded(size: 24, weight: .semibold))
                        .foregroundStyle(NumiColor.textSecondary)
                    Text(inputState.expression)
                        .font(NumiFont.amountLarge)
                        .foregroundStyle(NumiColor.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.35)
                        .accessibilityIdentifier("edit.amountDisplay")
                    NumiSymbol(systemName: "chevron.up.chevron.down", size: 15)
                        .foregroundStyle(NumiColor.textTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(NumiPressStyle())
            .accessibilityIdentifier("picker.recordCurrency")
        }
    }

    private var inlineMetaBar: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return VStack(spacing: NumiSpacing.s2) {
            if selectedType == .transfer {
                layout {
                    inlineAccountMenu(
                        title: NumiLocalized.string( "record.transfer.from"),
                        selectedName: selectedAccount?.localizedDisplayName ?? NumiLocalized.string( "empty.no.selection"),
                        accessibilityIdentifier: "picker.transferSourceAccount",
                        accounts: visibleAccounts,
                        selectedID: $selectedAccountID
                    )
                    inlineAccountMenu(
                        title: NumiLocalized.string( "record.transfer.to"),
                        selectedName: selectedTargetAccount?.localizedDisplayName ?? NumiLocalized.string( "empty.no.selection"),
                        accessibilityIdentifier: "picker.transferTargetAccount",
                        accounts: targetAccounts,
                        selectedID: $selectedTargetAccountID
                    )
                }
            } else {
                inlineAccountMenu(
                    title: NumiLocalized.string("record.account"),
                    selectedName: selectedAccount?.localizedDisplayName ?? NumiLocalized.string("empty.no.selection"),
                    accessibilityIdentifier: "picker.editRecordAccount",
                    accounts: visibleAccounts,
                    selectedID: $selectedAccountID
                )
            }
            inlineNoteField

            if let selectionError {
                Label(selectionError, picnicSymbol: "exclamationmark.circle.fill")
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
                .accessibilityIdentifier("input.editRecordNote")
            if !note.isEmpty {
                NumiClearFieldButton(text: $note)
                    .accessibilityIdentifier("action.clearEditRecordNote")
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 44)
        .numiField(active: isNoteFocused)
    }

    private var visibleCategories: [NumiCore.Category] {
        guard selectedType != .transfer else { return [] }
        return categories
            .filter { $0.kind == (selectedType == .income ? .income : .expense)
                && (!$0.isHidden || $0.id == transaction.categoryID) }
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    private var visibleAccounts: [Account] {
        TransactionAccountCurrencyPolicy.compatibleAccounts(accounts, currencyCode: selectedCurrencyCode)
            .filter { !$0.isHidden || $0.id == transaction.accountID || $0.id == transaction.targetAccountID }
    }

    private var targetAccounts: [Account] {
        visibleAccounts.filter { $0.id != selectedAccountID }
    }

    private var selectedCategory: NumiCore.Category? {
        visibleCategories.first { $0.id == selectedCategoryID }
    }

    private var selectedAccount: Account? {
        visibleAccounts.first { $0.id == selectedAccountID }
    }

    private var selectedTargetAccount: Account? {
        targetAccounts.first { $0.id == selectedTargetAccountID }
    }

    private var currencyOptions: [NumiCurrencyOption] {
        [
            NumiCurrencyOption(code: "CNY", title: NumiLocalized.string( "currency.name.CNY"), symbol: "¥"),
            NumiCurrencyOption(code: "USD", title: NumiLocalized.string( "currency.name.USD"), symbol: "$"),
            NumiCurrencyOption(code: "EUR", title: NumiLocalized.string( "currency.name.EUR"), symbol: "€"),
            NumiCurrencyOption(code: "JPY", title: NumiLocalized.string( "currency.name.JPY"), symbol: "¥"),
            NumiCurrencyOption(code: "HKD", title: NumiLocalized.string( "currency.name.HKD"), symbol: "HK$")
        ]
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

    private var keepsUncategorized: Bool {
        selectedType == transaction.type && transaction.categoryID == nil && selectedCategoryID == nil
    }

    private var selectionError: String? {
        if visibleAccounts.isEmpty { return NumiLocalized.string("record.account.currency.unavailable") }
        if selectedType == .transfer && targetAccounts.isEmpty { return NumiLocalized.string("edit.transfer.missing") }
        if selectedAccount == nil || (selectedType != .transfer && selectedCategory == nil && !keepsUncategorized) {
            return NumiLocalized.string("edit.missing.selection")
        }
        return nil
    }

    private var hasChanges: Bool {
        transaction.type != selectedType || transaction.categoryID != selectedCategoryID
            || transaction.accountID != selectedAccountID || transaction.targetAccountID != selectedTargetAccountID
            || transaction.occurredAt != selectedDate || transaction.note != note
            || transaction.amount != (try? inputState.money())
    }

    private var canSave: Bool {
        guard hasChanges, let money = try? inputState.money(), money.minorUnits > 0 else { return false }
        if selectedType == .transfer {
            return selectedAccount?.id != nil && selectedAccount?.id != selectedTargetAccount?.id && selectedTargetAccount?.id != nil
        }
        return (selectedCategory != nil || keepsUncategorized) && selectedAccount != nil
    }

    private func ensureSelectedCategory() {
        if selectedType == .transfer {
            selectedCategoryID = nil
            return
        }
        if selectedType == transaction.type {
            selectedCategoryID = transaction.categoryID
        } else if selectedCategory == nil {
            selectedCategoryID = visibleCategories.first?.id
        }
    }

    private func ensureSelectedAccounts() {
        if !visibleAccounts.contains(where: { $0.id == selectedAccountID }) {
            selectedAccountID = visibleAccounts.first?.id
        }
        guard selectedType == .transfer else {
            selectedTargetAccountID = nil
            return
        }
        if !targetAccounts.contains(where: { $0.id == selectedTargetAccountID }) {
            selectedTargetAccountID = targetAccounts.first { $0.id == transaction.targetAccountID }?.id ?? targetAccounts.first?.id
        }
    }

    private func save() {
        isNoteFocused = false
        guard canSave, let money = try? inputState.money() else { return }
        do {
            let savedNote = note == transaction.note ? note : note.trimmingCharacters(in: .whitespacesAndNewlines)
            try onSave(selectedType, money, selectedCategory, selectedAccount, selectedTargetAccount, selectedDate, savedNote)
            dismiss()
        } catch SaveError.changed {
            saveError = NumiLocalized.string("edit.stale")
        } catch {
            saveError = NumiLocalized.string("error.record.save.failed")
        }
    }

    private func cancel() {
        if let onCancel { onCancel() } else { dismiss() }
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
                selectedDate = mergedDate(pendingDate, keepingTimeFrom: selectedDate)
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

    private func mergedDate(_ newDate: Date, keepingTimeFrom originalDate: Date) -> Date {
        if Calendar.current.isDate(newDate, inSameDayAs: originalDate) { return originalDate }
        let newDay = Calendar.current.dateComponents([.year, .month, .day], from: newDate)
        let originalTime = Calendar.current.dateComponents([.hour, .minute, .second], from: originalDate)
        var merged = DateComponents()
        merged.year = newDay.year
        merged.month = newDay.month
        merged.day = newDay.day
        merged.hour = originalTime.hour
        merged.minute = originalTime.minute
        merged.second = originalTime.second
        return Calendar.current.date(from: merged) ?? newDate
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
                NumiSymbol(systemName: accounts.first(where: { $0.id == selectedID.wrappedValue })?.type.picnicSymbol ?? "wallet.pass", size: 20)
                    .accessibilityHidden(true)
                Text(title)
                    .font(NumiFont.bodySmall)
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
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(NumiPaper())
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityIdentifier(accessibilityIdentifier)
        .accessibilityValue(selectedName)
    }
}
