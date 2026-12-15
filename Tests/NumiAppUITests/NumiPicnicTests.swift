import XCTest
import SwiftUI
import CoreText
import NumiCore
@testable import NumiAppUI

final class NumiPicnicTests: XCTestCase {
    func testAllBuiltInCategoriesAndControlAssetsResolve() throws {
        for category in NumiBuiltInCatalog.defaultExpenseCategories + NumiBuiltInCatalog.defaultIncomeCategories {
            let name = try XCTUnwrap(PicnicArt.categories[category.icon], category.icon)
            XCTAssertNotNil(PicnicArt.bitmap(name), name)
        }
        let names = ["orange", "flower", "meadow", "erase", "digitdot", "again", "batch"]
            + (0...3).map { "scene\($0)" } + (0...9).map { "digit\($0)" }
        for name in names + Array(PicnicArt.symbols.values) + (0...31).map({ "sticker\($0)" }) {
            XCTAssertNotNil(PicnicArt.bitmap(name), name)
        }
    }

    func testTabHasStraightSidesAndRoundedCorners() {
        let rect = CGRect(x: 0, y: 0, width: 116, height: 44)
        let contour = NumiPaperShape(radius: 9).path(in: rect)
        XCTAssertTrue(contour.contains(CGPoint(x: 8, y: 4)))
        XCTAssertFalse(contour.contains(CGPoint(x: 1, y: 1)))
        XCTAssertTrue(contour.contains(CGPoint(x: 2, y: 22)))
    }

    func testPaperEdgesStayStraightAndBorderStaysInside() {
        for size in [CGSize(width: 68, height: 38), CGSize(width: 330, height: 48), CGSize(width: 350, height: 236)] {
            let rect = CGRect(origin: CGPoint(x: 11, y: 24), size: size)
            for scale: CGFloat in [2, 3] {
                let path = NumiPaperShape(radius: 14).inset(by: 1 / scale).path(in: rect)
                let bounds = rect.insetBy(dx: 1 / scale, dy: 1 / scale)
                XCTAssertEqual(path.boundingRect.width, bounds.width, accuracy: 0.001)
                for fraction in [0.4, 0.5, 0.6] {
                    let x = bounds.minX + bounds.width * fraction
                    let y = bounds.minY + bounds.height * fraction
                    for edge in [bounds.minY + 0.01, bounds.maxY - 0.01] {
                        XCTAssertTrue(path.contains(CGPoint(x: x, y: edge)))
                    }
                    for edge in [bounds.minX + 0.01, bounds.maxX - 0.01] {
                        XCTAssertTrue(path.contains(CGPoint(x: edge, y: y)))
                    }
                }
            }
        }
    }

    func testBothFontWeightsResolveAndCoverMixedLabels() {
        XCTAssertTrue(NumiFont.registered)
        for name in NumiFont.faces {
            let font = CTFontCreateWithName(name as CFString, 18, nil)
            XCTAssertEqual(CTFontCopyPostScriptName(font) as String, name)
            let text = Array("记账明细分类管理计划设置我的预算银行卡記帳明細咖啡午餐→超市咖喱カフェありがとうNumi Pro−¥12,345.67".utf16)
            var glyphs = [CGGlyph](repeating: 0, count: text.count)
            XCTAssertTrue(CTFontGetGlyphsForCharacters(font, text, &glyphs, text.count))
        }
    }

    func testReducedMotionDisablesSprings() {
        XCTAssertNil(NumiMotion.feedback(reduce: true))
        XCTAssertNotNil(NumiMotion.feedback(reduce: false))
    }
}
