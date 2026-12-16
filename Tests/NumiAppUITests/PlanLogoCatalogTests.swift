import XCTest
import ImageIO
@testable import NumiAppUI

final class PlanLogoCatalogTests: XCTestCase {
    func testLocalizedBrandNamesAndImageFallback() throws {
        let brand = try XCTUnwrap(PlanLogoCatalog.byID["huawei"])
        XCTAssertEqual(brand.label(in: Locale(identifier: "en")), "Huawei")
        XCTAssertEqual(brand.label(in: Locale(identifier: "zh-Hans")), "华为")
        XCTAssertEqual(brand.label(in: Locale(identifier: "zh-Hant")), "華為")
        XCTAssertTrue(brand.matches("華為"))
        XCTAssertTrue(brand.matches("HUAWEI"))
        XCTAssertNil(PlanLogoBitmap.image(for: .brand("../catalog")))
        XCTAssertNil(PlanLogoBitmap.image(for: .image(Data("invalid".utf8))))
        XCTAssertNil(PlanLogoBitmap.image(for: .image(Data(count: 192 * 1024 + 1))))
        let photo = try PlanLogoImage.fromFile(XCTUnwrap(brand.url))
        XCTAssertNotNil(PlanLogoBitmap.image(for: photo))
    }

    func testOfflineCatalogAndAliases() throws {
        let all = PlanLogoCatalog.brands
        XCTAssertGreaterThanOrEqual(all.count, 140)
        XCTAssertEqual(PlanLogoCatalog.byID.count, all.count)
        XCTAssertEqual(PlanLogoCatalog.categories.count, 9)
        XCTAssertTrue(PlanLogoCatalog.byID["bilibili"]?.matches(" B站 ") == true)
        XCTAssertTrue(PlanLogoCatalog.byID["netease-cloud-music"]?.matches("网易云") == true)
        XCTAssertTrue(PlanLogoCatalog.byID["spotify"]?.matches("SpOtIfY") == true)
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
