import SwiftUI
import NumiCore

public struct NumiRecordRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.privacyAmountDisplayPolicy) private var privacyAmountDisplayPolicy
    public enum Style {
        case card
        case grouped
    }

    private let transaction: NumiCore.Transaction
    private let categoryName: String
    private let iconName: String
    private let subtitle: String?
    private let style: Style
    private let accessibilityIdentifier: String
    private let amountAccessibilityIdentifier: String

    public init(
        transaction: NumiCore.Transaction,
        categoryName: String,
        iconName: String,
        subtitle: String? = nil,
        style: Style = .card,
        accessibilityIdentifier: String? = nil,
        amountAccessibilityIdentifier: String? = nil
    ) {
        self.transaction = transaction
        self.categoryName = categoryName
        self.iconName = iconName
        self.subtitle = subtitle
        self.style = style
        self.accessibilityIdentifier = accessibilityIdentifier ?? "record.\(transaction.id.uuidString)"
        self.amountAccessibilityIdentifier = amountAccessibilityIdentifier ?? "record.amount.\(transaction.id.uuidString)"
    }

    public var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: NumiSpacing.s3))
        return layout {
            CategoryIconView(iconName: iconName, size: style == .grouped ? NumiGroupedListMetrics.groupedIconFrame : 36)

            VStack(alignment: .leading, spacing: NumiSpacing.s1) {
                Text(categoryName)
                    .font(NumiFont.bodyStrong)
                    .foregroundStyle(NumiColor.textPrimary)
                if let secondaryText {
                    Text(transaction.type == .transfer ? secondaryText.replacingOccurrences(of: " -> ", with: " → ") : secondaryText)
                        .font(NumiFont.footnote)
                        .foregroundStyle(NumiColor.textSecondary)
                        .lineLimit(2)
                }
            }

            if !typeSize.isAccessibilitySize { Spacer(minLength: 2) }

            Text(amountText)
                .font(NumiFont.bodyStrong.monospacedDigit())
                .foregroundStyle(amountColor)
                .lineLimit(1)
                .minimumScaleFactor(0.56)
                .layoutPriority(1)
                .accessibilityIdentifier(amountAccessibilityIdentifier)
        }
        .padding(.horizontal, style == .grouped ? NumiGroupedListMetrics.rowHorizontalPadding : 14)
        .padding(.vertical, style == .grouped ? 8 : 12)
        .frame(minHeight: style == .grouped ? 66 : nil)
        .background(rowBackground)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary)
        .accessibilityIdentifier(accessibilityIdentifier)
    }

    @ViewBuilder
    private var rowBackground: some View {
        if style.usesOwnBackground {
            if style == .card {
                NumiColor.surfaceCard
                    .clipShape(RoundedRectangle(cornerRadius: NumiRadius.xl, style: .continuous))
            } else {
                NumiColor.surfaceCard
            }
        } else {
            Color.clear
        }
    }

    private var amountText: String {
        switch transaction.type {
        case .expense:
            return privacyAmountDisplayPolicy.display(transaction.amount, prefix: "-")
        case .income:
            return privacyAmountDisplayPolicy.display(transaction.amount, prefix: "+")
        case .transfer:
            return privacyAmountDisplayPolicy.display(transaction.amount)
        }
    }

    private var secondaryText: String? {
        let timeText = transaction.occurredAt.numiTimeText()
        if let subtitle, !subtitle.isEmpty {
            if transaction.note.isEmpty {
                return "\(timeText) · \(subtitle)"
            }
            return "\(timeText) · \(subtitle) · \(transaction.note)"
        }
        return transaction.note.isEmpty ? timeText : "\(timeText) · \(transaction.note)"
    }

    private var amountColor: Color {
        switch transaction.type {
        case .expense:
            return NumiColor.textPrimary
        case .income:
            return NumiColor.incomeText
        case .transfer:
            return NumiColor.textSecondary
        }
    }

    private var accessibilitySummary: String {
        if let secondaryText, !secondaryText.isEmpty {
            return "\(categoryName)，\(secondaryText)，\(amountText)"
        }
        return "\(categoryName)，\(amountText)"
    }

}

extension NumiRecordRow.Style {
    var usesOwnBackground: Bool {
        switch self {
        case .card, .grouped:
            return true
        }
    }
}
