import SwiftUI
import NumiCore

/// Wait for dismissal before a confirmed action navigates or opens another panel.
private struct NumiPrompt: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var presented: Bool
    let title: String
    let message: String?
    let confirm: String?
    let destructive: Bool
    let identifier: String
    let alternative: String?
    let onAlternative: () -> Void
    let onCancel: () -> Void
    let action: () -> Void
    @State private var completion: (() -> Void)?

    func body(content: Content) -> some View {
        content.numiSheet(isPresented: $presented, onDismiss: {
            let callback = completion ?? onCancel
            completion = nil
            callback()
        }) {
            ScrollView {
                VStack(spacing: NumiSpacing.s3) {
                    PicnicIcon(name: destructive ? "trash" : "sticker28", size: 40)
                    Text(title)
                        .numiSectionHeading()
                    if let message {
                        Text(message)
                            .font(NumiFont.body)
                            .foregroundStyle(NumiColor.textSecondary)
                    }
                    if let confirm {
                        Button(role: destructive ? .destructive : nil) { finish(action) } label: {
                            Text(confirm)
                        }
                        .buttonStyle(NumiActionStyle(destructive: destructive))
                        .accessibilityIdentifier(identifier)
                    }
                    if let alternative {
                        Button(alternative) { finish(onAlternative) }
                            .buttonStyle(NumiActionStyle(primary: false))
                    }
                    Button(NumiLocalized.string(confirm == nil ? "common.ok" : "common.cancel"), role: .cancel) {
                        finish(onCancel)
                    }
                    .buttonStyle(NumiActionStyle(primary: confirm == nil))
                    .accessibilityIdentifier("prompt.dismiss")
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, NumiSpacing.s5)
                .padding(.top, NumiSpacing.s6)
                .padding(.bottom, NumiSpacing.s3)
            }
            .scrollBounceBehavior(.basedOnSize)
            .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.height(alternative == nil ? 340 : 420), .large])
            .presentationDragIndicator(.visible)
        }
        .sensoryFeedback(.warning, trigger: presented) { _, opening in
            destructive && opening && !reduce
        }
    }

    private func finish(_ handler: @escaping () -> Void) {
        guard presented, completion == nil else { return }
        completion = handler
        presented = false
    }
}

public extension View {
    func numiPrompt(
        _ title: String, isPresented: Binding<Bool>, message: String? = nil,
        confirm: String? = nil, destructive: Bool = false, identifier: String = "prompt.confirm",
        alternative: String? = nil, onAlternative: @escaping () -> Void = {},
        onCancel: @escaping () -> Void = {}, action: @escaping () -> Void = {}
    ) -> some View {
        modifier(NumiPrompt(presented: isPresented, title: title, message: message,
                            confirm: confirm, destructive: destructive, identifier: identifier,
                            alternative: alternative, onAlternative: onAlternative, onCancel: onCancel,
                            action: action))
    }
}
