import SwiftUI
import NumiCore

struct BudgetGuidance: View {
    let outlook: BudgetOutlook
    let nearLimit: Bool
    var flexible: MonthlyAllowance? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(NumiLocalized.string("pace.left", outlook.daysRemaining))
                Spacer()
                Text(NumiLocalized.string("pace.time", NumiLocalized.percent(outlook.timeProgress)))
            }
            .font(NumiFont.footnote)
            .foregroundStyle(NumiColor.textSecondary)
            if let suggestion = flexible == nil ? outlook.status.dailySuggestion : flexible?.daily {
                Text(NumiLocalized.string("pace.allowance", suggestion.formatted()))
                    .font(NumiFont.bodyStrong)
                    .accessibilityIdentifier("budget.allowance")
            }
            if let projected = outlook.projectedBalance {
                Text(NumiLocalized.string("pace.estimate", projected.formatted()))
                    .font(NumiFont.footnote)
                    .foregroundStyle(projected.minorUnits < 0 ? NumiColor.negativeText : NumiColor.textSecondary)
            }
            if nearLimit && !outlook.status.isOverBudget {
                HStack {
                    NumiCompanion(.budget, size: 40)
                    Text(NumiLocalized.string("pace.warning"))
                        .font(NumiFont.footnote).foregroundStyle(NumiColor.accentDeep)
                }
            }
        }
        .padding(12)
        .background(NumiPaper(fill: NumiColor.surfaceCardSubtle, radius: NumiRadius.field))
    }
}
