import SwiftUI

public enum NumiGroupedListMetrics {
    public static let rowHorizontalPadding: CGFloat = NumiSpacing.s4
    public static let groupedIconFrame: CGFloat = 48
    public static let rowContentSpacing: CGFloat = NumiSpacing.s3
    public static let separatorLeadingInset: CGFloat = rowHorizontalPadding + groupedIconFrame + rowContentSpacing
    public static let separatorTrailingInset: CGFloat = NumiSpacing.s4
}

public struct NumiGroupedCard<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        VStack(spacing: 0) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .numiCard()
    }
}

public struct NumiInsetDivider: View {

    private let leadingInset: CGFloat
    private let trailingInset: CGFloat

    public init(
        leadingInset: CGFloat = NumiGroupedListMetrics.separatorLeadingInset,
        trailingInset: CGFloat = NumiGroupedListMetrics.separatorTrailingInset
    ) {
        self.leadingInset = leadingInset
        self.trailingInset = trailingInset
    }

    public var body: some View {
        GeometryReader { proxy in
            Path { path in
                path.move(to: CGPoint(x: 0, y: 0))
                path.addLine(to: CGPoint(x: proxy.size.width, y: 0))
            }
            .stroke(NumiColor.textPrimary.opacity(0.17), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
        }
        .frame(height: 1)
            .padding(.leading, leadingInset)
            .padding(.trailing, trailingInset)
            .accessibilityHidden(true)
    }
}
