import SwiftUI

public struct NumiToastView: View {
    @ObservedObject private var theme = NumiThemeController.shared
    let message: String
    let isError: Bool

    public init(message: String, isError: Bool = false) {
        self.message = message
        self.isError = isError
    }

    public var body: some View {
        HStack(spacing: NumiSpacing.s2) {
            if isError {
                NumiSymbol(systemName: "exclamationmark.triangle.fill", size: 21)
                    .foregroundStyle(NumiColor.negativeText)
            } else {
                PicnicIcon(name: "check", size: 18)
                    .foregroundStyle(NumiColor.positiveText)
            }
            Text(message).font(NumiFont.bodySmall)
                .foregroundStyle(NumiColor.textPrimary)
        }
        .padding(.horizontal, NumiSpacing.s4)
        .padding(.vertical, NumiSpacing.s3)
        .background(NumiPaper(fill: isError ? NumiColor.negativeBackground : NumiColor.surfaceCard, strong: true))
        .padding(.horizontal, NumiSpacing.s4)
        .accessibilityElement(children: .combine)
    }
}

/// 带 toast 的容器，提供 showToastMessage 方法
public struct ToastContainer<Content: View>: View {
    @State private var toastMessage: NumiToastMessage?

    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content.overlay { NumiToastOverlay(message: $toastMessage) }
    }

    public func showToastMessage(_ message: String) {
        toastMessage = NumiToastMessage(message)
    }
}

public struct NumiToastMessage: Identifiable {
    public let id = UUID()
    let text: String
    let isError: Bool

    public init(_ text: String, isError: Bool = false) {
        self.text = text
        self.isError = isError
    }
}

public struct NumiToastOverlay: View {
    @Binding var message: NumiToastMessage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let bottomInset: CGFloat

    public init(message: Binding<NumiToastMessage?>, bottomInset: CGFloat = 100) {
        _message = message
        self.bottomInset = bottomInset
    }

    public var body: some View {
        VStack {
            Spacer()
            if let message {
                NumiToastView(message: message.text, isError: message.isError)
                    .padding(.bottom, bottomInset)
                    .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .animation(NumiMotion.feedback(reduce: reduceMotion), value: message?.id)
        .task(id: message?.id) {
            guard let id = message?.id else { return }
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            if message?.id == id { message = nil }
        }
    }
}
