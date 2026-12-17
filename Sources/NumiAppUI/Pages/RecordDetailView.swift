import SwiftUI
import NumiCore

public struct RecordDetailView: View {
    @ObservedObject private var themeController = NumiThemeController.shared
    @Environment(\.privacyAmountDisplayPolicy) private var privacyAmountDisplayPolicy
    @Environment(\.dynamicTypeSize) private var typeSize
    public typealias ConversionAction = (NumiCore.Transaction, String, Money?) throws -> Void
    private let ledgerCurrency: String?
    private let history: ExchangeRateHistory?
    private let onConversion: ConversionAction?
    private let collectionRecords: [NumiCore.Transaction]
    private let onCollection: ((CollectionAction) throws -> Void)?
    private let transaction: NumiCore.Transaction
    private let categories: [NumiCore.Category]
    private let accounts: [Account]
    private let fallbackCategoryName: String?
    private let fallbackIconName: String?
    private let planReceipt: PlanReceipt?
    @State private var showingExtras = false
    private let extras: RecordExtrasActions?
    private let onEdit: () -> Void
    private let onClose: () -> Void

    public init(
        transaction: NumiCore.Transaction,
        categories: [NumiCore.Category] = [],
        accounts: [Account] = [],
        ledgerCurrency: String? = nil,
        history: ExchangeRateHistory? = nil,
        onConversion: ConversionAction? = nil,
        collectionRecords: [NumiCore.Transaction] = [],
        onCollection: ((CollectionAction) throws -> Void)? = nil,
        planReceipt: PlanReceipt? = nil,
        extras: RecordExtrasActions? = nil,
        fallbackCategoryName: String? = nil,
        fallbackIconName: String? = nil,
        onClose: @escaping () -> Void = {},
        onEdit: @escaping () -> Void
    ) {
        self.ledgerCurrency = ledgerCurrency
        self.history = history
        self.onConversion = onConversion
        self.collectionRecords = collectionRecords
        self.onCollection = onCollection
        self.planReceipt = planReceipt
        self.extras = extras
        self.transaction = transaction
        self.categories = categories
        self.accounts = accounts
        self.fallbackCategoryName = fallbackCategoryName
        self.fallbackIconName = fallbackIconName
        self.onClose = onClose
        self.onEdit = onEdit
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    amountHeader
                    NumiInsetDivider(leadingInset: NumiSpacing.s4, trailingInset: NumiSpacing.s4)
                    if let planReceipt { PlanReceiptLink(receipt: planReceipt) }
                    detailRows
                    if transaction.loanID == nil, transaction.type == .expense, let onCollection {
                        if let group = transaction.splitID {
                            SplitBreakdown(rows: collectionRecords.filter { $0.splitID == group },
                                           accounts: accounts, categories: categories)
                        }
                        MerchantEntry(record: transaction, records: collectionRecords, categories: categories)
                        CollectionCard(record: transaction, records: collectionRecords, accounts: accounts, update: onCollection)
                    }
                }
                .numiCard()
                .padding(NumiSpacing.s4)
            }
            .accessibilityIdentifier("page.recordDetail")
            .background(NumiColor.surfacePage)
            .navigationTitle(Text(NumiLocalized.string("record.detail")))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NumiLocalized.string("common.close"), action: onClose)
                        .accessibilityIdentifier("action.closeRecordDetail")
                }
                if transaction.loanID == nil, transaction.splitID == nil {
                    ToolbarItem {
                        Button(action: onEdit) {
                            HStack(spacing: 5) {
                                NumiSymbol(systemName: "pencil", size: 19)
                                Text(NumiLocalized.string("common.edit"))
                            }
                            .font(NumiFont.body)
                        }
                        .buttonStyle(NumiPressStyle())
                        .accessibilityIdentifier("action.editRecord")
                    }
                }
            }
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
        .numiSheet(isPresented: $showingExtras) {
            if let extras { RecordExtrasEditor(transaction: transaction, records: collectionRecords, actions: extras) }
        }
    }

    private var amountHeader: some View {
        let amount = privacyAmountDisplayPolicy.display(transaction.amount)
        let stacked = typeSize.isAccessibilitySize || amount.count > 13
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                             : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            MerchantIcon(record: transaction, fallback: resolvedIconName, size: stacked ? 44 : 62)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(resolvedCategoryName)
                        .font(NumiFont.bodyStrong)
                        .foregroundStyle(NumiColor.textPrimary)
                    if transaction.loanID == nil && transaction.type != .transfer {
                        Text(NumiLocalized.string(transaction.splitID != nil && transaction.reimbursementID != nil ? "split.advance" : "record." + transaction.type.rawValue))
                            .font(NumiFont.footnote)
                            .foregroundStyle(NumiColor.textPrimary)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(NumiPaper(fill: NumiColor.tabMark, radius: 8))
                    }
                    Spacer(minLength: 0)
                    Text(transaction.amount.currencyCode)
                        .font(NumiFont.footnote)
                        .foregroundStyle(NumiColor.textSecondary)
                }
                Text(amount)
                    .font(NumiFont.amountLarge.monospacedDigit())
                    .foregroundStyle(transaction.type == .income ? NumiColor.incomeText : NumiColor.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.35)
                    .accessibilityIdentifier("detail.amount")
            }
        }
        .padding(NumiSpacing.s4)
        .background(NumiColor.surfaceCardSubtle)
    }

    private var detailRows: some View {
        VStack(spacing: 0) {
            accountRow(transaction.accountID, title: transaction.type == .transfer ? "record.transfer.from" : "record.account")
            if transaction.type == .transfer {
                accountRow(transaction.targetAccountID, title: "record.transfer.to")
            }
            detailRow("record.date", icon: "calendar") {
                VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                    if let relativeDay {
                        Text(relativeDay).font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                    }
                    Text(transaction.occurredAt.numiFormatted(.dateTime.year().month().day().hour().minute()))
                        .accessibilityIdentifier("detail.dateTime")
                }
            }
            if let ledgerCurrency, transaction.amount.currencyCode != ledgerCurrency, transaction.type != .transfer {
                RecordConversionRow(transaction: transaction, currency: ledgerCurrency,
                                    history: history, save: onConversion)
            } else if ledgerCurrency == nil, let converted = transaction.convertedAmountAtRecord {
                detailRow("record.converted.amount", icon: "centsign.circle") {
                    Text(privacyAmountDisplayPolicy.display(converted))
                        .accessibilityIdentifier("detail.convertedAmount")
                }
            }
            detailRow("record.note", icon: "square.and.pencil", stacked: transaction.note.count > 12) {
                Text(transaction.note.isEmpty ? NumiLocalized.string("common.none") : transaction.note)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(transaction.note.isEmpty ? NumiColor.textTertiary : NumiColor.textPrimary)
            }
            if extras != nil {
                Button { showingExtras = true } label: {
                    NumiValueRow(title: NumiLocalized.string("extras.title"), icon: "tag.fill") {
                        HStack(spacing: 6) {
                            if let tags = transaction.tags {
                                Text(tags.map { "#" + $0 }.joined(separator: " ")).lineLimit(1)
                            }
                            if let count = transaction.proofCount {
                                PicnicIcon(name: "receipt", size: 21)
                                Text(String(count))
                            }
                            if transaction.tags == nil && transaction.proofCount == nil {
                                Text(NumiLocalized.string("common.add"))
                            }
                            PicnicIcon(name: "next", size: 15)
                        }.foregroundStyle(NumiColor.accentDeep)
                    }
                }
                .buttonStyle(NumiPressStyle())
                .accessibilityIdentifier("detail.extras")
            }
        }
        .padding(.horizontal, NumiSpacing.s4)
        .padding(.vertical, NumiSpacing.s2)
    }

    private var relativeDay: String? {
        let calendar = Calendar.current
        let date = transaction.occurredAt
        guard calendar.isDateInToday(date) || calendar.isDateInYesterday(date) else { return nil }
        return NumiDatePickerRow.displayText(for: date, calendar: calendar)
    }

    private func accountRow(_ id: UUID?, title: String) -> some View {
        let account = accounts.first { $0.id == id }
        return detailRow(title, icon: account?.type.picnicSymbol ?? "wallet.pass") {
            Text(account?.localizedDisplayName ?? NumiLocalized.string("empty.no.selection"))
        }
    }

    private func detailRow<Value: View>(
        _ title: String, icon: String, stacked: Bool = false, @ViewBuilder value: () -> Value
    ) -> some View {
        let vertical = stacked || typeSize.isAccessibilitySize
        let layout = vertical ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                              : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            HStack(spacing: 8) {
                NumiSymbol(systemName: icon, size: 22).accessibilityHidden(true)
                Text(NumiLocalized.string(title))
                    .font(NumiFont.bodySmall)
                    .foregroundStyle(NumiColor.textSecondary)
            }
            .fixedSize(horizontal: !vertical, vertical: true)
            if !vertical { Spacer(minLength: 0) }
            value()
                .font(NumiFont.body)
                .foregroundStyle(NumiColor.textPrimary)
                .multilineTextAlignment(vertical ? .leading : .trailing)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 11)
    }

    private var resolvedCategoryName: String {
        RuntimeLocalizedDisplay.categoryName(
            for: transaction,
            categories: categories,
            fallbackCategoryName: fallbackCategoryName
        )
    }

    private var resolvedIconName: String {
        RuntimeLocalizedDisplay.categoryIconName(
            for: transaction,
            categories: categories,
            fallbackCategoryIcon: fallbackIconName
        )
    }
}
