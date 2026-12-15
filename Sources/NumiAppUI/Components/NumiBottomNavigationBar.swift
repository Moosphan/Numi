import SwiftUI

public struct NumiBottomNavigationBar: View {
    public struct Item: Identifiable, Equatable {
        public let id: String
        public let title: String
        public let systemImage: String

        public init(id: String, title: String, systemImage: String) {
            self.id = id
            self.title = title
            self.systemImage = systemImage
        }
    }

    private let items: [Item]
    private let selectedID: String
    private let onSelect: (String) -> Void
    private let trailingActionTitle: String
    private let trailingActionSystemImage: String
    private let quickAction: (() -> Void)?
    private let trailingAction: () -> Void

    @Namespace private var selectionNamespace

    public init(
        items: [Item],
        selectedID: String,
        onSelect: @escaping (String) -> Void,
        trailingActionTitle: String,
        trailingActionSystemImage: String,
        quickAction: (() -> Void)? = nil,
        trailingAction: @escaping () -> Void
    ) {
        self.items = items
        self.selectedID = selectedID
        self.onSelect = onSelect
        self.trailingActionTitle = trailingActionTitle
        self.trailingActionSystemImage = trailingActionSystemImage
        self.quickAction = quickAction
        self.trailingAction = trailingAction
    }

    @Environment(\.accessibilityReduceMotion) private var reduce
    @ObservedObject private var theme = NumiThemeController.shared
    private let art = ["transactions":"sticker28", "insights":"sticker29", "plans":"sticker30", "settings":"sticker31"]

    public var body: some View {
        HStack(spacing: 2) {
            ForEach(items) { item in
                if item.id == items[items.count / 2].id {
                    NumiFloatingActionButton(title: trailingActionTitle, systemImage: trailingActionSystemImage, quickAction: quickAction, action: trailingAction)
                        .accessibilityIdentifier("button.addRecord")
                }
                tab(item)
            }
        }
        .padding(5)
        .background(NumiPaper(fill: NumiColor.surfacePage, radius: 17))
        .padding(.horizontal, 12).padding(.bottom, 6)
        .animation(NumiMotion.feedback(reduce: reduce), value: selectedID)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tab.rail")
    }

    private func tab(_ item: Item) -> some View {
        let active = selectedID == item.id
        return Button { onSelect(item.id) } label: {
            VStack(spacing: 2) {
                if let asset = art[item.id] {
                    PicnicIcon(name: asset, size: 27)
                        .saturation(active ? 1 : 0.35)
                        .rotationEffect(.degrees(active && !reduce ? -6 : 0))
                } else {
                    Image(systemName: item.systemImage)
                }
                Text(item.title).font(NumiFont.rounded(size: 11, weight: active ? .bold : .medium))
                    .lineLimit(1).minimumScaleFactor(0.64)
            }
            .foregroundStyle(active ? NumiColor.textPrimary : NumiColor.textSecondary)
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(Rectangle())
            .background {
                if active {
                    NumiPaper(fill: NumiColor.tabMark, radius: 11)
                        .matchedGeometryEffect(id: "selected-tab", in: selectionNamespace)
                }
            }
        }
        .buttonStyle(NumiPressStyle(scale: 0.92))
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier("tab.\(item.id)")
    }
}
