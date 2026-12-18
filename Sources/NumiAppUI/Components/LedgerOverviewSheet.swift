import SwiftUI
import NumiCore

struct LedgerOverviewSheet: View {
    let input: LedgerOverview.Input
    let categories: [NumiCore.Category]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var report: LedgerOverview?
    @State private var selected: Set<UUID>?
    @State private var detailID: UUID?
    @State private var chosenCurrency: String?

    private struct Request: Equatable {
        let revision: Int
        let interval: DateInterval
        let accountID: UUID?
        let rates: ExchangeRateHistory
        let currency: String
        let hidden: Bool
    }

    private var currency: String { chosenCurrency ?? input.currency }
    private var dates: String {
        let start = input.interval.start
        let last = input.interval.end.addingTimeInterval(-1)
        if Calendar.current.isDate(start, inSameDayAs: last) {
            return start.numiFormatted(.dateTime.year().month().day())
        }
        return start.numiFormatted(.dateTime.year().month().day()) + " – " +
            last.numiFormatted(.dateTime.year().month().day())
    }
    private var detail: LedgerOverview.Book? {
        guard !privacy.isHidden, let detailID else { return nil }
        return report?.books.first { $0.id == detailID }
    }

    var body: some View {
        let request = Request(revision: input.revision, interval: input.interval, accountID: input.accountID,
                              rates: input.rates, currency: currency, hidden: privacy.isHidden)
        VStack(spacing: 0) {
            header
            if privacy.isHidden {
                Spacer()
                PicnicIcon(name: "hidden", size: 50)
                note("overview.private").multilineTextAlignment(.center).padding().accessibilityIdentifier("overview.private")
                Spacer()
            } else if let report, report.currency == request.currency {
                if let detail { records(detail, currency: report.currency) }
                else { overview(report, selection: selected ?? report.defaultSelection) }
            } else {
                Spacer()
                ProgressView()
                Spacer()
            }
        }
        .animation(NumiMotion.panel(reduce: reduce), value: detailID)
        .padding(.horizontal, 16)
        .background(NumiColor.surfacePage)
        .foregroundStyle(NumiColor.textPrimary)
        .task(id: request) {
            guard !request.hidden else { report = nil; selected = nil; detailID = nil; return }
            let source = input
            let result = await Task.detached(priority: .userInitiated) {
                LedgerOverview(source, currency: request.currency)
            }.value
            guard !Task.isCancelled else { return }
            if let selected {
                let valid = selected.intersection(result.books.map(\.id))
                self.selected = valid.isEmpty ? nil : valid
            }
            report = result
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            if detail != nil {
                Button { detailID = nil } label: {
                    PicnicIcon(name: "prev", size: 18).foregroundStyle(NumiColor.textPrimary).frame(width: 44, height: 44)
                }.accessibilityIdentifier("overview.back").accessibilityLabel(NumiLocalized.string("overview.title"))
            }
            Text(detail?.ledger.localizedDisplayName ?? NumiLocalized.string("overview.title"))
                .font(NumiFont.title).lineLimit(2).minimumScaleFactor(0.78)
            Spacer(minLength: 0)
            Button { dismiss() } label: {
                PicnicIcon(name: "close", size: 19).frame(width: 44, height: 44)
            }.accessibilityLabel(NumiLocalized.string("common.close")).accessibilityIdentifier("overview.close")
        }.buttonStyle(NumiPressStyle()).padding(.top, 10)
    }

    private var scope: some View {
        let name = input.accounts.first { $0.id == input.accountID }?.localizedDisplayName
        return HStack {
            Text([name, dates].compactMap { $0 }.joined(separator: " · "))
                .font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
            Spacer(minLength: 4)
            if let currencies = report?.availableCurrencies, currencies.count > 1 {
                Menu {
                    ForEach(currencies, id: \.self) { code in
                        Button { chosenCurrency = code } label: {
                            if code == currency { Label(code, picnicSymbol: "checkmark") }
                            else { Text(code) }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(currency).font(NumiFont.bodyStrong)
                        PicnicIcon(name: "expand", size: 13)
                    }.foregroundStyle(NumiColor.accentDeep).frame(minHeight: 44)
                }.accessibilityIdentifier("overview.currency")
            } else {
                Text(currency).numiBadge()
            }
        }
    }

    private func overview(_ report: LedgerOverview, selection: Set<UUID>) -> some View {
        let total = report.combined(selection)
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                scope
                totals(total)
                HStack {
                    Text(NumiLocalized.string("overview.count", selection.count)).numiSectionHeading()
                    Spacer()
                    if selection != report.defaultSelection {
                        Button(NumiLocalized.string("overview.reset")) {
                            withAnimation(NumiMotion.feedback(reduce: reduce)) { selected = nil }
                        }.buttonStyle(NumiPressStyle()).font(NumiFont.bodySmall)
                        .foregroundStyle(NumiColor.accentDeep).accessibilityIdentifier("overview.reset")
                    }
                }
                bookList(report.books.filter { !$0.ledger.isArchived }, selection)
                if report.books.contains(where: { $0.ledger.isArchived }) {
                    Text(NumiLocalized.string("ledger.archived")).numiSectionHeading()
                    bookList(report.books.filter { $0.ledger.isArchived }, selection)
                }
                note("overview.rules")
                if report.assets.includedAccountCount > 0 { assets(report.assets) }
            }.padding(.bottom, 24)
        }.scrollIndicators(.hidden).accessibilityIdentifier("overview.scroll")
    }

    @ViewBuilder private func totals(_ summary: TransactionSummary?) -> some View {
        let value = summary?.balance.formatted() ?? "—"
        NumiPicnicHeader(scene: .analysis, reservesFullWidth: value.count > 13, compact: true) {
            VStack(alignment: .leading, spacing: 4) {
                Text(NumiLocalized.string("insight.balance")).font(NumiFont.bodyStrong)
                Text(value).font(NumiFont.amountLarge.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.42)
                    .contentTransition(reduce ? .identity : .numericText()).accessibilityIdentifier("overview.balance")
            }
        }
        let metrics = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        metrics {
            metric("income", summary?.income, color: NumiColor.incomeText)
            metric("expense", summary?.expense, color: NumiColor.expenseText)
        }.padding(.horizontal, 4)
        if summary == nil {
            note("overview.unavailable").accessibilityIdentifier("overview.unavailable")
        } else if summary?.recordCount == 0 {
            note("review.empty").accessibilityIdentifier("overview.empty")
        }
    }

    private func metric(_ key: String, _ amount: Money?, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            note("insight." + key)
            Text(amount?.formatted() ?? "—").font(NumiFont.bodyStrong.monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.45).foregroundStyle(color)
                .accessibilityIdentifier("overview." + key)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bookList(_ books: [LedgerOverview.Book], _ selection: Set<UUID>) -> some View {
        VStack(spacing: 0) {
            ForEach(books) { book in
                let included = selection.contains(book.id)
                if books.first?.id != book.id { Divider().padding(.leading, 48) }
                HStack(spacing: 4) {
                    Button {
                        var ids = selection
                        if included { ids.remove(book.id) } else { ids.insert(book.id) }
                        guard !ids.isEmpty else { return }
                        withAnimation(NumiMotion.feedback(reduce: reduce)) { selected = ids }
                    } label: {
                        PicnicIcon(name: included ? "done" : "radio", size: 23)
                            .foregroundStyle(included ? NumiColor.accentDeep : NumiColor.textTertiary)
                            .frame(width: 44, height: 48).contentShape(Rectangle())
                    }
                    .disabled(included && selection.count == 1)
                    .accessibilityLabel(NumiLocalized.string("overview.include", book.ledger.localizedDisplayName))
                    .accessibilityAddTraits(included ? .isSelected : [])
                    .accessibilityIdentifier("overview.select")
                    Button { detailID = book.id } label: {
                        HStack(spacing: 7) {
                            bookLabel(book)
                            PicnicIcon(name: "next", size: 14)
                        }.padding(.vertical, 12).contentShape(Rectangle())
                    }.accessibilityIdentifier("overview.book")
                }
            }
        }.buttonStyle(NumiPressStyle()).padding(.leading, 4).padding(.trailing, 12).numiCard()
    }

    private func bookLabel(_ book: LedgerOverview.Book) -> some View {
        let count = book.records.count == 1 ? NumiLocalized.string("overview.one") :
            NumiLocalized.string("insight.transaction.count", book.records.count)
        let value = book.summary?.balance.formatted()
        let stack = typeSize.isAccessibilitySize || (value?.count ?? 0) > 12
        let layout = stack ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            VStack(alignment: .leading, spacing: 3) {
                Text(book.ledger.localizedDisplayName).font(NumiFont.bodyStrong)
                Text(book.ledger.currencyCode + " · " + count)
                    .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Text(value ?? NumiLocalized.string("overview.check")).font(NumiFont.bodyStrong.monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(value == nil ? NumiColor.accentDeep : NumiColor.textPrimary)
        }.multilineTextAlignment(.leading)
    }

    private func assets(_ assets: AccountAssetSummary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(NumiLocalized.string("overview.assets")).font(NumiFont.bodyStrong)
            Text(assets.unavailableAccountCount == 0 ? assets.total.formatted() : "—")
                .font(NumiFont.title).lineLimit(1).minimumScaleFactor(0.5).accessibilityIdentifier("overview.assets")
            note(assets.unavailableAccountCount == 0 ? "overview.shared" : "overview.assetsMissing")
        }.frame(maxWidth: .infinity, alignment: .leading).padding(14).numiCard()
    }

    private func records(_ book: LedgerOverview.Book, currency: String) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                scope
                totals(book.summary)
                ForEach(book.records) { row in
                    let category = categories.first { $0.id == row.reportingCategory }
                    let title = category?.localizedDisplayName ?? NumiLocalized.string("other.fallback")
                    NumiRecordRow(transaction: row, categoryName: row.isRefundReceipt ? NumiLocalized.string("review.refund") : title,
                                  iconName: category?.icon ?? "ellipsis.circle",
                                  subtitle: conversion(row, currency), showsDate: true)
                }
            }.padding(.vertical, 12)
        }.accessibilityIdentifier("overview.records")
    }

    private func conversion(_ row: NumiCore.Transaction, _ currency: String) -> String? {
        switch LedgerConversion(row, currencyCode: currency, history: input.rates) {
        case .original: return nil
        case .fixed(let value): return NumiLocalized.string("overview.fixed", value.formatted())
        case .historical(let value, let date):
            return NumiLocalized.string("overview.rate", date.numiFormatted(.dateTime.year().month().day()), value.formatted())
        case .unavailable: return NumiLocalized.string("overview.noQuote", row.amount.currencyCode, currency)
        }
    }

    private func note(_ key: String) -> some View {
        Text(NumiLocalized.string(key)).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
