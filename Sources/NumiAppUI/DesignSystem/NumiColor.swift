import SwiftUI
import NumiCore

// MARK: - NumiColor

public enum NumiColor {
    // Illustration pigments match the original picnic scenes across themes.
    static let passGold = hexColor("#FFC33A")
    static let pupOrange = hexColor("#FF9225")
    static let pupLeaf = hexColor("#93AF52")
    static let pupInk = hexColor("#613B2B")
    static let pupCream = hexColor("#FFF6E6")
    static let pupBlush = hexColor("#FFA18A")
    static let pupBlue = hexColor("#87B3D9")
    static var switchRest: Color { mix(base: surfaceCard, overlay: textPrimary, amount: isDark ? 0.16 : 0.12) }

    public static var modalScrim: Color { Color.black.opacity(isDark ? 0.32 : 0.16) }
    public static var floatingShadow: Color { Color.black.opacity(isDark ? 0.18 : 0.08) }
    public static var surfacePage: Color { hexColor(palette.background) }
    public static var surfaceCard: Color { derivedCard }
    public static var surfaceCardSubtle: Color { derivedCardSubtle }
    public static var surfaceFloatingSolid: Color { derivedFloatingSolid }
    public static var textPrimary: Color { hexColor(palette.textPrimary) }
    public static var textSecondary: Color { derivedTextSecondary }
    public static var textTertiary: Color { derivedTextTertiary }
    public static var accentPrimary: Color { hexColor(palette.primary) }
    public static var accentDeep: Color { readableInk(hexColor(palette.accent)) }
    public static var expenseBackground: Color { derivedExpenseBackground }
    public static var expenseText: Color { derivedExpenseText }
    public static var incomeBackground: Color { derivedIncomeBackground }
    public static var incomeText: Color { derivedIncomeText }
    public static var negativeBackground: Color { derivedNegativeBackground }
    public static var negativeText: Color { derivedNegativeText }
    public static var positiveBackground: Color { derivedPositiveBackground }
    public static var positiveText: Color { derivedPositiveText }
    public static var toolbarIcon: Color { derivedToolbarIcon }
    public static var controlFill: Color { derivedControlFill }
    public static var controlFillStrong: Color { derivedControlFillStrong }
    public static var onControlFillStrong: Color { contrastingText(for: derivedControlFillStrong) }
    public static var iconBackground: Color { derivedIconBackground }
    public static var tabMark: Color {
        if isPicnicDay { return hexColor("#FFDF88") }
        return mix(base: surfacePage, overlay: accentPrimary, amount: isDark ? 0.32 : 0.42)
    }
    public static var sky: Color {
        if isPicnicDay { return hexColor("#FFF0C6") }
        return mix(base: surfacePage, overlay: accentPrimary, amount: isDark ? 0.14 : 0.22)
    }

    static var membershipPeach: Color {
        isPicnicDay ? hexColor("#FFE5D5") : mix(base: surfacePage, overlay: pupOrange, amount: isDark ? 0.14 : 0.2)
    }

    private static var isPicnicDay: Bool {
        !isDark && palette == NumiTheme.default.light
    }

    // Keep a hint of warm ink while preserving the selected palette's character.
    private static var outlineInk: Color {
        mix(base: textPrimary, overlay: hexColor(isDark ? "#FFD2A2" : "#824321"), amount: 0.24)
    }
    static var paperStroke: Color { outlineInk.opacity(isDark ? 0.24 : 0.18) }
    static var strongStroke: Color { outlineInk.opacity(isDark ? 0.58 : 0.50) }
    public static var separator: Color { outlineInk.opacity(isDark ? 0.16 : 0.11) }

    // MARK: - Palette Access

    private static var palette: ThemePalette {
        NumiThemeController.shared.currentPalette
    }

    private static var isDark: Bool {
        NumiThemeController.shared.colorScheme == .dark
    }

    // MARK: - Derived Colors

    private static var derivedCard: Color {
        if isDark {
            return mix(base: hexColor(palette.background), overlay: .white, amount: 0.08)
        }
        return mix(base: hexColor(palette.background), overlay: .white, amount: 0.85)
    }

    private static var derivedCardSubtle: Color {
        mix(base: hexColor(palette.background), overlay: hexColor(palette.primary), amount: isDark ? 0.15 : 0.1)
    }

    private static var derivedFloatingSolid: Color {
        if isDark {
            return mix(base: hexColor(palette.background), overlay: .white, amount: 0.06)
        }
        return mix(base: hexColor(palette.background), overlay: .white, amount: 0.14)
    }

    private static var derivedTextSecondary: Color {
        mix(base: textPrimary, overlay: surfacePage, amount: 0.20)
    }

    private static var derivedTextTertiary: Color {
        mix(base: textPrimary, overlay: surfacePage, amount: 0.26)
    }

    private static var derivedExpenseBackground: Color {
        mix(base: hexColor(palette.background), overlay: derivedExpenseText, amount: isDark ? 0.18 : 0.11)
    }

    private static var derivedExpenseText: Color {
        readableInk(hexColor(palette.warning))
    }

    private static var derivedIncomeBackground: Color {
        mix(base: hexColor(palette.background), overlay: derivedIncomeText, amount: isDark ? 0.18 : 0.12)
    }

    private static var derivedIncomeText: Color {
        readableInk(hexColor(palette.positive))
    }

    private static var derivedNegativeBackground: Color {
        mix(base: hexColor(palette.background), overlay: derivedNegativeText, amount: isDark ? 0.18 : 0.12)
    }

    private static var derivedNegativeText: Color {
        readableInk(hexColor(palette.warning), minimum: 6)
    }

    private static var derivedPositiveBackground: Color {
        mix(base: hexColor(palette.background), overlay: derivedPositiveText, amount: isDark ? 0.18 : 0.15)
    }

    private static var derivedPositiveText: Color {
        readableInk(hexColor(palette.positive), minimum: 6)
    }

    private static var derivedToolbarIcon: Color {
        mix(base: textPrimary, overlay: hexColor(palette.accent), amount: 0.18)
    }

    private static var derivedControlFill: Color {
        mix(base: surfaceCard, overlay: hexColor(palette.primary), amount: isDark ? 0.15 : 0.12)
    }

    private static var derivedControlFillStrong: Color {
        if isDark {
            return mix(base: hexColor(palette.primary), overlay: .black, amount: 0.12)
        }
        return mix(base: hexColor(palette.primary), overlay: .white, amount: 0.08)
    }

    private static var derivedIconBackground: Color {
        if isDark {
            return mix(base: hexColor(palette.background), overlay: hexColor(palette.primary), amount: 0.18)
        }
        return mix(base: hexColor(palette.background), overlay: hexColor(palette.primary), amount: 0.12)
    }

    // Preserve the accent hue, moving only low-contrast inks towards the theme text color.
    private static func readableInk(_ color: Color, minimum: Double = 5.3) -> Color {
        let background = luminance(isDark ? surfaceCard : surfacePage)
        for step in 0..<10 {
            let ink = step == 0 ? color : mix(base: color, overlay: textPrimary, amount: Double(step) / 10)
            let value = luminance(ink)
            if (max(value, background) + 0.05) / (min(value, background) + 0.05) >= minimum {
                return ink
            }
        }
        return textPrimary
    }

    private static func contrastingText(for background: Color) -> Color {
        let value = luminance(background)
        return (value + 0.05) / 0.05 >= 1.05 / (value + 0.05) ? .black : .white
    }

    private static func luminance(_ color: Color) -> Double {
        let rgb = color.resolve(in: EnvironmentValues())
        return Double(0.2126 * rgb.linearRed + 0.7152 * rgb.linearGreen + 0.0722 * rgb.linearBlue)
    }

    // MARK: - Helpers

    static func hexColor(_ hex: String) -> Color {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let value = Int(cleaned, radix: 16) else {
            return .clear
        }
        let red = Double((value >> 16) & 0xFF) / 255.0
        let green = Double((value >> 8) & 0xFF) / 255.0
        let blue = Double(value & 0xFF) / 255.0
        return Color(red: red, green: green, blue: blue)
    }

    private static func mix(base: Color, overlay: Color, amount: Double) -> Color {
        // Palette colors are explicit sRGB values, independent of the system appearance.
        let environment = EnvironmentValues()
        let lhs = base.resolve(in: environment)
        let rhs = overlay.resolve(in: environment)
        let w = Float(max(0, min(1, amount)))
        return Color(Color.Resolved(
            red: lhs.red + (rhs.red - lhs.red) * w,
            green: lhs.green + (rhs.green - lhs.green) * w,
            blue: lhs.blue + (rhs.blue - lhs.blue) * w,
            opacity: lhs.opacity + (rhs.opacity - lhs.opacity) * w
        ))
    }
}
