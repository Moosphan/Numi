import SwiftUI
import NumiCore

/// Match the shape used for clipping, filling and the inner line, including cells with opaque backgrounds.
private struct NumiCardSurface: ViewModifier {
    @ObservedObject private var theme = NumiThemeController.shared
    let radius: CGFloat

    func body(content: Content) -> some View {
        let contour = NumiPaperShape(radius: radius)
        content
            .background(NumiColor.surfaceCard)
            .clipShape(contour)
            .overlay {
                contour.strokeBorder(NumiColor.textPrimary.opacity(0.14), lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}

private struct NumiFieldSurface: ViewModifier {
    @ObservedObject private var theme = NumiThemeController.shared
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.isEnabled) private var enabled
    let active: Bool

    func body(content: Content) -> some View {
        content
            .font(NumiFont.body)
            .foregroundStyle(NumiColor.textPrimary)
            .frame(minHeight: 44)
            .background {
                let outline = NumiPaperShape(radius: NumiRadius.field)
                outline.fill(NumiColor.surfaceCardSubtle)
                    .overlay {
                        outline.strokeBorder(active ? NumiColor.accentDeep : NumiColor.textPrimary.opacity(0.16),
                                             lineWidth: active ? 2 : 1)
                    }
                    .allowsHitTesting(false)
            }
            .opacity(enabled ? 1 : 0.55)
            .animation(NumiMotion.feedback(reduce: reduce), value: active)
    }
}

struct NumiTextFieldStyle: TextFieldStyle {
    @FocusState private var focused: Bool

    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .textFieldStyle(.plain)
            .focused($focused)
            .padding(.horizontal, NumiSpacing.s3)
            .numiField(active: focused)
    }
}

struct NumiForm<Content: View>: View {
    @ObservedObject private var theme = NumiThemeController.shared
    @ViewBuilder let content: () -> Content

    var body: some View {
        Form {
            content()
                .listRowBackground(NumiColor.surfaceCard)
                .listRowSeparatorTint(NumiColor.separator)
        }
        .font(NumiFont.body)
        .foregroundStyle(NumiColor.textPrimary)
        .textCase(nil)
        .textFieldStyle(NumiTextFieldStyle())
        .scrollContentBackground(.hidden)
        .background(NumiColor.surfacePage)
        .scrollDismissesKeyboard(.interactively)
    }
}

struct NumiSectionHeading: ViewModifier {
    @ObservedObject private var theme = NumiThemeController.shared

    func body(content: Content) -> some View {
        content
            .font(NumiFont.rounded(size: 17, weight: .bold))
            .foregroundStyle(NumiColor.textPrimary)
            .background(alignment: .bottomLeading) {
                NumiPaperShape(radius: 3).fill(NumiColor.tabMark)
                    .frame(maxWidth: 46).frame(height: 7)
                    .offset(x: -1, y: -1)
                    .accessibilityHidden(true)
            }
            .accessibilityAddTraits(.isHeader)
    }
}

private struct NumiPanelStyle: ViewModifier {
    @ObservedObject private var theme = NumiThemeController.shared

    func body(content: Content) -> some View {
        content
            .font(NumiFont.body)
            .toggleStyle(NumiSwitchStyle())
            .tint(NumiColor.accentDeep)
            .background(NumiColor.surfacePage)
            .presentationCornerRadius(28)
    }
}

extension View {
    func numiCard(radius: CGFloat = NumiRadius.card) -> some View {
        modifier(NumiCardSurface(radius: radius))
    }

    func numiField(active: Bool) -> some View {
        modifier(NumiFieldSurface(active: active))
    }

    func numiSectionHeading() -> some View {
        modifier(NumiSectionHeading())
    }

    public func numiSheet<Panel: View>(
        isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Panel
    ) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            content().modifier(NumiPanelStyle())
        }
    }

    public func numiSheet<Item: Identifiable, Panel: View>(
        item: Binding<Item?>, onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (Item) -> Panel
    ) -> some View {
        sheet(item: item, onDismiss: onDismiss) { item in
            content(item).modifier(NumiPanelStyle())
        }
    }
}

/// Retain the entire 44 pt target without expanding the field when text appears.
struct NumiClearFieldButton: View {
    @Binding var text: String

    var body: some View {
        Button { text = "" } label: {
            PicnicIcon(name: "close", size: 18)
                .foregroundStyle(NumiColor.textSecondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityLabel(NumiLocalized.string("common.clear"))
        .padding(.trailing, -8)
    }
}
