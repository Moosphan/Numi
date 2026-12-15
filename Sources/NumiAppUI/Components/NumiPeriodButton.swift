import NumiCore
import SwiftUI

struct NumiPeriodButton: View {
    enum Direction: String { case previous, next }
    enum Context: String { case home, insights }

    let direction: Direction
    let context: Context
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    @ObservedObject private var theme = NumiThemeController.shared

    var body: some View {
        Button(action: action) {
            PicnicIcon(name: direction == .previous ? "stepLeft" : "stepRight", size: 24)
                .foregroundStyle(enabled ? NumiColor.textPrimary : NumiColor.textTertiary)
                .frame(width: NumiChromeMetrics.toolbarButtonHitSize, height: NumiChromeMetrics.toolbarButtonHitSize)
                .background {
                    if context == .insights { NumiPaper(radius: NumiRadius.rail) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(NumiPressStyle(scale: 0.91))
        .accessibilityLabel(NumiLocalized.string(direction == .previous ? "home.period.previous" : "home.period.next"))
        .accessibilityIdentifier("\(context.rawValue).period.\(direction.rawValue)")
    }
}
