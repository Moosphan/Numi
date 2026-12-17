import SwiftUI
import NumiCore

private enum NumiPrivacyShieldKey: EnvironmentKey {
    static let defaultValue = false
}

private enum NumiAppLockedKey: EnvironmentKey {
    static let defaultValue = false
}

public extension EnvironmentValues {
    var numiAppLocked: Bool {
        get { self[NumiAppLockedKey.self] }
        set { self[NumiAppLockedKey.self] = newValue }
    }

    /// System sheets sit above the root's blur and lock overlays.
    var numiPrivacyShielded: Bool {
        get { self[NumiPrivacyShieldKey.self] }
        set { self[NumiPrivacyShieldKey.self] = newValue }
    }
}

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
                contour.strokeBorder(NumiColor.paperStroke, lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}

private struct NumiChoiceSurface: ViewModifier {
    @ObservedObject private var theme = NumiThemeController.shared
    @Environment(\.accessibilityReduceMotion) private var reduce
    let selected: Bool

    func body(content: Content) -> some View {
        let outline = NumiPaperShape(radius: NumiRadius.field)
        content
            .background {
                outline.fill(selected ? NumiColor.tabMark : NumiColor.surfaceCard)
                    .overlay(outline.strokeBorder(selected ? NumiColor.accentDeep : NumiColor.paperStroke,
                                                  lineWidth: selected ? 2 : 1))
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .animation(NumiMotion.press(reduce: reduce), value: selected)
    }
}

private struct NumiFieldSurface: ViewModifier {
    @ObservedObject private var theme = NumiThemeController.shared
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.isEnabled) private var enabled
    let active: Bool

    func body(content: Content) -> some View {
        let highlighted = enabled && active
        return content
            .font(NumiFont.body)
            .foregroundStyle(enabled ? NumiColor.textPrimary : NumiColor.textTertiary)
            .frame(minHeight: 44)
            .background {
                let outline = NumiPaperShape(radius: NumiRadius.field)
                outline.fill(enabled ? NumiColor.surfaceCardSubtle : NumiColor.surfacePage)
                    .overlay {
                        outline.strokeBorder(highlighted ? NumiColor.accentDeep : NumiColor.paperStroke,
                                             lineWidth: highlighted ? 2 : 1)
                    }
                    .allowsHitTesting(false)
            }
            .animation(NumiMotion.press(reduce: reduce), value: highlighted)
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
    @ScaledMetric(relativeTo: .headline) private var markWidth: CGFloat = 48

    func body(content: Content) -> some View {
        content
            .font(NumiFont.rounded(size: 18, weight: .bold))
            .foregroundStyle(NumiColor.textPrimary)
            .background(alignment: .bottomLeading) {
                NumiPaperShape(radius: 3).fill(NumiColor.tabMark)
                    .frame(maxWidth: markWidth).frame(height: 7)
                    .offset(x: -1)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 2)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct NumiPresentationPrivacy: ViewModifier {
    @Environment(\.numiPrivacyShielded) private var shielded
    @Environment(\.numiAppLocked) private var locked
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content
            .opacity(shielded ? 0 : 1)
            .background(NumiColor.surfacePage.ignoresSafeArea())
            .allowsHitTesting(!shielded)
            .disabled(shielded)
            .accessibilityHidden(shielded)
            .animation(nil, value: shielded)
            .onChange(of: locked, initial: true) { _, locked in
                if locked { dismiss() }
            }
    }
}

public extension View {
    /// Blur temporarily keeps drafts. A lock must expose the underlying unlock screen.
    func numiProtectPresentation() -> some View { modifier(NumiPresentationPrivacy()) }
}

private struct NumiPanelStyle: ViewModifier {
    @ObservedObject private var theme = NumiThemeController.shared

    func body(content: Content) -> some View {
        content
            .font(NumiFont.body)
            .toggleStyle(NumiSwitchStyle())
            .tint(NumiColor.accentDeep)
            .numiProtectPresentation()
            .presentationCornerRadius(NumiRadius.sheet)
    }
}

extension View {
    func numiChoice(selected: Bool) -> some View {
        modifier(NumiChoiceSurface(selected: selected))
    }

    func numiIconTile(size: CGFloat = 36, tint: Color = NumiColor.accentDeep,
                      fill: Color = NumiColor.iconBackground) -> some View {
        foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(NumiPaper(fill: fill, radius: min(NumiRadius.xl, size / 3)))
    }

    func numiBadge(tint: Color = NumiColor.accentDeep, fill: Color = NumiColor.controlFill) -> some View {
        font(NumiFont.caption.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, NumiSpacing.s2)
            .padding(.vertical, 3)
            .background(NumiPaper(fill: fill, radius: NumiRadius.sm))
    }

    public func numiCard(radius: CGFloat = NumiRadius.card) -> some View {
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

    func numiFullScreen<Item: Identifiable, Panel: View>(
        item: Binding<Item?>, onDismiss: @escaping () -> Void,
        @ViewBuilder content: @escaping (Item) -> Panel
    ) -> some View {
        #if os(iOS)
        fullScreenCover(item: item, onDismiss: onDismiss) { value in
            content(value).numiProtectPresentation()
        }
        #else
        numiSheet(item: item, onDismiss: onDismiss, content: content)
        #endif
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
