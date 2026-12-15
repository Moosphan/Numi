import SwiftUI
import NumiCore

struct InsightsDay: Hashable {
    let date: Date
    let mode: InsightsTrendMode
}

struct InsightsTrendView: View {
    let points: [CashflowTrendPoint]
    let calendar: Calendar
    let onSelect: (InsightsDay) -> Void
    @State private var mode: InsightsTrendMode = .both
    @State private var page = 0
    @State private var selected: Date?
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let pageSize = 31
    private var visible: [CashflowTrendPoint] {
        Array(points.dropFirst(page * pageSize).prefix(pageSize))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            HStack {
                Text(NumiLocalized.string("insight.trend.title"))
                    .font(NumiFont.bodyStrong)
                Spacer()
                if points.count > pageSize {
                    pageButton(-1)
                    Text("\(page + 1) / \((points.count + pageSize - 1) / pageSize)")
                        .font(NumiFont.caption)
                    pageButton(1)
                }
            }
            NumiTabs(selection: $mode, values: InsightsTrendMode.allCases, prefix: "insights.trend.") { $0.title }
            let days = visible
            if let point = days.first(where: { $0.date == selected }) ?? days.last {
                readout(point)
                plot(days, maximum: mode.maximum(days), current: point)
                Text(NumiLocalized.string("insight.trend.hint"))
                    .font(NumiFont.footnote)
                    .foregroundStyle(NumiColor.textSecondary)
            }
        }
        .foregroundStyle(NumiColor.textPrimary)
        .padding(NumiSpacing.s4)
        .background(NumiPaper(radius: 16))
        .onChange(of: points.first?.date) { _, _ in page = 0; selected = nil }
        .onChange(of: points.count) { _, _ in page = 0; selected = nil }
    }

    private func pageButton(_ step: Int) -> some View {
        Button { page += step; selected = nil } label: {
            PicnicIcon(name: "right", size: 15)
                .rotationEffect(.degrees(step < 0 ? 180 : 0))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityLabel(NumiLocalized.string(step < 0 ? "home.period.previous" : "home.period.next"))
        .disabled(page + step < 0 || (page + step) * pageSize >= points.count)
    }

    private func readout(_ point: CashflowTrendPoint) -> some View {
        Button { onSelect(InsightsDay(date: point.date, mode: mode)) } label: {
            HStack(spacing: 6) {
                Text(point.date.numiFormatted(.dateTime.month().day()))
                Spacer(minLength: 0)
                if mode != .income {
                    Text(privacy.display(point.expense, prefix: "−")).foregroundStyle(NumiColor.expenseText)
                }
                if mode != .expense {
                    Text(privacy.display(point.income, prefix: "+")).foregroundStyle(NumiColor.incomeText)
                }
                PicnicIcon(name: "right", size: 13)
            }
            .font(NumiFont.bodyStrong).lineLimit(1).minimumScaleFactor(0.62)
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityIdentifier("insights.trend.readout")
    }

    private func spokenValue(_ point: CashflowTrendPoint) -> String {
        var parts = [point.date.numiFormatted(.dateTime.year().month().day())]
        if mode != .income { parts.append(NumiLocalized.string("insight.expense") + " " + privacy.display(point.expense)) }
        if mode != .expense { parts.append(NumiLocalized.string("insight.income") + " " + privacy.display(point.income)) }
        return parts.joined(separator: ", ")
    }

    private func plot(_ days: [CashflowTrendPoint], maximum: Int64, current: CashflowTrendPoint) -> some View {
        GeometryReader { geometry in
            let width = geometry.size.width / CGFloat(days.count)
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(days) { point in
                    let day = calendar.component(.day, from: point.date)
                    VStack(spacing: 4) {
                        HStack(alignment: .bottom, spacing: width > 15 ? 2 : 0) {
                            if mode != .income { bar(point.expense, maximum, NumiColor.expenseText) }
                            if mode != .expense { bar(point.income, maximum, NumiColor.incomeText) }
                        }
                        .frame(maxWidth: min(width * 0.84, 36), minHeight: 86, alignment: .bottom)
                        Rectangle().fill(NumiColor.textTertiary.opacity(0.4)).frame(height: 1)
                        Color.clear.frame(height: 16).overlay {
                            if width > 26 || day == 1 || (day < 30 && day.isMultiple(of: 5)) {
                                Text(String(day)).font(NumiFont.caption).fixedSize()
                            }
                        }
                    }
                    .frame(width: width)
                    .background(NumiColor.accentDeep.opacity(point.date == current.date ? 0.15 : 0),
                                in: NumiPaperShape(radius: 5))
                }
            }
            .contentShape(Rectangle())
            .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                let day = days[index(tap.location.x, width, days.count)]
                selected = day.date
                onSelect(InsightsDay(date: day.date, mode: mode))
            })
            .simultaneousGesture(DragGesture(minimumDistance: 15).onChanged { value in
                if abs(value.translation.width) > abs(value.translation.height) {
                    selected = days[index(value.location.x, width, days.count)].date
                }
            })
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.3).sequenced(before: DragGesture(minimumDistance: 0))
                .onChanged { value in
                    if case .second(true, let drag?) = value {
                        selected = days[index(drag.location.x, width, days.count)].date
                    }
                })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(NumiLocalized.string("insight.trend.title"))
            .accessibilityValue(spokenValue(current))
            .accessibilityAction { onSelect(InsightsDay(date: current.date, mode: mode)) }
            .accessibilityIdentifier("insights.trend.plot")
            .accessibilityAdjustableAction { direction in
                let currentIndex = days.firstIndex(of: current) ?? days.count - 1
                selected = days[min(days.count - 1, max(0, currentIndex + (direction == .increment ? 1 : -1)))].date
            }
        }
        .frame(height: 111)
    }

    private func index(_ x: CGFloat, _ width: CGFloat, _ count: Int) -> Int {
        min(count - 1, max(0, Int(x / max(1, width))))
    }

    private func bar(_ amount: Money, _ maximum: Int64, _ color: Color) -> some View {
        NumiPaperShape(radius: 4)
            .fill(color)
            .frame(height: amount.minorUnits == 0 ? 0 : max(3, 86 * CGFloat(amount.minorUnits) / CGFloat(maximum)))
            .animation(NumiMotion.feedback(reduce: reduceMotion), value: maximum)
    }
}

struct InsightsLocalSummary: View {
    let points: [CashflowTrendPoint]
    @Environment(\.privacyAmountDisplayPolicy) private var privacy

    var body: some View {
        HStack {
            PicnicIcon(name: "pen", size: 26)
            if let peak = points.max(by: { $0.expense.minorUnits < $1.expense.minorUnits }), peak.expense.minorUnits > 0 {
                Text(NumiLocalized.string("insight.summary.peak", points.filter { $0.expense.minorUnits > 0 }.count,
                                          peak.date.numiFormatted(.dateTime.month().day()), privacy.display(peak.expense)))
            } else {
                Text(NumiLocalized.string("insight.summary.none"))
            }
        }
        .foregroundStyle(NumiColor.textPrimary)
        .font(NumiFont.bodySmall)
        .accessibilityIdentifier("insights.localSummary")
    }
}

struct InsightsHeatmap: View {
    let points: [CashflowTrendPoint]
    let calendar: Calendar
    let onSelect: (InsightsDay) -> Void
    @Environment(\.privacyAmountDisplayPolicy) private var privacy

    var body: some View {
        if let start = points.first?.date, let days = calendar.range(of: .day, in: .month, for: start) {
            let offset = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
            let maximum = InsightsTrendMode.expense.maximum(points)
            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    Text(NumiLocalized.string("insight.heatmap.title")).font(NumiFont.bodyStrong)
                    Spacer()
                    Text(NumiLocalized.string("insight.heatmap.low"))
                    ForEach(1...4, id: \.self) { level in
                        tile(Double(level) / 4).frame(width: 14, height: 14)
                    }
                    Text(NumiLocalized.string("insight.heatmap.high"))
                }
                .font(NumiFont.footnote)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                    ForEach(0..<7, id: \.self) { i in
                        Text(calendar.veryShortStandaloneWeekdaySymbols[(calendar.firstWeekday - 1 + i) % 7])
                            .font(NumiFont.footnote)
                    }
                    ForEach(0..<offset, id: \.self) { _ in Color.clear }
                    ForEach(days, id: \.self) { day in
                        if points.indices.contains(day - 1) {
                            let point = points[day - 1]
                            Button { onSelect(InsightsDay(date: point.date, mode: .expense)) } label: {
                                Text(String(day))
                                    .frame(maxWidth: .infinity, minHeight: 38)
                                    .background(tile(Double(point.expense.minorUnits) / Double(maximum)))
                            }
                            .buttonStyle(NumiPressStyle())
                            .accessibilityLabel(point.date.numiFormatted(.dateTime.month().day()))
                            .accessibilityValue(privacy.display(point.expense))
                            .accessibilityIdentifier("insights.heatmap.day.\(day)")
                        } else {
                            Text(String(day)).foregroundStyle(NumiColor.textTertiary)
                        }
                    }
                }
                .font(NumiFont.bodySmall)
            }
            .foregroundStyle(NumiColor.textPrimary)
            .padding(NumiSpacing.s4).background(NumiPaper(radius: 16))
        }
    }

    private func tile(_ ratio: Double) -> some View {
        NumiPaperShape(radius: 7)
            .fill(ratio == 0 ? NumiColor.surfaceCardSubtle : NumiColor.expenseText.opacity(0.1 + sqrt(ratio) * 0.42))
    }
}

struct InsightsDayDetail: View {
    let date: Date
    let transactions: [NumiCore.Transaction]
    let categories: [NumiCore.Category]

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 6) {
                if transactions.isEmpty {
                    Text(NumiLocalized.string("insight.no.transactions"))
                        .font(NumiFont.body).foregroundStyle(NumiColor.textSecondary)
                }
                ForEach(transactions) { tx in
                    InsightsTransactionRow(
                        tx: tx,
                        categoryName: RuntimeLocalizedDisplay.categoryName(for: tx, categories: categories),
                        iconName: RuntimeLocalizedDisplay.categoryIconName(for: tx, categories: categories)
                    )
                    .background(NumiPaper(radius: 14))
                }
            }
            .padding(NumiSpacing.s5)
            .padding(.bottom, 120)
        }
        .background(NumiColor.surfacePage)
        .navigationTitle(date.numiFormatted(.dateTime.year().month().day()))
        .modifier(LargeTitleNavigationChrome())
        .accessibilityIdentifier("scroll.insightsDayDetail")
    }
}
