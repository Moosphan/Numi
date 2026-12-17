import XCTest
import NumiCore
@testable import NumiAppUI

final class PlanCategoryTests: XCTestCase {
    func testOnlyExactNamesAndCatalogBrandsSuggestVisibleExpenses() {
        let names = ["other", "shopping", "gaming", "entertainment", "subscription", "digital"]
        var categories = names.map { NumiCore.Category(kind: .expense, name: $0,
            builtInKey: "category.default.expense." + $0, icon: "", sortOrder: 0) }
        func match(_ name: String, _ logo: PlanLogo? = nil, installment: Bool = false) -> UUID? {
            PlanCategorySuggestion.resolve(name: name, logo: logo, installment: installment, categories: categories)
        }
        XCTAssertEqual(match("  Netflix "), categories[3].id)
        XCTAssertEqual(match("自定义", .brand("tencent-video")), categories[3].id)
        XCTAssertEqual(match("Netflix", .brand("taptap")), categories[2].id)
        XCTAssertEqual(match("Netf"), categories[4].id)
        XCTAssertEqual(match("Unknown", installment: true), categories[1].id)
        categories[3].isHidden = true
        XCTAssertEqual(match("Netflix"), categories[4].id)
        categories.removeAll()
        XCTAssertNil(match("Netflix"))
    }

    func testOldDataInheritsAndReceiptOnlyIncludesExactLedgerAndSource() throws {
        let ledger = Ledger(name: "Daily", currencyCode: "CNY")
        let amount = Money(minorUnits: 100, currencyCode: "CNY")
        let sub = Subscription(name: "Video", amount: amount, cycle: .monthly, nextBillingDate: Date())
        let old = try JSONDecoder().decode(Subscription.self, from: JSONEncoder().encode(sub))
        XCTAssertTrue(old.requiresConfirmation(global: true))
        XCTAssertFalse(old.requiresConfirmation(global: false))
        var record = Transaction(type: .expense, amount: amount, ledgerID: ledger.id)
        record.matchedPlan = sub.id
        var foreign = Transaction(type: .expense, amount: amount, ledgerID: UUID())
        foreign.matchedPlan = sub.id
        let receipt = try XCTUnwrap(PlanReceipt(record: record, subscriptions: [old], plans: [], periods: [],
                                                 ledgers: [ledger], records: [foreign, record]))
        XCTAssertEqual(receipt.records, [record])
        XCTAssertNil(receipt.occurrence)
        XCTAssertNil(PlanReceipt(record: record, subscriptions: [old], plans: [], periods: [], ledgers: [ledger,
            Ledger(name: "Second", currencyCode: "CNY")], records: [record]))
    }
}
