import SwiftUI
import NumiCore

public struct TransactionSearchView: View {
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @ObservedObject private var themeController = NumiThemeController.shared
    @Environment(\.dismiss) private var dismiss

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @State private var showingSaved = false
    private let ledgerID: UUID?
    private let currency: String?
    private let history: ExchangeRateHistory
    private let loading: Bool
    private let rows: [TransactionSearchRow]
    private let categories: [NumiCore.Category]
    private let accounts: [Account]
    private let onSelect: (NumiCore.Transaction) -> Void

    @State private var completed: TransactionSearchRequest?
    @State private var summary: TransactionSearchRequest.Summary = .hidden
    @State private var filtered: [TransactionSearchRow] = []
    @State private var visibleCount = 60
    @State private var query = ""
    @State private var filter = TransactionSearchFilter()
    @State private var isFilterPresented = false
    @FocusState private var isSearchFocused: Bool

    public init(
        rows: [TransactionSearchRow],
        categories: [NumiCore.Category] = [],
        accounts: [Account] = [],
        ledgerID: UUID? = nil,
        currency: String? = nil,
        history: ExchangeRateHistory = .init(),
        initialFilter: TransactionSearchFilter = .init(),
        loading: Bool = false,
        onSelect: @escaping (NumiCore.Transaction) -> Void = { _ in }
    ) {
        self.ledgerID = ledgerID
        self.rows = rows
        self.history = history
        _filter = State(initialValue: initialFilter)
        self.loading = loading
        self.currency = currency
        self.categories = categories
        self.accounts = accounts
        self.onSelect = onSelect
    }

    public static func clearSavedSearches(for ledger: UUID) {
        UserDefaults.standard.removeObject(forKey: SavedSearch.key(ledger))
    }

    public var body: some View {
        let request = searchRequest
        let active = request.filter.hasActiveCriteria
        let pending = loading || (active && completed != request)
        // Keep the last list in place during typing, but never show stale results across data or privacy changes.
        let sameSource = completed?.hideAmounts == privacy.isHidden && completed?.rows == rows
        let matches = active ? (sameSource ? filtered : []) : rows
        VStack(spacing: 0) {
            searchBar
                .padding(.horizontal, NumiSpacing.s4)
                .padding(.vertical, NumiSpacing.s2)
                .background(NumiColor.surfacePage)

            if filter.hasActiveCriteria {
                SearchFilterTags(filter: $filter, categories: categories, accounts: accounts)
                    .transition(reduceMotion ? .identity : .move(edge: .top).combined(with: .opacity))
            }
            HStack {
                if pending {
                    ProgressView().controlSize(.small)
                } else {
                    Text(NumiLocalized.string("search.results.count", matches.count))
                        .font(NumiFont.footnote)
                        .foregroundStyle(NumiColor.textSecondary)
                        .contentTransition(reduceMotion ? .identity : .numericText())
                        .animation(NumiMotion.press(reduce: reduceMotion), value: matches.count)
                        .accessibilityIdentifier("search.resultCount")
                }
                Spacer()
                if active {
                    Button(NumiLocalized.string("common.reset")) {
                        filter = TransactionSearchFilter()
                        query = ""
                    }
                    .font(NumiFont.bodySmall).foregroundStyle(NumiColor.accentDeep)
                    .buttonStyle(NumiPressStyle())
                    .padding(.vertical, 8)
                    .accessibilityIdentifier("action.clearTransactionFilters")
                }
            }
            .padding(.horizontal, NumiSpacing.s5)
            .frame(minHeight: 40)
            List {
                if loading || (pending && matches.isEmpty) {
                    EmptyView()
                } else if matches.isEmpty {
                    searchEmptyState
                        .listRowInsets(EdgeInsets(top: 48, leading: NumiSpacing.s5, bottom: 0, trailing: NumiSpacing.s5))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                } else {
                    if active && !pending && !privacy.isHidden && summary != .hidden {
                        SearchSummaryCard(summary: summary)
                            .listRowInsets(EdgeInsets(top: 0, leading: NumiSpacing.s5, bottom: NumiSpacing.s3, trailing: NumiSpacing.s5))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                    }
                    ForEach(matches.prefix(visibleCount)) { row in
                        Button {
                            isSearchFocused = false
                            onSelect(row.transaction)
                        } label: {
                            NumiRecordRow(
                                transaction: row.transaction,
                                categoryName: resolvedCategoryName(for: row),
                                iconName: resolvedIconName(for: row),
                                subtitle: resolvedSubtitle(for: row),
                                style: .card, showsDate: true
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(NumiPressStyle())
                        .onAppear {
                            if visibleCount < matches.count, row.id == matches[visibleCount - 1].id {
                                visibleCount += 60
                            }
                        }
                        .accessibilityIdentifier("search.record.\(row.transaction.id.uuidString)")
                        .listRowInsets(EdgeInsets(top: 0, leading: NumiSpacing.s5, bottom: NumiSpacing.s3, trailing: NumiSpacing.s5))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    }
                }
            }
            .allowsHitTesting(!pending)
            .accessibilityHidden(pending)
            .opacity(pending && !reduceMotion ? 0.65 : 1)
            .animation(NumiMotion.press(reduce: reduceMotion), value: pending)
            .listStyle(.plain)
            .scrollDismissesKeyboard(.interactively)
            .scrollContentBackground(.hidden)
            .background(NumiColor.surfacePage)
            .accessibilityIdentifier("list.transactionSearchResults")
        }
        .background(NumiColor.surfacePage)
        .animation(NumiMotion.panel(reduce: reduceMotion), value: filter.hasActiveCriteria)
        .onChange(of: privacy.isHidden) {
            if privacy.isHidden {
                filter.minimumAmount = nil
                filter.maximumAmount = nil
            }
        }
        .task(id: request) {
            visibleCount = 60
            guard active else {
                summary = .hidden
                filtered = []
                completed = nil
                return
            }
            do {
                if !request.filter.query.isEmpty && rows.count > 300 {
                    try await Task.sleep(for: .milliseconds(140))
                }
                let result = try await request.resultsWithSummary()
                try Task.checkCancellation()
                filtered = result.matches
                summary = result.summary
                completed = request
            } catch { /* Superseded by a newer search or dismissed. */ }
        }
        .navigationTitle(NumiLocalized.string("common.search"))
#if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if ledgerID != nil {
                    Button {
                        isSearchFocused = false
                        showingSaved = true
                    } label: {
                        PicnicIcon(name: "bookmark", size: 24).frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(NumiPressStyle())
                    .accessibilityLabel(NumiLocalized.string("saved.title"))
                    .accessibilityIdentifier("search.saved")
                }
                Button {
                    isSearchFocused = false
                    isFilterPresented = true
                } label: {
                    PicnicIcon(name: "filter", size: 25)
                        .overlay(alignment: .topTrailing) {
                            if filter.hasActiveCriteria {
                                Circle().fill(NumiColor.accentPrimary).frame(width: 7, height: 7)
                            }
                        }
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(NumiPressStyle())
                .accessibilityLabel(NumiLocalized.string("search.filters"))
                .accessibilityIdentifier("action.openTransactionFilters")
            }
            ToolbarItem(placement: .cancellationAction) {
                Button {
                    dismiss()
                } label: {
                    Text(NumiLocalized.string("common.close"))
                }
                .accessibilityIdentifier("action.closeTransactionSearch")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("page.transactionSearch")
        .numiSheet(isPresented: $isFilterPresented) {
            TransactionSearchFilterSheet(
                filter: $filter,
                categories: categories,
                accounts: accounts,
                currency: currency,
                codes: Set(rows.lazy.map { $0.transaction.amount.currencyCode }),
                choices: RecordTags.suggestions(rows.map(\.transaction)),
                hasProofs: rows.contains { $0.transaction.proofCount != nil }
            )
        }
        .numiSheet(isPresented: $showingSaved) {
            if let ledgerID {
                SavedSearchSheet(ledger: ledgerID, categories: categories, accounts: accounts, current: request.filter) { saved in
                    query = saved.query
                    filter = saved
                    filter.query = ""
                }
            }
        }
        .onAppear {
            isSearchFocused = !filter.hasActiveCriteria
        }
    }

    private var searchBar: some View {
        HStack(spacing: NumiSpacing.s3) {
            HStack(spacing: NumiSpacing.s2) {
                NumiSymbol(systemName: "magnifyingglass", size: 22)
                    .foregroundStyle(NumiColor.textTertiary)
                TextField(NumiLocalized.string("search.placeholder"), text: $query)
                    .focused($isSearchFocused)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit { isSearchFocused = false }
                    .textFieldStyle(.plain)
                    .font(NumiFont.body)
                    .accessibilityIdentifier("input.transactionSearch")
                if !query.isEmpty {
                    NumiClearFieldButton(text: $query)
                        .accessibilityIdentifier("action.clearSearch")
                }
            }
            .padding(.horizontal, NumiSpacing.s3)
            .numiField(active: isSearchFocused)

            if isSearchFocused {
                Button {
                    query = ""
                    isSearchFocused = false
                } label: {
                    Text(NumiLocalized.string("common.cancel"))
                        .font(NumiFont.body)
                        .foregroundStyle(NumiColor.accentDeep)
                }
                .buttonStyle(NumiPressStyle())
                .accessibilityIdentifier("action.cancelSearch")
            }
        }
    }

    private var searchRequest: TransactionSearchRequest {
        var criteria = filter
        criteria.query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if privacy.isHidden {
            criteria.minimumAmount = nil
            criteria.maximumAmount = nil
        }
        return TransactionSearchRequest(rows: rows, filter: criteria, accounts: accounts, categories: categories,
                                        hideAmounts: privacy.isHidden, locale: locale, currency: currency, history: history)
    }

    private func resolvedCategoryName(for row: TransactionSearchRow) -> String {
        RuntimeLocalizedDisplay.categoryName(
            for: row.transaction,
            categories: categories,
            fallbackCategoryName: row.fallbackCategoryName
        )
    }

    private func resolvedIconName(for row: TransactionSearchRow) -> String {
        RuntimeLocalizedDisplay.categoryIconName(
            for: row.transaction,
            categories: categories,
            fallbackCategoryIcon: row.fallbackIconName
        )
    }

    private func resolvedSubtitle(for row: TransactionSearchRow) -> String? {
        if row.transaction.type != .transfer, let id = row.transaction.accountID,
           let account = accounts.first(where: { $0.id == id }) {
            return account.localizedDisplayName
        }
        return RuntimeLocalizedDisplay.transferSubtitle(
            for: row.transaction,
            accounts: accounts,
            fallbackSubtitle: row.fallbackSubtitle
        )
    }

    private var searchEmptyState: some View {
        VStack(spacing: NumiSpacing.s4) {
            NumiCompanion(.searching, size: 92)
            Text(NumiLocalized.string("empty.search"))
                .font(NumiFont.bodyStrong)
                .foregroundStyle(NumiColor.textPrimary)
            Text(NumiLocalized.string("empty.search.hint"))
                .font(NumiFont.bodySmall)
                .foregroundStyle(NumiColor.textTertiary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("search.empty")
    }
}

private struct SearchSummaryCard: View {
    let summary: TransactionSearchRequest.Summary
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        Group {
            switch summary {
            case .hidden: EmptyView()
            case .excluded, .unavailable:
                Text(NumiLocalized.string(summary == .excluded ? "search.excluded" : "search.noTotals"))
                    .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
            case .spending(let net, let highest, let refunded):
                HStack(spacing: 8) {
                    layout {
                        metric("search.netExpense", "expense", net, NumiColor.expenseText)
                        if let highest { metric("search.largest", "highest", highest, NumiColor.textPrimary) }
                        if let refunded { metric("search.refunded", "refund", refunded, NumiColor.incomeText) }
                    }
                    if refunded == nil {
                        NumiCompanion(.searching, size: 42).accessibilityHidden(true)
                    }
                }
            case .totals(let totals):
                layout {
                    metric("search.netExpense", "expense", totals.expense, NumiColor.expenseText)
                    metric("insight.income", "income", totals.income, NumiColor.incomeText)
                    metric("insight.balance", "balance", totals.balance, NumiColor.textPrimary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(NumiSpacing.s3)
        .background(NumiPaper(fill: NumiColor.surfaceCardSubtle, radius: NumiRadius.card))
        .animation(NumiMotion.feedback(reduce: reduce), value: summary)
    }

    private var layout: AnyLayout {
        size.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 6))
    }

    private func metric(_ title: String, _ id: String, _ value: Money, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(NumiLocalized.string(title)).foregroundStyle(NumiColor.textSecondary).font(NumiFont.caption)
            Text(value.formatted(locale: locale))
                .foregroundStyle(color).font(NumiFont.rounded(size: 16, weight: .bold))
                .lineLimit(1).minimumScaleFactor(0.55)
                .contentTransition(reduce ? .identity : .numericText())
                .accessibilityIdentifier("search.total." + id)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
