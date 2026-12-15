import XCTest
import SwiftUI
import NumiCore
@testable import NumiAppUI

final class NumiControlTests: XCTestCase {
    func testMotionRolesRespectReducedMotion() {
        let roles: [(Bool) -> Animation?] = [
            NumiMotion.press, NumiMotion.tab, NumiMotion.orange, NumiMotion.panel, NumiMotion.palette
        ]
        for animation in roles {
            XCTAssertNil(animation(true))
            XCTAssertNotNil(animation(false))
        }
        XCTAssertNotEqual(NumiMotion.orange(reduce: false), NumiMotion.press(reduce: false))
    }

    @MainActor
    func testControlContrastAcrossBuiltInPalettes() {
        let controller = NumiThemeController.shared
        let originalTheme = controller.theme
        let originalScheme = controller.colorScheme
        defer {
            controller.apply(theme: originalTheme)
            controller.updateColorScheme(originalScheme)
        }

        for scheme in [ColorScheme.light, .dark] {
            controller.updateColorScheme(scheme)
            var strokes = Set<Color.Resolved>()
            for theme in NumiTheme.allCases {
                controller.apply(theme: theme)
                let label = "\(theme.id) \(scheme)"
                strokes.insert(NumiColor.paperStroke.resolve(in: EnvironmentValues()))
                for background in [NumiColor.surfacePage, NumiColor.surfaceCard, NumiColor.surfaceCardSubtle] {
                    XCTAssertGreaterThanOrEqual(contrast(NumiColor.textSecondary, background), 4.5, label)
                    XCTAssertGreaterThanOrEqual(contrast(NumiColor.textTertiary, background), 4.5, label)
                }
                XCTAssertGreaterThanOrEqual(contrast(NumiColor.textSecondary, NumiColor.controlFill), 4.5, label)
                XCTAssertGreaterThanOrEqual(contrast(NumiColor.textPrimary, NumiColor.tabMark), 4.5, label)
                XCTAssertGreaterThanOrEqual(contrast(NumiColor.onControlFillStrong, NumiColor.controlFillStrong), 4.5, label)
                XCTAssertGreaterThanOrEqual(contrast(NumiColor.negativeText, NumiColor.negativeBackground), 4.5, label)
                XCTAssertGreaterThanOrEqual(contrast(NumiColor.accentDeep, NumiColor.surfaceCardSubtle), 4.5, label)
            }
            XCTAssertEqual(strokes.count, NumiTheme.allCases.count)
        }
    }

    private func contrast(_ ink: Color, _ background: Color) -> Double {
        func luminance(_ color: Color) -> Double {
            let rgb = color.resolve(in: EnvironmentValues())
            XCTAssertEqual(rgb.opacity, 1)
            return Double(0.2126 * rgb.linearRed + 0.7152 * rgb.linearGreen + 0.0722 * rgb.linearBlue)
        }
        let a = luminance(ink), b = luminance(background)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
}
