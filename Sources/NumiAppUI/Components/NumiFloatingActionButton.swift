import SwiftUI
import NumiCore

public struct NumiFloatingActionButton: View {
    private let title: String?
    private let systemImage: String
    private let action: () -> Void

    public init(title: String? = nil, systemImage: String = "pencil", action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            if systemImage == "pencil" {
                PicnicIcon(name: "orange", size: 54)
            } else {
                NumiSymbol(systemName: systemImage, size: 28)
                    .frame(width: 54, height: 54)
                    .background(NumiPaper(fill: NumiColor.tabMark))
            }
        }
        .buttonStyle(NumiPressStyle(scale: 0.88))
        .accessibilityLabel(title ?? NumiLocalized.string("record.new"))
    }
}
