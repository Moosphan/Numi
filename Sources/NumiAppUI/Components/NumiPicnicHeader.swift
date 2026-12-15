import SwiftUI
import NumiCore

enum PicnicScene: Int {
    case ledger, analysis, savings, rest
}

/// Keep the text in its own column so long currencies never underlap the illustration.
struct NumiPicnicHeader<Content: View>: View {
    let scene: PicnicScene
    @ViewBuilder let content: () -> Content
    @ObservedObject private var theme = NumiThemeController.shared
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var entered = false

    static func skyIcon(hour: Int, dark: Bool) -> String {
        if dark || hour < 6 || hour >= 19 { return "moon" }
        return hour < 12 ? "sun" : "cloud"
    }

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            content()
                .padding(.leading, 16).padding(.trailing, typeSize.isAccessibilitySize ? 16 : 6)
                .padding(.top, scene == .ledger ? 6 : 12).padding(.bottom, scene == .ledger ? 28 : 35)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
            if !typeSize.isAccessibilitySize {
                Color.clear.frame(width: 124, height: 120)
            }
        }
        .frame(maxWidth: .infinity, minHeight: scene == .ledger ? 123 : 137, alignment: .leading)
        .background(alignment: .bottom) {
            PicnicArt.image("meadow").resizable().frame(height: 81)
                .opacity(theme.colorScheme == .dark ? 0.55 : 1)
                .offset(y: 13)
        }
        .background(NumiColor.sky)
        .overlay(alignment: .bottomTrailing) {
            if !typeSize.isAccessibilitySize {
                PicnicArt.image("scene\(scene.rawValue)").resizable().scaledToFit()
                    .frame(width: 124).padding(.bottom, 7)
                    .scaleEffect(entered || reduce ? 1 : 0.9, anchor: .bottom)
                    .rotationEffect(.degrees(entered || reduce ? 0 : -5))
                    .animation(NumiMotion.feedback(reduce: reduce), value: entered)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topTrailing) {
            if !typeSize.isAccessibilitySize {
                TimelineView(.periodic(from: .now, by: 3600)) { context in
                    let hour = Calendar.current.component(.hour, from: context.date)
                    PicnicIcon(name: Self.skyIcon(hour: hour, dark: theme.colorScheme == .dark), size: 24)
                }
                .padding(8)
                .allowsHitTesting(false)
            }
        }
        .clipShape(NumiPaperShape(radius: 21))
        .onAppear { entered = true }
    }
}

struct NumiCashflowHeader: View {
    let summary: TransactionSummary
    let analysis: Bool
    var amountsUnavailable = false
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @AppStorage("app.privacy.hideAmounts") private var hidden = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @ObservedObject private var theme = NumiThemeController.shared
    private var prefix: String { analysis ? "insights" : "home" }

    var body: some View {
        VStack(spacing: 12) {
            NumiPicnicHeader(scene: analysis ? .analysis : .ledger) {
                VStack(alignment: .leading, spacing: 0) {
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
                    value(privacy.display(summary.expense), "expense", large: true)
                }
            }
            HStack(spacing: 8) {
                metric(analysis ? "insight.income" : "record.income", privacy.display(summary.income), "income")
                Divider()
                metric("insight.balance", privacy.display(summary.balance), "balance")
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
            .lineLimit(1).minimumScaleFactor(0.42)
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
