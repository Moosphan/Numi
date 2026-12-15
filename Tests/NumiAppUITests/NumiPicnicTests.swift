import XCTest
import SwiftUI
import CoreText
import NumiCore
@testable import NumiAppUI

final class NumiPicnicTests: XCTestCase {
    func testAllBuiltInCategoriesAndControlAssetsResolve() throws {
        for category in NumiBuiltInCatalog.defaultExpenseCategories + NumiBuiltInCatalog.defaultIncomeCategories {
            let name = try XCTUnwrap(PicnicArt.categories[category.icon], category.icon)
            XCTAssertEqual(PicnicArt.artwork(for: category.icon, category: true), name)
            XCTAssertNotNil(PicnicArt.bitmap(name), name)
        }
        let names = ["orange", "flower", "meadow", "erase", "digitdot", "again", "batch"]
            + (0...3).map { "scene\($0)" } + (0...9).map { "digit\($0)" }
        for name in names + Array(PicnicArt.symbols.values) + (0...31).map({ "sticker\($0)" }) {
            XCTAssertNotNil(PicnicArt.bitmap(name), name)
        }
    }

    func testCategoryAndControlArtworkUseTheirOwnNamespace() {
        XCTAssertEqual(PicnicArt.artwork(for: "acai-bowl"), "sticker0")
        XCTAssertEqual(PicnicArt.artwork(for: "book", category: true), "sticker11")
        XCTAssertEqual(PicnicArt.artwork(for: "book"), "sticker28")
        XCTAssertEqual(PicnicArt.artwork(for: "wallet.pass", category: true), "sticker22")
        XCTAssertNil(PicnicArt.artwork(for: "custom.category", category: true))
    }

    func testDirectionalPairsMirrorTheSameStroke() throws {
        for (left, right) in [("stepLeft", "stepRight"), ("prev", "next")] {
            let a = try XCTUnwrap(PicnicArt.bitmap(left))
            let b = try XCTUnwrap(PicnicArt.bitmap(right))
            XCTAssertEqual(a.width, b.width)
            XCTAssertEqual(a.height, b.height)
            XCTAssertTrue(PicnicArt.templateNames.isSuperset(of: [left, right]))
            func alpha(_ image: CGImage) throws -> [UInt8] {
                let context = try XCTUnwrap(CGContext(data: nil, width: image.width, height: image.height,
                    bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
                let data = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
                return (0..<(image.width * image.height)).map { data[$0 * 4 + 3] }
            }
            let lhs = try alpha(a)
            let rhs = try alpha(b)
            XCTAssertTrue(lhs.contains { $0 > 200 })
            for start in stride(from: 0, to: lhs.count, by: a.width) {
                let row = start..<(start + a.width)
                XCTAssertTrue(lhs[row].elementsEqual(rhs[row].reversed()), left)
            }
        }
    }

    func testPicnicChoicesAndDynamicSymbols() throws {
        let slugs = PicnicArt.categoryChoices
        XCTAssertEqual(slugs.first, "money")
        let choices = try slugs.map { try XCTUnwrap(PicnicArt.categories[$0]) }
        XCTAssertEqual(Set(choices), Set(PicnicArt.categories.values))
        XCTAssertEqual(choices.count, Set(choices).count)
        let accounts: [AccountType] = [.cash, .debitCard, .creditCard, .wechat, .alipay, .virtual, .liability, .other]
        let icons = try accounts.map { try XCTUnwrap(PicnicArt.symbols[$0.picnicSymbol]) }
        XCTAssertEqual(Set(icons).count, accounts.count)
        let dynamic = SettingsCategory.allCases.map(\.iconName) + [
            "faceid", "touchid", "key.fill", "clock.arrow.circlepath", "arrow.triangle.2.circlepath",
            "checkmark.icloud", "icloud.slash", "wifi", "wifi.slash", "antenna.radiowaves.left.and.right",
            "checkmark.circle.fill", "minus.circle.fill", "pin", "pin.fill", "play.circle", "pause.circle"
        ]
        for key in dynamic { XCTAssertNotNil(PicnicArt.symbols[key], key) }
        XCTAssertNotEqual(PicnicArt.symbols["pin"], PicnicArt.symbols["pin.fill"])
        XCTAssertNotEqual(PicnicArt.symbols["arrow.left.arrow.right"], PicnicArt.symbols["repeat"])
        XCTAssertEqual(PicnicArt.symbols["chevron.left"], "prev")
        XCTAssertEqual(PicnicArt.symbols["chevron.right"], "next")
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
            let text = Array("糯米手绘糯米手繪手描き记账明细分类管理计划设置我的预算银行卡記帳明細咖啡午餐→超市咖喱カフェありがとうNumi Pro−¥12,345.67".utf16)
            var glyphs = [CGGlyph](repeating: 0, count: text.count)
            XCTAssertTrue(CTFontGetGlyphsForCharacters(font, text, &glyphs, text.count))
        }
    }

    func testReducedMotionDisablesSprings() {
        XCTAssertNil(NumiMotion.feedback(reduce: true))
        XCTAssertNotNil(NumiMotion.feedback(reduce: false))
    }
}
