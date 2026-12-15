import SwiftUI
import NumiCore

public struct ThemeSelectionView: View {
    @Environment(\.colorScheme) private var systemColorScheme
    @AppStorage(NumiAppearancePreferences.themeKey, store: NumiAppearancePreferences.store) private var themeID = NumiTheme.default.id
    @AppStorage(NumiAppearancePreferences.modeKey, store: NumiAppearancePreferences.store) private var colorSchemeMode: ColorSchemeMode = .system
    @ObservedObject private var themeController = NumiThemeController.shared
    @ObservedObject private var membership = MembershipController.shared
    @State private var membershipPaywallContext: MembershipPaywallContext?

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NumiSpacing.s5) {
                // 外观模式
                appearanceSection

                // 主题列表
                themeSection
            }
            .padding(.horizontal, NumiSpacing.s5)
            .padding(.top, NumiSpacing.s4)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .accessibilityIdentifier("scroll.themeSelection")
        .background(NumiColor.surfacePage)
        .navigationTitle(Text(NumiLocalized.string("theme.title")))
        .modifier(LargeTitleNavigationChrome())
        .task { await membership.start() }
        .membershipPaywall(context: $membershipPaywallContext)
    }

    // MARK: - Appearance Section

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s2) {
            Text(NumiLocalized.string("theme.appearance.mode"))
                .numiSectionHeading()

            NumiTabs(selection: $colorSchemeMode, values: ColorSchemeMode.allCases, prefix: "mode.") {
                $0.displayName
            }
        }
    }

    // MARK: - Theme Section

    private var themeSection: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            Text(NumiLocalized.string("theme.style"))
                .numiSectionHeading()

            VStack(spacing: 0) {
                ForEach(Array(NumiTheme.allCases.enumerated()), id: \.element.id) { index, theme in
                    let isSelected = themeID == theme.id
                    let isLocked = theme.id != NumiTheme.default.id
                        && !isSelected
                        && membership.decision(for: .openPremiumThemes) != .granted
                    let isRetainedAfterDowngrade = isSelected
                        && theme.id != NumiTheme.default.id
                        && !membership.status.tier.isPro
                    Button {
                        selectTheme(theme)
                    } label: {
                        HStack(spacing: NumiSpacing.s3) {
                            themeSwatch(theme)
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: NumiSpacing.s2) {
                                    Text(theme.displayName)
                                        .font(NumiFont.rounded(size: 17, weight: .medium))
                                        .foregroundStyle(NumiColor.textPrimary)
                                    if theme.id != NumiTheme.default.id {
                                        themeBadge("Pro")
                                    }
                                    if isRetainedAfterDowngrade {
                                        themeBadge(NumiLocalized.string("theme.retained"))
                                    }
                                }
                                Text(description(for: theme))
                                    .font(NumiFont.footnote)
                                    .foregroundStyle(NumiColor.textTertiary)
                            }
                            Spacer()
                            if isSelected {
                                NumiCheck(selected: true)
                            } else if isLocked {
                                PicnicIcon(name: "sticker19", size: 22)
                                    .font(NumiFont.rounded(size: 16, weight: .semibold))
                                    .foregroundStyle(NumiColor.textTertiary)
                                    .accessibilityIdentifier("theme.locked.\(theme.id)")
                            }
                        }
                        .padding(.horizontal, NumiSpacing.s4)
                        .padding(.vertical, 16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(NumiColor.surfaceCard)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(NumiPressStyle())
                    .accessibilityIdentifier("theme.\(theme.id)")
                    .accessibilityValue(themeAccessibilityValue(
                        isSelected: isSelected,
                        isLocked: isLocked,
                        isRetainedAfterDowngrade: isRetainedAfterDowngrade
                    ))
                    .accessibilityHint(isLocked ? NumiLocalized.string("theme.requires.pro.hint") : "")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])

                    if index < NumiTheme.allCases.count - 1 {
                        Divider().padding(.leading, 54 + NumiSpacing.s3)
                    }
                }
            }
            .numiCard()

            Text(NumiLocalized.string("theme.switch.desc"))
                .font(NumiFont.footnote)
                .foregroundStyle(NumiColor.textTertiary)
                .padding(.horizontal, NumiSpacing.s1)
        }
    }

    // MARK: - Helpers

    private func themeSwatch(_ theme: NumiTheme) -> some View {
        let palette = theme.palette(for: colorSchemeMode.resolve(systemScheme: systemColorScheme))
        return HStack(spacing: 6) {
            Circle()
                .fill(color(palette.primary))
            Circle()
                .fill(color(palette.accent))
            Circle()
                .fill(color(palette.background))
        }
        .frame(width: 54, height: 24)
    }

    private func description(for theme: NumiTheme) -> String {
        switch theme.id {
        case NumiTheme.brandWarm.id:
            return NumiLocalized.string( "theme.warm.desc")
        case NumiTheme.ocean.id:
            return NumiLocalized.string("theme.ocean.desc")
        case NumiTheme.iris.id:
            return NumiLocalized.string("theme.iris.desc")
        default:
            return NumiLocalized.string( "theme.default.desc")
        }
    }

    private func selectTheme(_ theme: NumiTheme) {
        guard let request = ThemeSelectionAccessPolicy.featureRequest(
            currentThemeID: themeID,
            candidateThemeID: theme.id
        ) else {
            apply(theme)
            return
        }

        switch membership.decision(for: request) {
        case .granted:
            apply(theme)
        case .blocked(let context):
            membershipPaywallContext = context
        }
    }

    private func apply(_ theme: NumiTheme) {
        themeController.apply(theme: theme)
        themeID = theme.id
    }

    private func themeBadge(_ text: String) -> some View {
        Text(text)
            .font(NumiFont.caption.weight(.semibold))
            .foregroundStyle(NumiColor.accentDeep)
            .padding(.horizontal, NumiSpacing.s2)
            .padding(.vertical, 2)
            .background(NumiColor.controlFill, in: Capsule())
    }

    private func themeAccessibilityValue(
        isSelected: Bool,
        isLocked: Bool,
        isRetainedAfterDowngrade: Bool
    ) -> String {
        if isRetainedAfterDowngrade { return NumiLocalized.string("theme.retained") }
        if isSelected { return NumiLocalized.string("theme.selected") }
        if isLocked { return NumiLocalized.string("theme.requires.pro") }
        return ""
    }

    private func color(_ hex: String) -> Color {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let value = Int(cleaned, radix: 16) else {
            return .clear
        }

        return Color(
            red: Double((value >> 16) & 0xFF) / 255.0,
            green: Double((value >> 8) & 0xFF) / 255.0,
            blue: Double(value & 0xFF) / 255.0
        )
    }
}

// MARK: - ColorSchemeMode Icon Extension

extension ColorSchemeMode {
    var icon: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }
}
