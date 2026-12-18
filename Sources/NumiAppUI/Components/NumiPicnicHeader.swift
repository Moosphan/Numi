import SwiftUI
import NumiCore

enum PicnicScene: Int {
    case ledger, analysis, savings, rest
}

/// Keep the text in its own column so long currencies never underlap the illustration.
struct NumiPicnicHeader<Content: View>: View {
    let scene: PicnicScene
    var reservesFullWidth = false
    var isHome = false
    var compact = false
    @ViewBuilder let content: () -> Content
    @ObservedObject private var theme = NumiThemeController.shared
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.growth) private var growth
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @AppStorage(NumiCompanion.enabledKey) private var enabled = true
    @State private var entered = false

    private var showsArt: Bool { !reservesFullWidth && !typeSize.isAccessibilitySize }

    static func skyIcon(hour: Int, dark: Bool) -> String {
        if dark || hour < 6 || hour >= 19 { return "moon" }
        return hour < 12 ? "sun" : "cloud"
    }

    var body: some View {
        let artWidth: CGFloat = compact ? 112 : 124
        HStack(alignment: .center, spacing: 0) {
            content()
                .padding(.leading, 16).padding(.trailing, showsArt ? 6 : 16)
                .padding(.top, scene == .ledger ? 6 : 12).padding(.bottom, scene == .ledger ? 28 : 35)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
            if showsArt {
                Color.clear.frame(width: artWidth, height: compact ? 100 : 120)
            }
        }
        .frame(maxWidth: .infinity, minHeight: compact ? 103 : (scene == .ledger ? 123 : 137), alignment: .leading)
        .background(alignment: .bottom) {
            PicnicArt.image("meadow").resizable().frame(height: 81)
                .opacity(theme.colorScheme == .dark ? 0.55 : 1)
                .offset(y: compact ? 22 : 13)
        }
        .background(NumiColor.sky)
        .overlay(alignment: .bottomTrailing) {
            if showsArt {
                Group {
                    if isHome, scene == .ledger, enabled, let diary = growth?.diary {
                        TimelineView(.everyMinute) { context in
                            GrowthPortrait(mood: diary.mood(at: context.date, hidden: privacy.isHidden))
                        }
                    } else {
                        PicnicArt.image("scene\(scene.rawValue)").resizable().scaledToFit()
                    }
                }
                    .frame(width: artWidth).padding(.trailing, compact ? 8 : 0).padding(.bottom, 7)
                    .scaleEffect(entered || reduce ? 1 : 0.9, anchor: .bottom)
                    .rotationEffect(.degrees(entered || reduce ? 0 : -5))
                    .animation(NumiMotion.feedback(reduce: reduce), value: entered)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topTrailing) {
            if showsArt {
                TimelineView(.everyMinute) { context in
                    let hour = Calendar.current.component(.hour, from: context.date)
                    PicnicIcon(name: Self.skyIcon(hour: hour, dark: theme.colorScheme == .dark), size: 24)
                }
                .padding(8)
                .padding(.trailing, compact ? 98 : 0)
                .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if scene == .ledger && showsArt && isHome { GrowthHeroButton().padding(6) }
        }
        .clipShape(NumiPaperShape(radius: 21))
        .onAppear { entered = true }
    }
}

struct NumiCashflowHeader<Period: View>: View {
    let summary: TransactionSummary
    let analysis: Bool
    let amountsUnavailable: Bool
    let period: Period

    init(summary: TransactionSummary, analysis: Bool, amountsUnavailable: Bool = false,
         @ViewBuilder period: () -> Period = { EmptyView() }) {
        self.summary = summary
        self.analysis = analysis
        self.amountsUnavailable = amountsUnavailable
        self.period = period()
    }

    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @AppStorage("app.privacy.hideAmounts") private var hidden = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @ObservedObject private var theme = NumiThemeController.shared
    private var prefix: String { analysis ? "insights" : "home" }

    var body: some View {
        let expense = privacy.display(summary.expense)
        let income = privacy.display(summary.income)
        let balance = privacy.display(summary.balance)
        let longMetrics = max(income.count, balance.count) > (analysis ? 12 : 16)
        let layout = longMetrics
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        VStack(spacing: 12) {
            NumiPicnicHeader(scene: analysis ? .analysis : .ledger, reservesFullWidth: expense.count > 14, isHome: !analysis) {
                VStack(alignment: .leading, spacing: 0) {
                    period
                    HStack(spacing: 3) {
                        Text(NumiLocalized.string(analysis ? "insight.expense" : "record.expense"))
                            .font(NumiFont.body.weight(.semibold))
                        Button { hidden.toggle() } label: {
                            PicnicIcon(name: hidden ? "hidden" : "eye", size: 21)
                                .frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(NumiPressStyle())
                        .accessibilityLabel(NumiLocalized.string("setting.hide.amounts"))
                        .accessibilityAddTraits(hidden ? .isSelected : [])
                        .accessibilityIdentifier(prefix + ".hideAmounts")
                    }
                    value(expense, "expense", large: true)
                }
            }
            layout {
                metric(analysis ? "insight.income" : "record.income", income, "income")
                Divider()
                metric("insight.balance", balance, "balance")
                if analysis {
                    Divider()
                    metric("insight.record.count", String(summary.recordCount), "recordCount")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 5)
        }
        .foregroundStyle(NumiColor.textPrimary)
    }

    private func metric(_ title: String, _ amount: String, _ key: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(NumiLocalized.string(title)).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
            value(amount, key)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func value(_ amount: String, _ key: String, large: Bool = false) -> some View {
        Text(amountsUnavailable && key != "recordCount" && !privacy.isHidden ? "—" : amount)
            .font(NumiFont.rounded(size: large ? 35 : 18, weight: .bold).monospacedDigit())
            .lineLimit(1).minimumScaleFactor(amount.count > 14 ? 0.28 : 0.42)
            .contentTransition(.numericText())
            .animation(privacy.isHidden || reduce ? nil : .easeOut(duration: 0.24), value: amount)
            .accessibilityIdentifier("summary.\(prefix).\(key).value")
    }
}

struct NumiBudgetTrack: View {
    let progress: CGFloat
    let color: Color
    var showMarker = true
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width * min(max(progress, 0), 1)
            ZStack(alignment: .leading) {
                NumiPaper(fill: NumiColor.surfaceCardSubtle, radius: 5)
                NumiPaperShape(radius: 5).fill(color).frame(width: width)
            }
            .frame(height: proxy.size.height)
            .overlay(alignment: .leading) {
                if showMarker {
                    PicnicIcon(name: "sticker4", size: 26)
                        .offset(x: min(max(0, width - 13), max(proxy.size.width - 26, 0)), y: -3)
                }
            }
            .animation(NumiMotion.feedback(reduce: reduce), value: progress)
        }
        .frame(height: showMarker ? 14 : 9)
        .padding(.vertical, showMarker ? 8 : 0)
        .accessibilityHidden(true)
    }
}
