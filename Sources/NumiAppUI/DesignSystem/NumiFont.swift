import SwiftUI
import CoreText
#if canImport(UIKit)
import UIKit
#endif

/// Bundled OFL subsets for UI text. Core Text supplies missing glyphs for user content.
public enum NumiFont {
    static let faces = ["NumiPicnic-Regular", "NumiPicnic-Bold"]

    static let registered: Bool = {
        for name in faces {
            guard let url = Bundle.module.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts") else {
                return false
            }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            let font = CTFontCreateWithName(name as CFString, 16, nil)
            guard CTFontCopyPostScriptName(font) as String == name else { return false }
        }
        return true
    }()

    public static func rounded(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        let strong = [.semibold, .bold, .heavy, .black].contains(weight)
        let style: Font.TextStyle
        switch size {
        case ..<13: style = .caption
        case ..<16: style = .subheadline
        case ..<20: style = .body
        case ..<28: style = .title2
        default: style = .largeTitle
        }
        guard registered else { return .system(style, design: .rounded, weight: weight) }
        return .custom(faces[strong ? 1 : 0], size: size, relativeTo: style)
    }

    public static let caption = rounded(size: 12)
    public static let footnote = rounded(size: 13)
    public static let bodySmall = rounded(size: 14)
    public static let body = rounded(size: 16)
    public static let bodyStrong = rounded(size: 17, weight: .bold)
    public static let title = rounded(size: 22, weight: .bold)
    public static let amount = rounded(size: 25, weight: .bold)
    public static let amountLarge = rounded(size: 34, weight: .bold)

    #if canImport(UIKit)
    /// Match native navigation chrome without replacing the back gesture or large-title collapse.
    @MainActor public static func installNavigationFonts() {
        guard registered else { return }
        func scaled(_ size: CGFloat, _ style: UIFont.TextStyle) -> UIFont {
            let face = UIFont(name: faces[1], size: size) ?? .preferredFont(forTextStyle: style)
            return UIFontMetrics(forTextStyle: style).scaledFont(for: face)
        }
        // SwiftUI resolves the bar's current appearance independently for each scroll state.
        func appearance(atEdge: Bool) -> UINavigationBarAppearance {
            let appearance = UINavigationBarAppearance()
            if atEdge {
                appearance.configureWithTransparentBackground()
            } else {
                appearance.configureWithDefaultBackground()
            }
            if let arrow = PicnicArt.bitmap("prev") {
                let image = UIImage(cgImage: arrow, scale: CGFloat(arrow.width) / 24, orientation: .up)
                    .withRenderingMode(.alwaysTemplate)
                appearance.setBackIndicatorImage(image, transitionMaskImage: image)
            }
            appearance.largeTitleTextAttributes = [.font: scaled(30, .largeTitle)]
            appearance.titleTextAttributes = [.font: scaled(18, .headline)]
            for buttons in [appearance.buttonAppearance, appearance.doneButtonAppearance, appearance.backButtonAppearance] {
                for state in [buttons.normal, buttons.highlighted, buttons.disabled, buttons.focused] {
                    state.titleTextAttributes = [.font: scaled(16, .body)]
                }
            }
            return appearance
        }
        let navigation = UINavigationBar.appearance()
        let regular = appearance(atEdge: false)
        let edge = appearance(atEdge: true)
        navigation.standardAppearance = regular
        navigation.compactAppearance = regular
        navigation.scrollEdgeAppearance = edge
        navigation.compactScrollEdgeAppearance = edge
    }
    #endif
}
