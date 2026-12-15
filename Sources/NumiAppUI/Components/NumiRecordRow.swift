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
    private let showsDate: Bool
    private let style: Style
    private let accessibilityIdentifier: String
    private let amountAccessibilityIdentifier: String

    public init(
        transaction: NumiCore.Transaction,
        categoryName: String,
        iconName: String,
        subtitle: String? = nil,
        style: Style = .card,
        showsDate: Bool = false,
        accessibilityIdentifier: String? = nil,
        amountAccessibilityIdentifier: String? = nil
    ) {
        self.transaction = transaction
        self.categoryName = categoryName
        self.iconName = iconName
        self.subtitle = subtitle
        self.style = style
        self.showsDate = showsDate
        self.accessibilityIdentifier = accessibilityIdentifier ?? "record.\(transaction.id.uuidString)"
        self.amountAccessibilityIdentifier = amountAccessibilityIdentifier ?? "record.amount.\(transaction.id.uuidString)"
    }

    public var body: some View {
        let amount = amountText
        let secondaryText = self.secondaryText
        let stacked = typeSize.isAccessibilitySize || amount.count > 16
        let layout = stacked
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
                        .lineLimit(showsDate ? 3 : 2)
                }
            }

            if !stacked { Spacer(minLength: 2) }

            Text(amount)
                .font(NumiFont.bodyStrong.monospacedDigit())
                .foregroundStyle(amountColor)
                .lineLimit(1)
                .minimumScaleFactor(stacked ? 0.35 : 0.56)
                .layoutPriority(1)
                .accessibilityIdentifier(amountAccessibilityIdentifier)
        }
        .padding(.horizontal, style == .grouped ? NumiGroupedListMetrics.rowHorizontalPadding : 14)
        .padding(.vertical, style == .grouped ? 8 : 12)
        .frame(minHeight: style == .grouped ? 66 : nil)
        .background(rowBackground)
        .accessibilityElement(children: .combine)
        .accessibilityLabel([categoryName, secondaryText, amount].compactMap { $0 }.joined(separator: "，"))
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
        let timeText = showsDate
            ? transaction.occurredAt.numiFormatted(.dateTime.year().month().day().hour().minute())
            : transaction.occurredAt.numiTimeText()
        if showsDate {
            let detail = [subtitle, transaction.note].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            return detail.isEmpty ? timeText : timeText + "\n" + detail
        }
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
}

extension NumiRecordRow.Style {
    var usesOwnBackground: Bool {
        switch self {
        case .card, .grouped:
            return true
        }
    }
}
