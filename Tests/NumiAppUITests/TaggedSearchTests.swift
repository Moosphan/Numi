import XCTest
import NumiCore
import CoreGraphics
@testable import NumiAppUI

final class TaggedSearchTests: XCTestCase {
    func testUnionAcrossCategoriesCountsEachMatchOnceAndIncludesLinkedRefund() async throws {
        let ledger = UUID()
        func amount(_ n: Int64) -> Money { Money(minorUnits: n, currencyCode: "CNY") }
        var food = Transaction(type: .expense, amount: amount(1200), categoryID: UUID(), ledgerID: ledger)
        food.tags = ["Paris", "Work"]
        food.proofCount = 1
        var cab = Transaction(type: .expense, amount: amount(2200), categoryID: UUID(), ledgerID: ledger)
        cab.tags = ["work"]
        let refund = Transaction(type: .income, amount: amount(200), ledgerID: ledger, refundOfTransactionID: food.id)
        let unrelated = Transaction(type: .expense, amount: amount(400), ledgerID: ledger)
        let rows = [food, cab, refund, unrelated].map {
            TransactionSearchRow(transaction: $0, fallbackCategoryName: "", fallbackIconName: "", fallbackSubtitle: nil)
        }
        var filter = TransactionSearchFilter()
        filter.tags = ["paris", "Work"]
        var request = TransactionSearchRequest(rows: rows, filter: filter, accounts: [], categories: [],
                                               hideAmounts: false, locale: .current, currency: "CNY")
        let union = try await request.resultsWithSummary()
        XCTAssertEqual(union.matches.map(\.id), [food.id, cab.id, refund.id])
        guard case .totals(let summary) = union.summary else { return XCTFail() }
        XCTAssertEqual(summary.expense, amount(3200))
        request.filter.needsProof = true
        let proof = try await request.results()
        XCTAssertEqual(proof.map(\.id), [food.id])
        request.filter = TransactionSearchFilter(query: "#Paris")
        request.hideAmounts = true
        let hidden = try await request.resultsWithSummary()
        XCTAssertEqual(hidden.matches.map(\.id), [food.id, refund.id])
        XCTAssertEqual(hidden.summary, .hidden)
        XCTAssertEqual(RecordTags.suggestions([food, cab]), ["Paris", "Work"])
    }

    func testStoredCriteriaAndRollingDate() throws {
        let now = Date()
        var filter = TransactionSearchFilter(query: "coffee", type: .expense, minimumAmount: .init(minorUnits: 123, currencyCode: "CNY"))
        filter.tags = ["Trip"]
        filter.needsProof = true
        filter.shortcut = .week
        filter.dateInterval = filter.shortcut?.interval(now: now)
        filter.netSpendingThrough = now
        let saved = SavedSearch(id: UUID(), name: "Trip", filter: filter)
        let copy = try JSONDecoder().decode(SavedSearch.self, from: JSONEncoder().encode(saved))
        XCTAssertNil(copy.resolve(now: now, hidden: true))
        let later = now.addingTimeInterval(12 * 86400)
        let next = try XCTUnwrap(copy.resolve(now: later, hidden: false))
        XCTAssertEqual(next.dateInterval, filter.shortcut?.interval(now: later))
        XCTAssertEqual(next.netSpendingThrough, later)
        XCTAssertEqual(next.tags, filter.tags)
        XCTAssertTrue(next.needsProof)
        XCTAssertNotEqual(SavedSearch.key(UUID()), SavedSearch.key(UUID()))
    }

    func testPDFImportAllOrNothingAndImageConversion() async throws {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 200, height: 300)
        let pdf = try XCTUnwrap(CGContext(consumer: XCTUnwrap(CGDataConsumer(data: data)), mediaBox: &box, nil))
        for _ in 0..<2 {
            pdf.beginPDFPage(nil)
            pdf.fill(CGRect(x: 5, y: 5, width: 40, height: 60))
            pdf.endPDFPage()
        }
        pdf.closePDF()
        let pages = try await ProofImporter.pages(data as Data, slots: 2)
        XCTAssertEqual(pages.count, 2)
        try RecordProof.validate(pages)
        let image = try await ProofImporter.pages(pages[0], slots: 1)
        try RecordProof.validate(image)
        for bad in [data as Data, Data("invalid".utf8)] {
            do { _ = try await ProofImporter.pages(bad, slots: 1); XCTFail() } catch RecordProof.Failure.invalid {}
        }
    }
}
