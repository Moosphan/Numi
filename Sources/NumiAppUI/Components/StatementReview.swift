import SwiftUI
import NumiCore

struct StatementPreview: Sendable {
    struct Input: Equatable, Sendable {
        let mapping: CSVImportMapping
        let accounts: [String: UUID]
        let rules: [String: UUID]
        var directory: [MerchantRule] = []
    }

    enum SkipFilter: String, CaseIterable, Sendable {
        case all, conflict, columns, duplicate, refund, transfer, other

        var title: String { NumiLocalized.string("statement.filter." + rawValue) }
    }

    enum Skipped: Sendable {
        indirect case match(CSVReviewMatch)
        case invalid(CSVImportError)

        var line: Int {
            switch self {
            case .match(let match): match.line
            case .invalid(let error): error.lineNumber
            }
        }

        var filter: SkipFilter {
            switch self {
            case .match(let match): return match.kind == .duplicate ? .duplicate : .conflict
            case .invalid(let error):
                switch error.code {
                case .walletReview(.orderConflict): return .conflict
                case .walletReview(.columns): return .columns
                case .walletReview(.refund): return .refund
                case .walletReview(.transfer): return .transfer
                default: return .other
                }
            }
        }

        func message(privacy: PrivacyAmountDisplayPolicy) -> String {
            switch self {
            case .match(let match):
                let key = match.kind == .duplicate ? "nm.duplicate" : "nm.conflict"
                let tx = match.transaction
                return [NumiLocalized.string(key), tx.note, privacy.display(tx.amount)]
                    .filter { !$0.isEmpty }.joined(separator: " · ")
            case .invalid(let error):
                switch error.code {
                case .walletReview(let reason):
                    var parts = [NumiLocalized.string("statement.skip." + reason.rawValue)]
                    if let line = error.relatedLine { parts.append(NumiLocalized.string("statement.compare", line)) }
                    if !error.message.isEmpty { parts.append(error.message) }
                    return parts.joined(separator: " · ")
                case .invalidField(.type):
                    return NumiLocalized.string("map.type")
                case .invalidField(let field):
                    return NumiLocalized.string("map.invalid", NumiLocalized.string("io.import.csv.field." + field.rawValue))
                case .accountCurrencyMismatch:
                    return NumiLocalized.string("io.import.csv.error.account.currency.mismatch")
                case .convertedAmountCurrencyMismatch:
                    return NumiLocalized.string("io.import.csv.error.converted.amount.currency.mismatch")
                case nil:
                    return NumiLocalized.string(privacy.isHidden ? "statement.invalid" : "map.fallback")
                }
            }
        }
    }

    let source: CSVImportDocument.WalletSource?
    let format: CSVImportDocument.Format

    var sourceLabel: String {
        var parts: [String] = []
        switch source {
        case .wechat: parts.append(NumiLocalized.string("statement.source.wechat"))
        case .alipay: parts.append(NumiLocalized.string("statement.source.alipay"))
        case nil: break
        }
        parts.append(format.rawValue)
        let count = candidates.count + skipped.count
        parts.append(NumiLocalized.string(count == 1 ? "statement.source.one" : "statement.source.rows", count))
        return parts.joined(separator: " · ")
    }

    let input: Input
    let candidates: [CSVImportCandidate]
    let proposals: [Int: [WalletResolution]]
    let skipped: [Skipped]
    private let groups: [SkipFilter: [Skipped]]
    let merchants: [String]
    let assignments: [String: UUID]
    let showRowAccount: Bool
    let accountCurrencies: [String]

    var filters: [SkipFilter] {
        SkipFilter.allCases.filter { $0 == .all || groups[$0] != nil }
    }

    func rows(for filter: SkipFilter) -> [Skipped] {
        filter == .all ? skipped : groups[filter] ?? []
    }

    init(input: Input, document: CSVImportDocument, context: CSVImportContext, existing: [NumiCore.Transaction],
         subscriptions: [Subscription] = [], deletedIDs: Set<UUID> = []) {
        self.input = input
        source = document.walletSource
        format = document.format
        showRowAccount = !document.wallet
        assignments = document.wallet && !input.directory.isEmpty
            ? MerchantStorage.assignments(document, input.directory, input.rules, ledger: context.ledger.id) : input.rules
        let preview = NumiCSVImporter.preview(document: document, mapping: input.mapping, context: context,
                                              existing: existing, merchantRules: assignments, fallbackAccounts: input.accounts)
        var currencies = preview.accountCurrencies
        if !document.reviewPayments.isEmpty { currencies.insert("CNY") }
        accountCurrencies = currencies.sorted()
        var options: [Int: [WalletResolution]] = [:]
        var available = preview.candidates
        if document.wallet, let account = input.accounts["CNY"],
           context.accounts.contains(where: { $0.id == account && !$0.isHidden && $0.balance.currencyCode == "CNY" }) {
            let index = WalletReconciliation(ledgerID: context.ledger.id, records: existing,
                                              subscriptions: subscriptions, excluding: deletedIDs, merchants: input.directory)
            available = available.map { row in
                let proposals = index.matches(row.transaction, kind: .payment)
                guard !proposals.isEmpty else { return row }
                options[row.line] = proposals
                return CSVImportCandidate(line: row.line, transaction: row.transaction, similar: true)
            }
            for item in document.reviewPayments {
                let tx = NumiCore.Transaction(id: item.id, type: item.direction, amount: item.amount, occurredAt: item.date,
                    accountID: account, ledgerID: context.ledger.id, note: item.merchant)
                let proposals = index.matches(tx, kind: item.kind)
                guard !proposals.isEmpty else { continue }
                options[item.line] = proposals
                available.append(CSVImportCandidate(line: item.line, transaction: tx, similar: true))
            }
            if !document.reviewPayments.isEmpty { available.sort { $0.line < $1.line } }
        }
        proposals = options
        candidates = available
        let matches = preview.matches.filter { $0.kind != .similar }.map(Skipped.match)
        skipped = (matches + preview.errors.filter { options[$0.lineNumber] == nil }.map(Skipped.invalid)).sorted { $0.line < $1.line }
        groups = Dictionary(grouping: skipped, by: \.filter)
        if document.wallet {
            let names = document.rows.lazy.filter { $0.values[1] == "支出" }.map { $0.values[5] }
            merchants = Set(names).union(input.rules.keys).filter { !$0.isEmpty }.sorted()
        } else {
            merchants = []
        }
    }
}

private extension TransactionType {
    var statementColor: Color {
        switch self {
        case .income: NumiColor.incomeText
        case .expense: NumiColor.expenseText
        case .transfer: NumiColor.accentDeep
        }
    }

    var statementLabel: String { NumiLocalized.string("record." + rawValue) }
}

struct StatementTotals: View {
    let ledger: Ledger
    let sourceLabel: String
    let summary: StatementSelection.Summary
    @Environment(\.privacyAmountDisplayPolicy) private var privacy

    var body: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            HStack {
                NumiSymbol(systemName: "book", size: 24)
                VStack(alignment: .leading, spacing: 3) {
                    Text(ledger.localizedDisplayName).font(NumiFont.bodyStrong)
                    Text(sourceLabel)
                        .font(NumiFont.footnote)
                        .foregroundStyle(NumiColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("statement.source")
                }
                Spacer(minLength: 0)
                if !summary.overflow {
                    Text(NumiLocalized.string("statement.selected", summary.transactions.count + summary.resolutions.count))
                        .numiBadge()
                        .accessibilityIdentifier("statement.selected")
                }
            }
            NumiInsetDivider(leadingInset: 0)
            if summary.overflow {
                Text(NumiLocalized.string("statement.overflow")).foregroundStyle(NumiColor.negativeText)
            } else if summary.totals.isEmpty && summary.resolutions.isEmpty {
                Text(NumiLocalized.string("statement.none")).foregroundStyle(NumiColor.textSecondary)
            } else {
                ForEach(summary.totals.indices, id: \.self) { index in
                    let total = summary.totals[index]
                    let code = total.amount.currencyCode
                    HStack(spacing: NumiSpacing.s2) {
                        Text(total.type.statementLabel).font(NumiFont.bodySmall)
                        Text(code).font(NumiFont.caption).foregroundStyle(NumiColor.textSecondary)
                        Spacer(minLength: 0)
                        Text(privacy.display(total.amount))
                            .font(NumiFont.rounded(size: 20, weight: .bold))
                            .foregroundStyle(total.type.statementColor)
                            .accessibilityIdentifier("statement.total." + code + "." + total.type.rawValue)
                    }
                }
            }
            if !summary.resolutions.isEmpty {
                let refunds = summary.resolutions.filter { $0.kind == .refund }
                let linked = summary.resolutions.count - refunds.count
                if linked > 0 { Text(NumiLocalized.string("reconcile.count", linked)) }
                if summary.excessiveRefund {
                    Text(NumiLocalized.string("reconcile.excess")).foregroundStyle(NumiColor.negativeText)
                } else if let amount = summary.refundTotal {
                    HStack {
                        Text(NumiLocalized.string("reconcile.refunds", refunds.count))
                        Spacer()
                        Text(privacy.display(amount)).font(NumiFont.bodyStrong)
                            .foregroundStyle(NumiColor.incomeText).monospacedDigit()
                    }
                }
            }
        }
        .font(NumiFont.bodySmall)
        .foregroundStyle(NumiColor.textPrimary)
        .padding(NumiSpacing.s4)
        .numiCard()
    }
}

enum StatementTab { case available, skipped }

struct StatementRows: View {
    let preview: StatementPreview
    @Binding var selection: StatementSelection
    @Binding var tab: StatementTab
    @Binding var filter: StatementPreview.SkipFilter
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.privacyAmountDisplayPolicy) private var privacy

    var body: some View {
        VStack(spacing: NumiSpacing.s2) {
            if !preview.skipped.isEmpty {
                NumiTabs(selection: $tab, values: [.available, .skipped], prefix: "statement.tab.") {
                    $0 == .available ? NumiLocalized.string("statement.available", preview.candidates.count)
                        : NumiLocalized.string("statement.skipped", preview.skipped.count)
                }
            }
            if tab == .skipped && !preview.skipped.isEmpty {
                if preview.filters.count > 2 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        NumiTabs(selection: $filter, values: preview.filters, prefix: "statement.filter.", scrollable: true) {
                            $0.title + " " + String(preview.rows(for: $0).count)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }
                if !preview.rows(for: .conflict).isEmpty && (filter == .all || filter == .conflict) {
                    Text(NumiLocalized.string("statement.conflict.help"))
                        .font(NumiFont.footnote)
                        .foregroundStyle(NumiColor.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                let rows = preview.rows(for: filter)
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(rows, id: \.line) { row in
                        if row.line != rows.first?.line { NumiInsetDivider(leadingInset: 16) }
                        HStack(alignment: .top, spacing: NumiSpacing.s2) {
                            Text("#" + String(row.line)).numiBadge()
                            Text(row.message(privacy: privacy))
                                .font(NumiFont.bodySmall)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(NumiSpacing.s3)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("statement.skip." + String(row.line))
                    }
                }
                .numiCard()
            } else {
                reviewButton(.conflict)
                reviewButton(.columns)
                if preview.candidates.isEmpty {
                    Text(NumiLocalized.string("statement.empty")).font(NumiFont.bodySmall)
                } else {
                    availableRows
                }
            }
        }
        .foregroundStyle(NumiColor.textPrimary)
    }

    @ViewBuilder
    private func reviewButton(_ reason: StatementPreview.SkipFilter) -> some View {
        let count = preview.rows(for: reason).count
        if count > 0 {
            Button {
                withAnimation(NumiMotion.tab(reduce: reduce)) {
                    filter = reason
                    tab = .skipped
                }
            } label: {
                HStack(spacing: NumiSpacing.s2) {
                    NumiSymbol(systemName: "exclamationmark.triangle", size: 20)
                    Text(NumiLocalized.string("statement." + reason.rawValue + ".review", count))
                        .font(NumiFont.bodySmall)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    NumiSymbol(systemName: "chevron.right", size: 14)
                }
                .foregroundStyle(NumiColor.expenseText)
                .padding(.horizontal, NumiSpacing.s3)
                .frame(minHeight: 44)
                .background(NumiPaper(fill: NumiColor.expenseBackground))
            }
            .buttonStyle(NumiPressStyle())
            .accessibilityIdentifier(reason == .conflict ? "statement.reviewConflicts" : "statement.reviewColumns")
        }
    }

    @ViewBuilder
    private var availableRows: some View {
        HStack {
            Button { selection.reset() } label: {
                Text(NumiLocalized.string("statement.reset")).frame(minHeight: 44)
            }
            .accessibilityIdentifier("statement.reset")
            Spacer()
            Button { selection.clear() } label: {
                Text(NumiLocalized.string("common.clear")).frame(minHeight: 44)
            }
            .accessibilityIdentifier("statement.clear")
        }
        .font(NumiFont.bodySmall)
        .buttonStyle(NumiPressStyle())
        .foregroundStyle(NumiColor.accentDeep)
        .frame(minHeight: 44)
        LazyVStack(spacing: 0) {
            ForEach(preview.candidates, id: \.line) { row in
                if row.line != preview.candidates.first?.line { NumiInsetDivider(leadingInset: 48) }
                if let options = preview.proposals[row.line] {
                    StatementMatchRow(row: row, options: options, selection: $selection)
                } else { candidate(row) }
            }
        }
        .numiCard()
    }

    private func candidate(_ row: CSVImportCandidate) -> some View {
        let tx = row.transaction
        let selected = selection.includes(row)
        return Button {
            selection.toggle(row)
        } label: {
            HStack(spacing: NumiSpacing.s3) {
                NumiCheck(selected: selected)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(tx.note.isEmpty ? tx.type.statementLabel : tx.note)
                            .lineLimit(2)
                        Spacer(minLength: 0)
                        Text(privacy.display(tx.amount)).foregroundStyle(tx.type.statementColor)
                            .layoutPriority(1)
                    }
                    .font(NumiFont.bodyStrong)
                    Text(["#" + String(row.line), tx.type.statementLabel,
                          tx.occurredAt.numiFormatted(.dateTime.year().month().day().hour().minute())].joined(separator: " · "))
                        .foregroundStyle(NumiColor.textSecondary)
                    if preview.showRowAccount && tx.accountID == nil {
                        Text(NumiLocalized.string("statement.needsAccount", tx.amount.currencyCode))
                            .foregroundStyle(NumiColor.negativeText)
                    }
                    if row.similar {
                        Text(NumiLocalized.string("statement.similar")).foregroundStyle(NumiColor.negativeText)
                    }
                }
                .font(NumiFont.footnote)
                .multilineTextAlignment(.leading)
            }
            .padding(NumiSpacing.s3)
            .contentShape(Rectangle())
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("statement.row." + String(row.line))
    }
}
