import XCTest
@testable import NumiCore

final class MoneyInputStateTests: XCTestCase {
    func testEvaluatesSimpleAddition() throws {
        var state = MoneyInputState(currencyCode: "CNY")

        ["1", "2", "+", "3", "="].forEach { state.apply(.token($0)) }

        XCTAssertEqual(try state.money().formatted(), "¥15.00")
        XCTAssertEqual(state.displayText, "15")
    }

    func testDeleteRemovesLastDigit() throws {
        var state = MoneyInputState(currencyCode: "CNY")

        ["1", "2", "3"].forEach { state.apply(.token($0)) }
        state.apply(.delete)

        XCTAssertEqual(state.displayText, "12")
        XCTAssertEqual(try state.money().formatted(), "¥12.00")
    }

    func testIgnoresExtraFractionDigit() throws {
        var state = MoneyInputState(currencyCode: "CNY")

        ["1", ".", "2", "3", "4"].forEach { state.apply(.token($0)) }

        XCTAssertEqual(state.displayText, "1.23")
        XCTAssertEqual(try state.money().formatted(), "¥1.23")
    }

    func testCanStartFromExistingMoneyForEditing() throws {
        let state = MoneyInputState(money: Money(minorUnits: 3_450, currencyCode: "CNY"))

        XCTAssertEqual(state.displayText, "34.50")
        XCTAssertEqual(try state.money(), Money(minorUnits: 3_450, currencyCode: "CNY"))
    }
}

extension MoneyInputStateTests {
    func testEditingLargeAmountsKeepsAllDigits() throws {
        for code in ["CNY", "JPY"] {
            let amount = Money(minorUnits: Int64.max, currencyCode: code)
            XCTAssertEqual(try MoneyInputState(money: amount).money(), amount)
        }
    }
}

extension MoneyInputStateTests {
    func testPendingCalculationCannotSaveOnlyTheLastOperand() throws {
        var input = MoneyInputState(currencyCode: "CNY")
        ["1","2","+","3","-","2"].forEach { input.apply(.token($0)) }
        XCTAssertEqual(input.expression, "15 − 2")
        XCTAssertEqual(try input.money().minorUnits, 1300)
        input.apply(.token("="))
        XCTAssertEqual(input.expression, "13")
    }

    func testNoFractionsInYenAndIncompleteExpressionIsNotSaved() throws {
        var input = MoneyInputState(currencyCode: "JPY")
        ["1",".","3","+"].forEach { input.apply(.token($0)) }
        XCTAssertThrowsError(try input.money())
        input.apply(.delete)
        XCTAssertEqual(try input.money().minorUnits, 13)
    }
}
