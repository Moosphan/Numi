import XCTest
import NumiCore
@testable import NumiAppUI

final class SettingsProfileTests: XCTestCase {
    override func setUp() {
        super.setUp()
        NumiAppUILocalization.registerBundle()
    }

    func testMilestoneIsDerivedFromCurrentRecordsAndPrioritizesActiveStreaks() {
        XCTAssertNil(LedgerMilestone(count: 0, streak: 0))
        XCTAssertEqual(LedgerMilestone(count: 1, streak: 1), .firstEntry)
        XCTAssertEqual(LedgerMilestone(count: 10, streak: 6), .entries(10))
        XCTAssertEqual(LedgerMilestone(count: 100, streak: 7), .streak(7))
        XCTAssertEqual(LedgerMilestone(count: 100, streak: 31), .streak(30))
        XCTAssertEqual(LedgerMilestone(count: 101, streak: 0), .entries(100))
    }

    func testEverySecondaryItemIsReachableExactlyOnce() {
        XCTAssertEqual(SettingsCategory.allCases.flatMap(\.items), SettingsItem.allCases)
    }

    func testShortcutSetupIsSearchableByPaymentSourceAndGesture() {
        for (language, word) in [("zh-Hans", "微信"), ("zh-Hans", "截屏"), ("zh-Hant", "支付寶"),
                                ("en", "back tap"), ("ja", "スクリーンショット")] {
            let search = SettingsSearch(query: word, available: SettingsItem.allCases, locale: Locale(identifier: language))
            XCTAssertTrue(search.items.contains(.quickSetup), word)
        }
    }

    func testSearchCoversLocalizedTitlesAndSummaries() {
        let cases = [
            ("zh-Hans", "主题", "数据管理"), ("en", "  tHEMe\n", "Data Management"),
            ("zh-Hant", "主題", "資料管理"), ("ja", "テーマ", "データ管理")
        ]
        for (code, theme, data) in cases {
            let locale = Locale(identifier: code)
            let results = SettingsSearch(query: theme, available: SettingsItem.allCases, locale: locale)
            XCTAssertEqual(results.items, [.theme])
            XCTAssertEqual(results.categories, [.appearance])
            XCTAssertEqual(SettingsSearch(query: data, available: [], locale: locale).categories, [.dataManagement])
        }
    }

    func testSearchRespectsAvailabilityAndUsesEnglishAliases() {
        let locale = Locale(identifier: "zh-Hans")
        func results(_ query: String) -> SettingsSearch {
            SettingsSearch(query: query, available: [.ai, .theme], locale: locale)
        }
        XCTAssertEqual(results("API Key").items, [.ai])
        XCTAssertEqual(results("Ｔｈｅｍｅ").items, [.theme])
        XCTAssertTrue(results("本地备份").items.isEmpty)
        XCTAssertTrue(results("unmatched").categories.isEmpty)
        XCTAssertTrue(results("unmatched").items.isEmpty)
        XCTAssertEqual(results("   ").categories, SettingsCategory.allCases)
        XCTAssertTrue(results("   ").items.isEmpty)
    }

    func testAvatarsHaveDistinctArtworkAndLocalizedNames() {
        XCTAssertEqual(Set(ProfileAvatar.allCases.map(\.scene.rawValue)).count, 4)
        for avatar in ProfileAvatar.allCases {
            XCTAssertNotNil(PicnicArt.bitmap("scene\(avatar.scene.rawValue)"))
            let key = "setting.profile.avatar." + avatar.rawValue
            for code in ["zh-Hans", "en", "zh-Hant", "ja"] {
                XCTAssertNotEqual(NumiLocalized.lookup(key, locale: Locale(identifier: code)), key)
            }
        }
    }
}
