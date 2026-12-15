import XCTest
import SwiftUI
import NumiCore
@testable import NumiAppUI

final class PicnicSceneTests: XCTestCase {
    func testSkyReflectsDaylightAndDarkAppearance() {
        let icon = NumiPicnicHeader<EmptyView>.skyIcon
        for (hour, expected) in [(5, "moon"), (6, "sun"), (11, "sun"), (12, "cloud"), (18, "cloud"), (19, "moon")] {
            XCTAssertEqual(icon(hour, false), expected)
            XCTAssertEqual(icon(hour, true), "moon")
            XCTAssertNotNil(PicnicArt.bitmap(expected))
        }
    }

    func testAllBenefitExamplesExistAndPreviewOnlyCardsKeepDisclaimer() {
        NumiAppUILocalization.registerBundle()
        for benefit in MembershipBenefit.paywallBenefits {
            let key = "membership.demo." + benefit.id
            for language in ["en", "zh-Hans", "zh-Hant", "ja"] {
                XCTAssertNotEqual(NumiLocalized.lookup(key, locale: Locale(identifier: language)), key)
            }
            if benefit.availability == .preview {
                XCTAssertNotNil(benefit.availability.previewBadgeKey)
            }
        }
    }
}
