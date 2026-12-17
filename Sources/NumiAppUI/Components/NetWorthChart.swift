import SwiftUI
import NumiCore

struct NetWorthChart: View {
    let history: NetWorthHistory?
    private enum Scale: String, CaseIterable { case daily, monthly }
    @State private var scale = Scale.daily
    @State private var selected: Date?
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var points: [NetWorthHistory.Point] {
        (scale == .daily ? history?.daily : history?.monthly) ?? []
    }
    private func label(_ date: Date) -> String {
        date.numiFormatted(.dateTime.year().month().day())
    }
    private func hint(_ key: String) -> some View {
        Text(NumiLocalized.string("review." + key)).font(NumiFont.footnote)
            .foregroundStyle(NumiColor.textSecondary).fixedSize(horizontal: false, vertical: true)
    }
    var body: some View {
        if let history, history.accountCount > 0, !points.isEmpty {
            let values = points
            let index = values.firstIndex { $0.date == selected } ?? values.count - 1
            let current = values[index]
            let amount = current.net?.formatted() ?? "—"
            VStack(alignment: .leading, spacing: 12) {
                NumiTabs(selection: $scale, values: Scale.allCases, prefix: "worth.") {
                    NumiLocalized.string("review." + $0.rawValue)
                }
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(label(current.date)).font(NumiFont.bodySmall)
                        Text(amount).font(NumiFont.amount).minimumScaleFactor(0.5).lineLimit(1)
                            .accessibilityIdentifier("worth.value")
                        if index > 0, let prior = values[index - 1].net, let net = current.net,
                           let delta = try? net.subtracting(prior) {
                            Text(NumiLocalized.string(scale == .daily ? "review.dayDelta" : "review.monthDelta",
                                                      (delta.minorUnits > 0 ? "+" : "") + delta.formatted()))
                                .font(NumiFont.bodySmall).foregroundStyle(NumiColor.accentDeep)
                        } else { hint("noComparison") }
                    }
                    Spacer()
                    NumiCompanion(.report, size: 62)
                }
                plot(values, index: index)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(NumiLocalized.string("review.assets"))
                    .accessibilityValue(label(current.date) + " " + amount)
                    .accessibilityAdjustableAction { direction in
                        selected = values[min(values.count - 1, max(0, index + (direction == .increment ? 1 : -1)))].date
                    }.accessibilityIdentifier("worth.plot")
                HStack {
                    Text(label(values[0].date))
                    Spacer()
                    Text(label(values[values.count - 1].date))
                }.font(NumiFont.caption).foregroundStyle(NumiColor.textSecondary)
                hint("scrub")
            }.padding(14).numiCard()
            .onChange(of: scale) { selected = nil }
            .animation(NumiMotion.panel(reduce: reduce), value: scale)
            if history.missingValue { hint("missing") }
            if values.contains(where: { $0.net == nil }) { hint("gaps") }
            Text(NumiLocalized.string("review.basis")).numiSectionHeading()
            hint("assetHint")
        } else { hint(history == nil ? "missing" : "noAccounts") }
    }

    private func plot(_ values: [NetWorthHistory.Point], index: Int) -> some View {
        GeometryReader { geometry in
            let step = max(1, (geometry.size.width - 16) / CGFloat(values.count - 1))
            Canvas { context, size in
                let amounts = values.compactMap { $0.net?.minorUnits }
                let low = amounts.min() ?? 0, high = amounts.max() ?? 0
                func x(_ i: Int) -> CGFloat { 8 + step * CGFloat(i) }
                func y(_ value: Int64) -> CGFloat {
                    guard high != low else { return size.height / 2 }
                    let ratio = NSDecimalNumber(decimal: (Decimal(high) - Decimal(value)) / (Decimal(high) - Decimal(low))).doubleValue
                    return 12 + (size.height - 24) * CGFloat(ratio)
                }
                for position in [12, size.height / 2, size.height - 12] {
                    var rule = Path()
                    rule.move(to: .init(x: 0, y: position))
                    rule.addLine(to: .init(x: size.width, y: position))
                    context.stroke(rule, with: .color(NumiColor.separator), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
                var marker = Path()
                marker.move(to: .init(x: x(index), y: 0))
                marker.addLine(to: .init(x: x(index), y: size.height))
                context.stroke(marker, with: .color(NumiColor.textTertiary), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                var line = Path()
                var connected = false
                for i in values.indices {
                    guard let value = values[i].net else { connected = false; continue }
                    let point = CGPoint(x: x(i), y: y(value.minorUnits))
                    if connected { line.addLine(to: point) } else { line.move(to: point) }
                    connected = true
                }
                context.stroke(line, with: .color(NumiColor.accentDeep), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                for i in values.indices {
                    guard let value = values[i].net else { continue }
                    let radius: CGFloat = i == index ? 6 : 2.5
                    let dot = Path(ellipseIn: CGRect(x: x(i) - radius, y: y(value.minorUnits) - radius, width: 2 * radius, height: 2 * radius))
                    context.fill(dot, with: .color(i == index ? NumiColor.passGold : NumiColor.accentDeep))
                    if i == index { context.stroke(dot, with: .color(NumiColor.textPrimary), lineWidth: 2) }
                }
            }
            .contentShape(Rectangle())
            .simultaneousGesture(SpatialTapGesture().onEnded { tap in select(tap.location.x, step, values) })
            .simultaneousGesture(DragGesture(minimumDistance: 8).onChanged { drag in
                if abs(drag.translation.width) > abs(drag.translation.height) { select(drag.location.x, step, values) }
            })
        }.frame(height: 154)
    }

    private func select(_ x: CGFloat, _ step: CGFloat, _ values: [NetWorthHistory.Point]) {
        selected = values[min(values.count - 1, max(0, Int(((x - 8) / step).rounded())))].date
    }
}
