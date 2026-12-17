import SwiftUI
import NumiCore

extension BudgetPeriod {
    var displayTitle: String {
        switch self {
        case .month: NumiLocalized.string("budget.monthly")
        case .week: NumiLocalized.string("budget.weekly")
        case .fortnight: NumiLocalized.string("cycle.fortnight")
        case .trip: NumiLocalized.string("cycle.trip")
        case .holiday: NumiLocalized.string("cycle.holiday")
        }
    }
}

extension DateInterval {
    var budgetDates: String {
        let last = end.addingTimeInterval(-1)
        if !Calendar.current.isDate(start, equalTo: last, toGranularity: .year) {
            return start.numiFormatted(.dateTime.year().month().day()) + " – " + last.numiFormatted(.dateTime.year().month().day())
        }
        return start.numiFormatted(.dateTime.month().day()) + " – " + last.numiFormatted(.dateTime.month().day())
    }
}

struct BudgetScheduleDraft {
    var day: Int
    var anchor: Date
    var end: Date
    var name: String
    var tag: String
    var overspend: Bool
    var customWeek: Bool

    init(_ value: BudgetCycle = .init()) {
        day = value.startDay
        anchor = value.anchor ?? Calendar.current.startOfDay(for: Date())
        end = value.end ?? Calendar.current.date(byAdding: .day, value: 6, to: anchor) ?? anchor
        name = value.name
        tag = value.tag ?? ""
        overspend = value.includeOverspend
        customWeek = value.anchor != nil
    }

    var projectTag: String? {
        let input = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { return nil }
        let tags = RecordTags.parse(input)
        // Preserve malformed input so it fails validation instead of broadening the scope.
        return tags.count == 1 ? tags[0] : input
    }

    func value(period: BudgetPeriod, carry: Bool) -> BudgetCycle {
        if period.isProject {
            return BudgetCycle(anchor: anchor, end: end, name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                               tag: projectTag)
        }
        let anchored = period == .fortnight || (period == .week && customWeek)
        return BudgetCycle(startDay: period == .month ? day : 1, anchor: anchored ? anchor : nil,
                           includeOverspend: carry && overspend)
    }
}

struct BudgetCycleFields: View {
    @Binding var period: BudgetPeriod
    @Binding var schedule: BudgetScheduleDraft
    let advanced: Bool
    let suggestions: [String]
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        NumiFormGroup(heading: NumiLocalized.string("cycle.title")) {
            if advanced {
                NumiMenuRow(title: NumiLocalized.string("cycle.kind"), icon: "chart.bar", selection: $period,
                            values: [.month, .week, .fortnight, .trip, .holiday], id: "budget.period") { $0.displayTitle }
                Divider()
            } else if period != .month {
                NumiTabs(selection: $period, values: [.week, .fortnight], prefix: "cycle.") { $0.displayTitle }
                    .padding(.vertical, 6)
            }
            if period.isProject {
                project
            } else {
                recurring
            }
        }
        .onChange(of: schedule.anchor) {
            if schedule.end < schedule.anchor { schedule.end = schedule.anchor }
        }
        .animation(NumiMotion.panel(reduce: reduce), value: period)
        .animation(NumiMotion.panel(reduce: reduce), value: schedule.customWeek)
    }

    @ViewBuilder private var recurring: some View {
        if period == .month {
            NumiMenuRow(title: NumiLocalized.string("cycle.payday"), icon: "calendar", selection: $schedule.day,
                        values: Array(1...31), id: "budget.payday") { NumiLocalized.string("cycle.day", $0) }
        } else {
            if period == .week {
                Toggle(NumiLocalized.string("cycle.custom"), isOn: $schedule.customWeek)
                    .frame(minHeight: 48).accessibilityIdentifier("cycle.custom")
            }
            if period == .fortnight || schedule.customWeek {
                NumiDayRow(title: NumiLocalized.string("cycle.anchor"), date: $schedule.anchor)
                    .accessibilityIdentifier("cycle.anchor")
            }
        }
        let cycle = schedule.value(period: period, carry: false)
        var calendar: Calendar {
            var value = Calendar(identifier: .gregorian)
            value.firstWeekday = 2
            return value
        }
        if let dates = try? cycle.window(for: period, at: Date(), calendar: calendar).current {
            HStack {
                Text(NumiLocalized.string("cycle.current"))
                Spacer()
                Text(dates.budgetDates).accessibilityIdentifier("budget.range")
            }
            .font(NumiFont.bodySmall).foregroundStyle(NumiColor.accentDeep).padding(.bottom, 8)
        }
        if period == .month && schedule.day > 28 {
            note("cycle.short")
        }
    }

    @ViewBuilder private var project: some View {
        NumiEntryRow(title: NumiLocalized.string("cycle.name"), text: $schedule.name, id: "budget.name")
        Divider()
        NumiDayRow(title: NumiLocalized.string("search.filter.from"), date: $schedule.anchor)
        Divider()
        NumiDayRow(title: NumiLocalized.string("search.filter.to"), date: $schedule.end, earliest: schedule.anchor)
        Divider()
        NumiEntryRow(title: NumiLocalized.string("cycle.tag"), text: $schedule.tag, id: "budget.tag")
        if !suggestions.isEmpty {
            TagChoices(choices: suggestions, selected: Binding(
                get: { schedule.projectTag.map { [$0] } ?? [] }, set: { schedule.tag = $0.last ?? "" }))
        }
        if let tag = schedule.projectTag, !RecordTags.valid([tag]) {
            Text(NumiLocalized.string("cycle.invalidTag")).font(NumiFont.footnote)
                .foregroundStyle(NumiColor.negativeText).accessibilityIdentifier("cycle.invalidTag")
        } else {
            note("cycle.projectHint")
        }
    }

    private func note(_ key: String) -> some View {
        Text(NumiLocalized.string(key)).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 8)
    }
}
