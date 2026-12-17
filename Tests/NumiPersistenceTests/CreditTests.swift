import XCTest
import NumiCore
import NumiPersistence

final class CreditTests: XCTestCase {
    private let calendar = Calendar(identifier: .gregorian)
    private func date(_ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2024, month: month, day: day, hour: hour))!
    }

    private func money(_ units: Int64) -> Money { Money(minorUnits: units, currencyCode: "CNY") }

    func testLeapMonthFullClosingDayRefundsAndMinimum() throws {
        var card = Account(name: "白条", type: .liability, balance: money(-10500))
        card.creditTerms = CreditTerms(limit: money(20000), minimum: money(5000), closingDay: 31, paymentDay: 10, remind: true)
        let old = Transaction(type: .expense, amount: money(10000), occurredAt: date(2, 29, 23), accountID: card.id)
        let fresh = Transaction(type: .expense, amount: money(4000), occurredAt: date(3, 1), accountID: card.id)
        let rows = [old, fresh,
                    Transaction(type: .income, amount: money(500), occurredAt: date(3, 2), accountID: card.id, refundOfTransactionID: fresh.id),
                    Transaction(type: .income, amount: money(1000), occurredAt: date(3, 2), accountID: card.id, refundOfTransactionID: old.id),
                    Transaction(type: .transfer, amount: money(2000), occurredAt: date(3, 3), targetAccountID: card.id)]
        let bill = try XCTUnwrap(CreditStatement(account: card, records: rows, now: date(3, 4), calendar: calendar))
        XCTAssertEqual(bill.issuedRows, [old])
        XCTAssertEqual(bill.start, date(2, 1, 0))
        XCTAssertEqual(bill.close, date(2, 29, 0))
        XCTAssertEqual(bill.billed, money(7000))
        XCTAssertEqual(bill.minimum, money(2000))
        XCTAssertEqual(bill.unbilled, money(3500))
        XCTAssertEqual(bill.available, money(9500))
        XCTAssertEqual(bill.reminders(after: date(3, 4), calendar: calendar), [date(3, 10, 9), date(4, 10, 9)])
        XCTAssertEqual(bill.reminders(after: date(3, 10), calendar: calendar), [date(4, 10, 9)])
    }

    func testMonthEndDueNeverCoincidesWithClosingDay() throws {
        var card = Account(name: "花呗", type: .creditCard, balance: money(500))
        card.creditTerms = CreditTerms(limit: money(5000), minimum: money(0), closingDay: 30, paymentDay: 31, remind: true)
        let bill = try XCTUnwrap(CreditStatement(account: card, records: [], now: date(3, 1), calendar: calendar))
        XCTAssertEqual(bill.due, date(3, 31, 0))
        XCTAssertEqual(bill.used, money(0))
        XCTAssertEqual(bill.available, money(5000))
        XCTAssertTrue(bill.reminders(after: date(3, 1)).isEmpty)
        card.balance = money(.min)
        XCTAssertNil(CreditStatement(account: card, records: []))
    }

    @MainActor func testPaymentIsTransferAndRestoresThroughBackup() throws {
        let store = try SwiftDataBookkeepingStore(inMemory: true)
        try store.seedDefaultsIfNeeded()
        let ledger = try XCTUnwrap(store.defaultLedger())
        let source = try XCTUnwrap(store.accounts.first)
        let card = try store.createAccount(name: "花呗", type: .liability, balance: money(-10000))
        let terms = CreditTerms(limit: money(50000), minimum: money(2000), closingDay: 10, paymentDay: 20, remind: true)
        XCTAssertThrowsError(try store.configureCredit(id: source.id, terms: terms))
        try store.configureCredit(id: card.id, terms: terms)
        func pay(_ value: Int64) throws -> Transaction {
            try store.repayCredit(cardID: card.id, from: source.id, amount: money(value), ledgerID: ledger.id, note: "payment")
        }
        let row = try pay(1500)
        XCTAssertEqual(row.type, .transfer)
        XCTAssertEqual(try store.creditRecords(card.id), [row])
        XCTAssertThrowsError(try pay(8501))
        XCTAssertThrowsError(try pay(0))
        XCTAssertEqual(store.accounts.first { $0.id == card.id }?.balance, money(-8500))
        XCTAssertEqual(store.accounts.first { $0.id == source.id }?.balance, money(-1500))
        let bytes = try JSONEncoder().encode(store.exportSnapshot())
        try store.importSnapshot(JSONDecoder().decode(BookkeepingSnapshot.self, from: bytes))
        XCTAssertEqual(store.accounts.first { $0.id == card.id }?.creditTerms, terms)
        _ = try pay(8500)
        XCTAssertEqual(try store.creditReminders()[card.id], [])
        try store.softDeleteTransaction(id: row.id)
        XCTAssertEqual(store.accounts.first { $0.id == card.id }?.balance, money(-1500))
    }
}
