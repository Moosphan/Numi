import XCTest
import ImageIO
@testable import NumiAppUI

final class PlanLogoCatalogTests: XCTestCase {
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
            let url = try XCTUnwrap(brand.url, brand.id)
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil), brand.id)
            let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil), brand.id)
            XCTAssertEqual(image.width, 144)
            XCTAssertEqual(image.height, 144)
        }
    }
}
