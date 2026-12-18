import XCTest
import NumiCore

final class ShortcutRequestTests: XCTestCase {
    private let categories = [
        NumiCore.Category(kind: .expense, name: "Dining", builtInKey: "category.default.expense.dining", icon: "", sortOrder: 0),
        NumiCore.Category(kind: .expense, name: "Transport", builtInKey: "category.default.expense.transport", icon: "", sortOrder: 1),
        NumiCore.Category(kind: .income, name: "Salary", builtInKey: "category.default.income.salary", icon: "", sortOrder: 0),
        NumiCore.Category(kind: .expense, name: "猫砂", icon: "", sortOrder: 2)
    ]

    func testLocalExamples() throws {
        for input in ["午餐 28 元", "午飯28塊", "Lunch for 28", "ランチ２８", "猫砂28", "咖啡 28 CNY"] {
            let parsed = try XCTUnwrap(ShortcutRequest(input, currencyCode: "CNY", categories: categories).local)
            XCTAssertEqual(parsed.amount, 28)
            XCTAssertEqual(parsed.type, .expense)
        }
        for input in ["工资 8000", "薪資8000", "Salary 8000", "給料8000円"] {
            let parsed = try XCTUnwrap(ShortcutRequest(input, currencyCode: "JPY", categories: categories).local)
            XCTAssertEqual(parsed.amount, 8000)
            XCTAssertEqual(parsed.type, .income)
        }
    }

    func testDictationMerchantsAccountsAndPreciseFractions() throws {
        let cash = Account(name: "Cash", builtInKey: "account.default.cash", type: .cash, balance: .zero(currencyCode: "CNY"))
        let ledger = Ledger(name: "Daily", currencyCode: "CNY")
        for (phrase, units) in [("昨天用现金在瑞幸花了十八块五。", 1850), ("現金買了杯星巴克二十塊", 2000),
                                ("I spent 18.05 at Starbucks with cash", 1805), ("現金でスタバ 28", 2800),
                                ("用现金午餐0.05元", 5), ("咖啡28块5用现金", 2850), ("今天吃了午餐28块钱", 2800),
                                ("我用现金瑞幸18", 1800), ("午餐花了8元，现金", 800)] {
            let parsed = try XCTUnwrap(ShortcutRequest(phrase, currencyCode: "CNY", categories: categories).local, phrase)
            let draft = try ShortcutDraft(parsed: parsed, ledger: ledger, categories: categories, accounts: [cash])
            XCTAssertEqual(draft.amount.minorUnits, Int64(units), phrase)
            XCTAssertEqual(draft.categoryID, categories[0].id)
            XCTAssertEqual(draft.accountID, cash.id)
        }
        for phrase in ["咖啡十块五午餐22元", "咖啡1.2.3元", "咖啡一百二十八元", "咖啡18块5元", "咖啡2十元", "咖啡十八9元", "咖啡十零元"] {
            XCTAssertThrowsError(try ShortcutRequest(phrase, currencyCode: "CNY", categories: categories), phrase)
        }
    }

    func testRelativeDateAndFraction() throws {
        let now = Date()
        let parsed = try XCTUnwrap(ShortcutRequest("昨天 地铁 5.50", currencyCode: "CNY", categories: categories, now: now).local)
        XCTAssertEqual(parsed.occurredAt, Calendar.current.date(byAdding: .day, value: -1, to: now))
        XCTAssertEqual(parsed.amount, 5.5)
    }

    func testTransferExamplesAndPrivateDialog() throws {
        let ledger = Ledger(name: "Trip", currencyCode: "CNY")
        let accounts = [Account(name: "Cash", builtInKey: "account.default.cash", type: .cash, balance: .zero(currencyCode: "CNY")),
                        Account(name: "Bank Card", builtInKey: "account.default.bankCard", type: .debitCard, balance: .zero(currencyCode: "CNY"))]
        for example in ["现金转到银行卡 867 元", "現金轉到銀行卡 867", "Cash to Bank Card 867", "現金から銀行カードへ867"] {
            let parsed = try XCTUnwrap(ShortcutRequest(example, currencyCode: "CNY", categories: categories).local)
            let draft = try ShortcutDraft(parsed: parsed, ledger: ledger, categories: categories, accounts: accounts)
            XCTAssertEqual(draft.accountID, accounts[0].id)
            XCTAssertEqual(draft.targetID, accounts[1].id)
            XCTAssertFalse(draft.confirmation(hideAmount: true).contains("867"))
            XCTAssertTrue(draft.confirmation(hideAmount: false).contains("867"))
        }
    }

    func testAmbiguousAndUnsafeInput() throws {
        for input in ["午餐0", "午餐-1", "午餐 1.234", "午饭 28 晚饭 9", "午餐 5美元", "午餐 $5", "午餐 5円", "午餐 9999999999999999999999999", "午饭 .5"] {
            XCTAssertThrowsError(try ShortcutRequest(input, currencyCode: "CNY", categories: categories))
        }
        var hidden = categories[0]
        hidden.isHidden = true
        XCTAssertThrowsError(try ShortcutRequest("午饭5", currencyCode: "CNY", categories: [hidden]))
        XCTAssertThrowsError(try ShortcutRequest("午饭5", currencyCode: "CNY", categories: categories + [categories[0]]))
        XCTAssertThrowsError(try ShortcutRequest("ランチ5.5円", currencyCode: "JPY", categories: categories))
        let request = try ShortcutRequest("朋友聚会花了 25", currencyCode: "CNY", categories: categories)
        XCTAssertNil(request.local)
        XCTAssertThrowsError(try request.checkExternalResult(.init(type: .expense, amount: 250, categoryName: "Dining")))
    }
}
