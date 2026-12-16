import XCTest
import ImageIO
import NumiCore
@testable import NumiAppUI

final class PlanLogoCatalogTests: XCTestCase {
    func testLocalizedBrandNamesAndImageFallback() throws {
        let brand = try XCTUnwrap(PlanLogoCatalog.byID["huawei"])
        XCTAssertEqual(brand.label(in: Locale(identifier: "en")), "Huawei")
        XCTAssertEqual(brand.label(in: Locale(identifier: "zh-Hans")), "华为")
        XCTAssertEqual(brand.label(in: Locale(identifier: "zh-Hant")), "華為")
        XCTAssertEqual(PlanLogoCatalog.search("華為").first?.id, brand.id)
        XCTAssertEqual(PlanLogoCatalog.search("HUAWEI").first?.id, brand.id)
        XCTAssertNil(PlanLogoBitmap.image(for: .brand("../catalog")))
        XCTAssertNil(PlanLogoBitmap.image(for: .image(Data("invalid".utf8))))
        XCTAssertNil(PlanLogoBitmap.image(for: .image(Data(count: 192 * 1024 + 1))))
        let photo = try PlanLogoImage.fromFile(XCTUnwrap(brand.url))
        XCTAssertNotNil(PlanLogoBitmap.image(for: photo))
    }

    func testProductSearchAndLegacyCategories() {
        for (query, id) in [("QQ", "qq"), ("抖音", "douyin"), ("微信", "wechat"),
                            ("QQ 音乐", "qq-music"), ("綠鑽", "qq-music"), ("黑胶 VIP", "netease-cloud-music"),
                            ("腾讯视频", "tencent-video"), ("微信读书", "weread"), ("崩铁", "honkai-star-rail"),
                            ("iQiYi", "iqiyi"), ("Tap Tap", "taptap"), ("UU 加速器", "netease-uu")] {
            let matches = PlanLogoCatalog.search(query)
            XCTAssertEqual(matches.first?.id, id, query)
        }
        XCTAssertEqual(PlanLogoCatalog.byID["spotify"]?.category, "music")
        XCTAssertEqual(PlanLogoCatalog.byID["steam"]?.category, "games")
        XCTAssertEqual(PlanLogoCatalog.byID["tiktok-light"]?.category, "live")
        XCTAssertEqual(PlanLogoCatalog.byID["apple-light"]?.category, "gear")
        XCTAssertFalse(PlanLogoCatalog.search("QQ音乐").contains { $0.id == "qq" })
        XCTAssertFalse(PlanLogoCatalog.search("腾讯视频").contains { $0.id == "tencent" })
        XCTAssertFalse(PlanLogoCatalog.search("微信读书").contains { $0.id == "wechat" })
    }

    func testOfflineCatalogAndAliases() throws {
        let all = PlanLogoCatalog.brands
        XCTAssertGreaterThanOrEqual(all.count, 225)
        XCTAssertEqual(PlanLogoCatalog.byID.count, all.count)
        XCTAssertEqual(PlanLogoCatalog.categories.count, 12)
        NumiAppUILocalization.registerBundle()
        for category in PlanLogoCatalog.categories {
            let key = "logo.category." + category
            for language in ["zh-Hans", "zh-Hant", "en", "ja"] {
                XCTAssertNotEqual(NumiLocalized.lookup(key, locale: Locale(identifier: language)), key)
            }
        }
        XCTAssertEqual(PlanLogoCatalog.search(" B站 ").first?.id, "bilibili")
        XCTAssertEqual(PlanLogoCatalog.search("网易云").first?.id, "netease-cloud-music")
        XCTAssertEqual(PlanLogoCatalog.search("SpOtIfY").first?.id, "spotify")
        XCTAssertNil(PlanLogoCatalog.byID["../catalog"])
        for brand in all {
            XCTAssertNotNil(PlanLogoBitmap.image(for: .brand(brand.id)))
            let url = try XCTUnwrap(brand.url, brand.id)
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil), brand.id)
            let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil), brand.id)
            XCTAssertEqual(image.width, 144)
            XCTAssertEqual(image.height, 144)
        }
    }
}
