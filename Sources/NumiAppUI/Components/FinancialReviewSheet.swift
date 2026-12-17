import SwiftUI
import NumiCore

private enum ReviewPage: String, CaseIterable { case changes, metrics, assets }

struct FinancialReviewSheet: View {
    let load: () async throws -> FinancialReview
    let categories: [NumiCore.Category]
    let account: String?
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dismiss) private var dismiss
    @State private var report: FinancialReview?
    @State private var failed = false
    @State private var page = ReviewPage.changes
    @State private var detail: FinancialReview.Change?
    @State private var duplicates = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if let detail, !privacy.isHidden {
                    Button { self.detail = nil } label: {
                        PicnicIcon(name: "back", size: 20).frame(width: 44, height: 44)
                    }.accessibilityIdentifier("review.back").accessibilityLabel(text("title"))
                    Text(title(detail)).font(NumiFont.title).lineLimit(1)
                } else { Text(text("title")).font(NumiFont.title) }
                Spacer()
                Button { dismiss() } label: {
                    PicnicIcon(name: "close", size: 19).frame(width: 44, height: 44)
                }.accessibilityLabel(NumiLocalized.string("common.cancel")).accessibilityIdentifier("review.close")
            }.buttonStyle(NumiPressStyle()).padding(.top, 12)
            if privacy.isHidden {
                Spacer()
                PicnicIcon(name: "hidden", size: 54)
                note("private").multilineTextAlignment(.center).padding().accessibilityIdentifier("review.private")
                Spacer()
            } else if let report {
                if let detail {
                    records(detail, report)
                } else {
                    NumiTabs(selection: $page, values: ReviewPage.allCases, prefix: "review.tab.") { text($0.rawValue) }
                        .padding(.bottom, 4)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 15) {
                            switch page {
                            case .changes: changes(report)
                            case .metrics: metrics(report)
                            case .assets: NetWorthChart(history: report.assets)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 14)
                    }.id(page).accessibilityIdentifier("review.scroll")
                }
            } else if failed {
                note("missing").padding()
                Spacer()
            } else {
                Spacer()
                ProgressView()
                Spacer()
            }
        }
        .animation(NumiMotion.panel(reduce: reduce), value: page)
        .animation(NumiMotion.panel(reduce: reduce), value: detail?.id)
        .padding(.horizontal, 16).background(NumiColor.surfacePage)
        .foregroundStyle(NumiColor.textPrimary)
        .task(id: privacy.isHidden) {
            guard !privacy.isHidden else { report = nil; detail = nil; return }
            do {
                let value = try await load()
                if !Task.isCancelled { report = value }
            } catch { if !Task.isCancelled { failed = true } }
        }
    }

    private func text(_ key: String) -> String { NumiLocalized.string("review." + key) }
    private func note(_ key: String) -> some View {
        Text(text(key)).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
    private func amount(_ value: Money?) -> String { value?.formatted() ?? "—" }
    private func rate(_ value: Double?) -> String {
        value?.formatted(.percent.precision(.fractionLength(0...1)).locale(NumiLocalized.currentLocale)) ?? "—"
    }
    private func category(_ item: FinancialReview.Change) -> NumiCore.Category? {
        guard case .category(let id) = item.id else { return nil }
        return categories.first { $0.id == id }
    }
    private func title(_ item: FinancialReview.Change) -> String {
        switch item.id {
        case .fixed: return text("fixed")
        case .subscriptions: return text("subscriptions")
        case .category: return category(item)?.localizedDisplayName ?? NumiLocalized.string("other.fallback")
        }
    }
    private func scope(_ report: FinancialReview) -> some View {
        Text([account, report.current.budgetDates].compactMap { $0 }.joined(separator: " · "))
            .font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
    }

    @ViewBuilder private func changes(_ report: FinancialReview) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            scope(report)
            Text(text("prior") + "  " + report.previous.budgetDates)
                .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
        }
        if !report.comparable { note("insufficient").accessibilityIdentifier("review.insufficient") }
        if report.changes.contains(where: { $0.current.net == nil || $0.previous.net == nil }) { note("missing") }
        if let biggest = report.changes.first, let driver = biggest.driver, let delta = biggest.difference,
           report.changes.allSatisfy({ $0.difference != nil }) {
            Button { detail = biggest } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(text("biggest")).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                        Text(title(biggest) + "  " + (delta.minorUnits > 0 ? "+" : "") + amount(delta))
                            .font(NumiFont.title).minimumScaleFactor(0.65)
                        Text(text(driver.rawValue)).font(NumiFont.bodySmall)
                    }
                    Spacer(minLength: 4)
                    NumiCompanion(.report, size: 68)
                }.multilineTextAlignment(.leading).padding(14).background(NumiPaper(fill: NumiColor.sky))
            }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("review.biggest")
        }
        if !report.changes.isEmpty {
            Text(text("categories")).numiSectionHeading()
            VStack(spacing: 0) {
                ForEach(report.changes) { change in
                    if change.id != report.changes.first?.id { Divider() }
                    changeRow(change, id: "category", compare: report.comparable)
                }
            }.padding(.horizontal, 13).numiCard()
        }
        Text(text("plans")).numiSectionHeading()
        VStack(spacing: 0) {
            changeRow(report.fixed, id: "fixed", compare: report.comparable)
            Divider()
            changeRow(report.subscriptions, id: "subscriptions", compare: report.comparable)
            if !report.overlaps.isEmpty {
                Divider()
                Button { withAnimation(NumiMotion.panel(reduce: reduce)) { duplicates.toggle() } } label: {
                    HStack {
                        PicnicIcon(name: "duplicate", size: 27)
                        Text(NumiLocalized.string("review.duplicates", report.overlaps.count)).font(NumiFont.bodyStrong)
                        Spacer()
                        PicnicIcon(name: "next", size: 14).rotationEffect(.degrees(duplicates ? 90 : 0))
                    }.frame(minHeight: 54).contentShape(Rectangle())
                }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("review.overlaps")
                if duplicates {
                    note("overlapHint").padding(.bottom, 6)
                    ForEach(report.overlaps.indices, id: \.self) { index in
                        Divider()
                        ForEach(report.overlaps[index]) { plan in
                            HStack {
                                PlanSymbolBadge(iconName: "repeat", logo: plan.logo, size: 30)
                                VStack(alignment: .leading) {
                                    Text(plan.name).font(NumiFont.body)
                                    Text(plan.nextBillingDate.numiFormatted(.dateTime.year().month().day()))
                                        .font(NumiFont.caption)
                                }
                                Spacer()
                                Text(amount(plan.nextPrice)).font(NumiFont.bodyStrong)
                            }.padding(.vertical, 8)
                        }
                    }
                }
            }
        }.padding(.horizontal, 13).numiCard()
        note("fixedHint")
    }

    private func changeRow(_ item: FinancialReview.Change, id: String, compare: Bool) -> some View {
        let empty = item.current.rows.isEmpty && item.previous.rows.isEmpty
        return Button { detail = item } label: {
            HStack(spacing: 9) {
                if let category = category(item) { CategoryIconView(iconName: category.icon, size: 34) }
                else { PicnicIcon(name: id == "fixed" ? "repeat" : "receipt", size: 32) }
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(title(item)).font(NumiFont.bodyStrong)
                        Spacer(minLength: 2)
                        if compare, let delta = item.difference {
                            Text(delta.minorUnits == 0 ? text("unchanged") : (delta.minorUnits > 0 ? "+" : "") + amount(delta))
                                .foregroundStyle(delta.minorUnits > 0 ? NumiColor.expenseText : NumiColor.textSecondary)
                                .font(NumiFont.bodyStrong)
                        } else { Text(compare ? "—" : amount(item.current.net)).font(NumiFont.bodyStrong) }
                    }
                    if !empty {
                        Text(changeSummary(item, compare: compare))
                            .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                    }
                }
                if !empty { PicnicIcon(name: "next", size: 13) }
            }.padding(.vertical, 12).frame(minHeight: 54).contentShape(Rectangle())
        }.buttonStyle(NumiPressStyle()).disabled(empty).accessibilityIdentifier("review." + id)
    }

    private func changeSummary(_ item: FinancialReview.Change, compare: Bool) -> String {
        let before = item.previous, after = item.current
        if compare, item.id == .fixed || item.id == .subscriptions {
            return amount(before.net) + " → " + amount(after.net)
        }
        if compare, after.rows.isEmpty { return text("stopped") }
        if compare, !before.rows.isEmpty, before.average != nil, after.average != nil {
            return NumiLocalized.string("review.compare", before.purchases, after.purchases,
                                        amount(before.average), amount(after.average))
        }
        if after.purchases == 0, let refunds = after.refunds, refunds.minorUnits > 0 {
            return text("refund") + " " + amount(refunds)
        }
        return NumiLocalized.string("review.count", after.purchases, amount(after.average))
    }

    private func records(_ change: FinancialReview.Change, _ report: FinancialReview) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                if let driver = change.driver {
                    Text(text(driver.rawValue)).font(NumiFont.bodyStrong).foregroundStyle(NumiColor.accentDeep)
                }
                note("averageHint")
                period(change.current, dates: report.current, label: "current")
                period(change.previous, dates: report.previous, label: "prior")
            }.padding(.vertical, 12)
        }.accessibilityIdentifier("review.records")
    }

    @ViewBuilder private func period(_ spending: FinancialReview.Spending, dates: DateInterval, label: String) -> some View {
        Text(text(label) + "  " + dates.budgetDates).numiSectionHeading().padding(.top, 6)
        if spending.rows.isEmpty { note("empty") }
        else {
            VStack(alignment: .leading, spacing: 5) {
                stat("net", amount(spending.net))
                Text(NumiLocalized.string("review.count", spending.purchases, amount(spending.average)))
                    .font(NumiFont.bodySmall)
                if let refunds = spending.refunds, refunds.minorUnits != 0 { stat("refund", amount(spending.refunds)) }
            }.padding(13).background(NumiPaper(fill: NumiColor.sky))
            ForEach(spending.rows) { row in
                let category = categories.first { $0.id == row.reportingCategory }
                NumiRecordRow(transaction: row, categoryName: row.isRefundReceipt ? text("refund") :
                    (category?.localizedDisplayName ?? NumiLocalized.string("other.fallback")),
                    iconName: category?.icon ?? "ellipsis.circle", showsDate: true)
            }
        }
    }

    private func stat(_ key: String, _ value: String) -> some View {
        HStack {
            Text(text(key)).font(NumiFont.bodySmall)
            Spacer()
            Text(value).font(NumiFont.bodyStrong).accessibilityIdentifier("review.value." + key)
        }.frame(minHeight: 30)
    }

    @ViewBuilder private func metrics(_ report: FinancialReview) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            scope(report)
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(text("savings")).font(NumiFont.body)
                    Text(rate(report.savingsRate)).font(NumiFont.amountLarge).accessibilityIdentifier("review.savings")
                }
                Spacer()
                NumiCompanion(.growing, size: 74)
            }
            note("savingsHint")
        }.padding(15).background(NumiPaper(fill: NumiColor.sky))
        VStack(alignment: .leading, spacing: 6) {
            stat("fixedShare", rate(report.fixedShare))
            stat("subscriptionShare", rate(report.subscriptionShare))
            note("sharesHint")
            if report.summary == nil { note("missing") }
        }.padding(14).numiCard()
        Text(text("today")).numiSectionHeading()
        VStack(alignment: .leading, spacing: 6) {
            stat("budget", rate(report.budgetUsed))
            if let value = report.budget {
                Text(value.interval.budgetDates).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                note("budgetHint")
            } else { note(report.hasBudget ? "missing" : "noBudget") }
            Divider().padding(.vertical, 4)
            stat("debt", amount(report.assets?.debt))
            stat("liquid", amount(report.assets?.liquid))
            stat("coverage", report.assets?.coverageMonths.map { NumiLocalized.string("review.months", $0.formatted(.number.precision(.fractionLength(1)).locale(NumiLocalized.currentLocale))) } ?? "—")
            note("coverageHint")
            if report.assets?.debt == nil { note(report.assets?.accountCount == 0 ? "noAccounts" : "missing") }
        }.padding(14).numiCard()
    }
}
