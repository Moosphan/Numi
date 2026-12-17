import SwiftUI
import NumiCore

struct FinancialCalendarView: View {
    let ledger: Ledger
    let actions: FinancialActions
    let subscriptions: [Subscription]
    let plans: [InstallmentPlan]
    let periods: [InstallmentPeriod]
    let accounts: [Account]
    let categories: [NumiCore.Category]
    let revision: Int
    let records: (DateInterval) -> [NumiCore.Transaction]
    let open: (FinancialCalendar.Target) -> Void
    @State private var day = Calendar.current.startOfDay(for: Date())
    @State private var list = false
    @State private var adding = false
    private struct Selection: Identifiable {
        let rule: RecurringRule
        let date: Date?
        var id: UUID { rule.id }
    }
    @State private var selected: Selection?
    @State private var overview: FinancialCalendar?
    @State private var projection = false
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.accessibilityReduceMotion) private var reduce
    private let calendar = Calendar.current
    private var month: DateInterval { calendar.dateInterval(of: .month, for: day)! }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                if let overview {
                    balances(overview)
                    NumiTabs(selection: $list, values: [false, true], prefix: "flow.list.") {
                        NumiLocalized.string($0 ? "flow.list" : "flow.calendar")
                    }
                    monthHeader
                    if !list { grid(overview) }
                    let dates = list ? overview.days.keys.sorted() : [day]
                    if dates.isEmpty { empty }
                    ForEach(dates, id: \.self) { date in
                        Text(date.numiFormatted(.dateTime.month().day().weekday())).numiSectionHeading()
                        let rows = overview.days[date] ?? []
                        if rows.isEmpty { empty }
                        ForEach(rows) { row in entry(row) }
                    }
                    let earlier = overview.overdue.filter { $0.day < month.start }
                    if !earlier.isEmpty {
                        Text(NumiLocalized.string("flow.earlierDues")).numiSectionHeading()
                        ForEach(earlier) { row in entry(row) }
                    }
                    rules
                }
            }
            .padding(16).padding(.bottom, 110)
            .animation(NumiMotion.tab(reduce: reduce), value: list)
        }
        .background(NumiColor.surfacePage)
        .navigationTitle(NumiLocalized.string("flow.title"))
        .modifier(LargeTitleNavigationChrome())
        .accessibilityIdentifier("flow.scroll")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { adding = true } label: { NumiSymbol(systemName: "plus", size: 23) }
                    .accessibilityLabel(NumiLocalized.string("flow.add")).accessibilityIdentifier("flow.add")
            }
        }
        .task(id: "\(revision)-\(month.start.timeIntervalSince1970)") {
            overview = FinancialCalendar(ledger: ledger, rules: actions.rules, subscriptions: subscriptions, plans: plans,
                periods: periods, records: records(month), accounts: accounts, month: day, now: Date())
        }
        .numiSheet(isPresented: $adding) {
            RecurringEditor(ledger: ledger, categories: categories, accounts: accounts, actions: actions)
        }
        .numiSheet(item: $selected) { item in
            RecurringDetail(rule: item.rule, selectedDate: item.date, account: accounts.first { $0.id == item.rule.accountID },
                            actions: actions, currency: ledger.currencyCode)
                .presentationDetents([.medium, .large])
        }
    }

    private var empty: some View {
        Text(NumiLocalized.string("flow.empty")).font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
    }

    private var rules: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(NumiLocalized.string("flow.rules")).numiSectionHeading()
            ForEach(actions.rules.filter { $0.ledgerID == ledger.id }) { rule in
                Button { selected = Selection(rule: rule, date: rule.due()) } label: {
                    NumiValueRow(title: rule.name, icon: "repeat") {
                        Text(rule.due()?.numiFormatted(.dateTime.month().day()) ?? NumiLocalized.string("flow.done"))
                    }.padding(.horizontal, 14).numiCard()
                }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("flow.rule.\(rule.id)")
            }
            Button(NumiLocalized.string("flow.add")) { adding = true }
                .buttonStyle(NumiPressStyle()).frame(minHeight: 44)
        }
    }

    private func balances(_ model: FinancialCalendar) -> some View {
        let sources = accounts.filter { model.projections[$0.id] != nil }
        let warning = model.projections.values.contains { $0.firstShortfall != nil }
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(NumiMotion.feedback(reduce: reduce)) { projection.toggle() }
            } label: {
                HStack {
                    PlanSymbolBadge(iconName: "wallet.pass", size: 32)
                    Text(NumiLocalized.string("flow.balance")).font(NumiFont.bodyStrong)
                    Spacer()
                    NumiSymbol(systemName: "chevron.right", size: 15).rotationEffect(.degrees(projection ? 90 : 0))
                }.frame(minHeight: 44)
            }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("flow.balance")
            if warning && !privacy.isHidden {
                Text(NumiLocalized.string("flow.short")).font(NumiFont.bodySmall).foregroundStyle(NumiColor.negativeText)
            }
            if projection {
                Text(NumiLocalized.string("flow.explain")).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                ForEach(sources) { source in
                    if let estimate = model.projections[source.id] {
                        Divider()
                        Text(source.localizedDisplayName).font(NumiFont.bodyStrong)
                        Text(privacy.display(source.balance) + " → " + (estimate.balance.map { privacy.display($0) } ?? "—"))
                            .font(NumiFont.bodySmall)
                        if let date = estimate.firstShortfall, !privacy.isHidden {
                            Text(NumiLocalized.string("flow.shortOn", date.numiFormatted(.dateTime.month().day())))
                                .font(NumiFont.footnote).foregroundStyle(NumiColor.negativeText)
                        }
                    }
                }
                if model.unassigned || model.projections.values.contains(where: \.incomplete) {
                    Text(NumiLocalized.string("flow.incomplete")).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                }
            }
        }.foregroundStyle(NumiColor.textPrimary).padding(14).numiCard()
    }

    private var monthHeader: some View {
        HStack {
            move(-1)
            Spacer()
            Text(day.numiFormatted(.dateTime.year().month())).font(NumiFont.bodyStrong).foregroundStyle(NumiColor.textPrimary)
            Spacer()
            Button(NumiLocalized.string("flow.today")) { day = calendar.startOfDay(for: Date()) }
                .buttonStyle(NumiPressStyle()).font(NumiFont.bodySmall).frame(minHeight: 44)
            move(1)
        }
    }

    private func move(_ offset: Int) -> some View {
        Button {
            if let date = calendar.date(byAdding: .month, value: offset, to: month.start) {
                withAnimation(NumiMotion.tab(reduce: reduce)) { day = date }
            }
        } label: {
            NumiSymbol(systemName: offset < 0 ? "chevron.left" : "chevron.right", size: 18).frame(width: 44, height: 44)
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityLabel(NumiLocalized.string(offset < 0 ? "flow.prev" : "flow.next"))
    }

    private func grid(_ model: FinancialCalendar) -> some View {
        let skip = (calendar.component(.weekday, from: month.start) + 7 - calendar.firstWeekday) % 7
        let count = calendar.range(of: .day, in: .month, for: day)?.count ?? 0
        var localized = calendar
        localized.locale = NumiLocalized.currentLocale
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 2) {
            ForEach(0..<7, id: \.self) { index in
                Text(localized.veryShortStandaloneWeekdaySymbols[(calendar.firstWeekday - 1 + index) % 7])
                    .font(NumiFont.caption).foregroundStyle(NumiColor.textSecondary)
            }
            ForEach(-skip..<count, id: \.self) { index in
                if index < 0 { Color.clear.frame(height: 44) }
                else if let date = calendar.date(byAdding: .day, value: index, to: month.start) {
                    let rows = model.days[date] ?? []
                    Button {
                        withAnimation(NumiMotion.feedback(reduce: reduce)) { day = date }
                    } label: {
                        VStack(spacing: 4) {
                            Text(String(index + 1)).font(NumiFont.bodyStrong)
                            Circle().fill(rows.isEmpty ? Color.clear : NumiColor.accentDeep).frame(width: 5, height: 5)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background { if date == day { NumiPaper(fill: NumiColor.tabMark, radius: 12) } }
                        .contentShape(Rectangle())
                    }.buttonStyle(NumiPressStyle())
                        .accessibilityLabel(date.numiFormatted(.dateTime.month().day()))
                        .accessibilityValue(NumiLocalized.string("flow.items", rows.count))
                        .accessibilityAddTraits(day == date ? .isSelected : [])
                }
            }
        }.foregroundStyle(NumiColor.textPrimary).padding(8).numiCard()
    }

    private func entry(_ row: FinancialCalendar.Entry) -> some View {
        Button {
            if case .recurring(let rule) = row.target { selected = Selection(rule: rule, date: row.day) }
            else { open(row.target) }
        } label: {
            HStack {
                PlanSymbolBadge(iconName: row.state == "flow.done" ? "checkmark.circle" : "calendar", logo: row.logo)
                VStack(alignment: .leading, spacing: 3) {
                    Text(row.name.isEmpty ? NumiLocalized.string("record." + row.type.rawValue) : row.name).font(NumiFont.bodyStrong)
                    Text(row.day.numiFormatted(.dateTime.month().day()) + " · " + NumiLocalized.string(row.state))
                        .font(NumiFont.footnote).foregroundStyle(row.state == "flow.late" ? NumiColor.negativeText : NumiColor.textSecondary)
                }
                Spacer()
                let sign = row.type == .income ? "+" : row.type == .expense ? "−" : "↔"
                Text(row.amount.map { sign + privacy.display($0) } ?? NumiLocalized.string("flow.variable"))
                    .font(NumiFont.bodyStrong).foregroundStyle(row.type == .income ? NumiColor.positiveText : NumiColor.textPrimary)
            }.foregroundStyle(NumiColor.textPrimary).padding(14).numiCard()
        }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("flow.entry." + row.state)
    }
}

private struct RecurringDetail: View {
    let rule: RecurringRule
    let selectedDate: Date?
    let account: Account?
    let actions: FinancialActions
    let currency: String
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.dismiss) private var dismiss
    @State private var price = ""
    @State private var stopping = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            NumiEditorContent {
                Text(rule.name).font(NumiFont.title)
                Text([account?.localizedDisplayName, NumiLocalized.string(rule.income ? "record.income" : "record.expense"),
                      NumiLocalized.string("flow." + rule.weekend.rawValue)].compactMap { $0 }.joined(separator: " · "))
                    .font(NumiFont.bodySmall)
                if let due = selectedDate {
                    let canConfirm = due == rule.due() && due <= Date()
                    Text(due.numiFormatted(.dateTime.year().month().day())).font(NumiFont.bodyStrong)
                    if let amount = rule.amount {
                        Text(privacy.display(amount)).font(NumiFont.title)
                    } else if canConfirm {
                        NumiEntryRow(title: NumiLocalized.string("record.amount"), text: $price, id: "flow.actual", currency: currency)
                    }
                    if let next = rule.due(), next < due {
                        Text(NumiLocalized.string("flow.prior", next.numiFormatted(.dateTime.year().month().day())))
                            .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                    }
                    if canConfirm {
                        let amount = rule.amount ?? PlanPaymentDraft.parse(price, currency: currency)
                        Button(NumiLocalized.string("flow.confirm")) {
                            do { try actions.settle(rule, amount); dismiss() } catch { failed = true }
                        }.buttonStyle(NumiActionStyle()).disabled((amount?.minorUnits ?? 0) <= 0)
                            .accessibilityIdentifier("flow.confirm")
                    }
                }
                if failed { Text(NumiLocalized.string("nm.unavailable")).foregroundStyle(NumiColor.negativeText) }
                Button(NumiLocalized.string("flow.stop")) { stopping = true }.buttonStyle(NumiPressStyle())
                    .frame(minHeight: 44).foregroundStyle(NumiColor.negativeText)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(NumiLocalized.string("common.close")) { dismiss() } }
            }
            .numiPrompt(NumiLocalized.string("flow.stop"), isPresented: $stopping, message: NumiLocalized.string("flow.retain"),
                        confirm: NumiLocalized.string("flow.stop"), destructive: true, action: {
                do { try actions.stop(rule); dismiss() } catch { failed = true }
            })
        }
    }
}
