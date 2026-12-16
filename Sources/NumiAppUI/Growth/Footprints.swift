import SwiftUI
import NumiCore

struct Footprints: View {
    let diary: GrowthDiary
    let model: GrowthCoordinator
    @State private var anchor: Date?
    @State private var annual = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    private var calendar: Calendar { diary.facts.calendar }
    private var today: Date { diary.facts.today }
    private var focus: Date { anchor ?? today }
    private var unit: Calendar.Component { annual ? .year : .month }
    private var interval: DateInterval? { calendar.dateInterval(of: unit, for: focus) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(NumiLocalized.string("grow.goal")).numiSectionHeading()
            NumiTabs(selection: Binding(get: { diary.journal.weeklyGoal }, set: { model.send(.goal($0)) }),
                     values: [3, 5, 7], prefix: "growth.goal.") { NumiLocalized.string("grow.goalDays", $0) }
            Text(NumiLocalized.string("grow.best", diary.current, diary.longest))
                .font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
        }.padding(14).numiCard()
        HStack {
            move(-1)
            Spacer()
            Text(annual ? String(calendar.component(.year, from: focus))
                 : focus.formatted(.dateTime.year().month(.wide).locale(NumiLocalized.currentLocale)))
                .font(NumiFont.bodyStrong)
            Spacer()
            move(1)
        }
        if let interval {
            let dates = diary.days.filter { $0 >= interval.start && $0 < interval.end }
            Text(NumiLocalized.string("grow.total", dates.count)).font(NumiFont.bodyStrong)
            if annual {
                let counts = Dictionary(grouping: dates, by: { calendar.component(.month, from: $0) })
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 10) {
                    ForEach(1...12, id: \.self) { month in
                        if let date = calendar.date(byAdding: .month, value: month - 1, to: interval.start) {
                            Button { anchor = date; annual = false } label: {
                                VStack {
                                    Text(date.formatted(.dateTime.month(.abbreviated).locale(NumiLocalized.currentLocale)))
                                    Text(NumiLocalized.string("grow.goalDays", counts[month]?.count ?? 0)).font(NumiFont.bodySmall)
                                }.frame(maxWidth: .infinity, minHeight: 64).numiCard()
                            }.buttonStyle(NumiPressStyle()).disabled(date > today)
                        }
                    }
                }
            } else { monthGrid(interval.start) }
        }
        Button(NumiLocalized.string(annual ? "grow.month" : "grow.year")) {
            withAnimation(NumiMotion.panel(reduce: reduce)) { annual.toggle() }
            if annual && !diary.days.isEmpty { model.send(.reviewed) }
        }.buttonStyle(NumiActionStyle(primary: false)).accessibilityIdentifier("growth.annual")
    }

    private func move(_ step: Int) -> some View {
        let target = interval.flatMap { calendar.date(byAdding: unit, value: step, to: $0.start) }
        return Button {
            withAnimation(NumiMotion.panel(reduce: reduce)) { anchor = target }
        } label: {
            PicnicIcon(name: step < 0 ? "prev" : "next").frame(width: 44, height: 44)
        }.buttonStyle(NumiPressStyle()).disabled(target == nil || (step > 0 && (target ?? today) > today))
            .accessibilityLabel(NumiLocalized.string(step < 0 ? "grow.prev" : "grow.forward"))
    }

    private func monthGrid(_ start: Date) -> some View {
        let offset = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        let count = calendar.range(of: .day, in: .month, for: start)?.count ?? 0
        let awards = Set(diary.journal.awards.values.map { calendar.startOfDay(for: $0) })
        var labels = calendar
        labels.locale = NumiLocalized.currentLocale
        return VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 10) {
                ForEach(0..<7, id: \.self) { index in
                    Text(labels.veryShortStandaloneWeekdaySymbols[(calendar.firstWeekday - 1 + index) % 7])
                        .font(NumiFont.caption).foregroundStyle(NumiColor.textSecondary)
                }
                ForEach(0..<(offset + count), id: \.self) { index in
                    if index < offset { Color.clear.frame(height: 44) }
                    else if let day = calendar.date(byAdding: .day, value: index - offset, to: start) {
                        let quiet = diary.journal.quietDays.contains(GrowthDay.key(day, calendar: calendar))
                        let state = quiet ? "grow.quietDay" : (diary.days.contains(day) ? "grow.recorded" : "grow.blank")
                        VStack(spacing: 2) {
                            Text(String(index - offset + 1)).font(NumiFont.bodySmall)
                            if diary.days.contains(day) {
                                PicnicIcon(name: quiet ? "flower" : (awards.contains(day) ? "medal" : GrowthArt.stamps[diary.journal.stamp]), size: 22)
                            } else { Color.clear.frame(height: 22) }
                        }.frame(maxWidth: .infinity, minHeight: 48)
                            .background(day == today ? NumiColor.tabMark : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(day.formatted(date: .abbreviated, time: .omitted) + " " + NumiLocalized.string(state))
                    }
                }
            }
            HStack {
                PicnicIcon(name: GrowthArt.stamps[diary.journal.stamp], size: 18)
                Text(NumiLocalized.string("grow.recorded"))
                PicnicIcon(name: "flower", size: 18)
                Text(NumiLocalized.string("grow.quietDay"))
                PicnicIcon(name: "medal", size: 18)
                Text(NumiLocalized.string("grow.medal"))
            }.font(NumiFont.caption)
        }.padding(12).numiCard()
    }
}
