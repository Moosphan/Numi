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
    @State private var toastMessage: String?
    @State private var showToast = false

    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        ZStack {
            content

            if showToast, let msg = toastMessage {
                VStack {
                    Spacer()
                    NumiToastView(message: msg)
                        .padding(.bottom, 100)
                }
                .transition(.opacity)
                .animation(.easeInOut(duration: 0.25), value: showToast)
            }
        }
    }

    public func showToastMessage(_ message: String) {
        toastMessage = message
        withAnimation { showToast = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            withAnimation { showToast = false }
        }
    }
}

struct NumiToastMessage: Identifiable {
    let id = UUID()
    let text: String
    let isError: Bool

    init(_ text: String, isError: Bool = false) {
        self.text = text
        self.isError = isError
    }
}

struct NumiToastOverlay: View {
    @Binding var message: NumiToastMessage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack {
            Spacer()
            if let message {
                NumiToastView(message: message.text, isError: message.isError)
                    .padding(.bottom, 100)
                    .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: message?.id)
        .task(id: message?.id) {
            guard let id = message?.id else { return }
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            if message?.id == id { message = nil }
        }
    }
}
