import SwiftUI
import NumiCore

public struct NumiProgressPanel: View {
    private let title: String
    private let cancelID: String
    private let onCancel: () -> Void

    public init(_ title: String, cancelID: String, onCancel: @escaping () -> Void) {
        self.title = title
        self.cancelID = cancelID
        self.onCancel = onCancel
    }

    public var body: some View {
        ZStack {
            NumiColor.modalScrim.ignoresSafeArea()
            VStack(spacing: NumiSpacing.s3) {
                ProgressView()
                    .controlSize(.large)
                    .accessibilityHidden(true)
                Text(title)
                    .font(NumiFont.bodyStrong)
                    .multilineTextAlignment(.center)
                Button(NumiLocalized.string("common.cancel"), action: onCancel)
                    .buttonStyle(NumiActionStyle(primary: false))
                    .accessibilityIdentifier(cancelID)
            }
            .foregroundStyle(NumiColor.textPrimary)
            .padding(NumiSpacing.s5)
            .frame(maxWidth: 320)
            .numiCard()
            .shadow(color: NumiColor.floatingShadow, radius: 18, y: 8)
            .padding(NumiSpacing.s6)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}
