import XCTest
import NumiCore

final class LedgerOverviewTests: XCTestCase {
    let a = Ledger(name: "Home", currencyCode: "CNY")
    let b = Ledger(name: "Travel", currencyCode: "USD")
    let bank = UUID(), cash = UUID()
    let day = Date(timeIntervalSince1970: 1_730_000_000)
    func money(_ value: Int64, _ code: String = "CNY") -> Money {
        Money(minorUnits: value, currencyCode: code)
    }
    func input(_ rows: [Transaction], ledgers: [Ledger]? = nil, account: UUID? = nil, accounts: [Account] = []) -> LedgerOverview.Input {
        let rates = [7.0, 8.0].enumerated().map { i, rate in
            ExchangeRateSnapshot(baseCode: "USD", rates: ["USD": 1, "CNY": rate],
                                 effectiveDate: day.addingTimeInterval(Double(i * 100)))
        }
        return .init(ledgers: ledgers ?? [a, b], records: rows, accounts: accounts, rates: .init(snapshots: rates),
                     interval: DateInterval(start: day, duration: 100), accountID: account, currency: "CNY",
                     asOf: day.addingTimeInterval(120), revision: 1)
    }

    func testSelectionRefundArchiveAndDateBoundaries() throws {
        var archived = b
        archived.archivedAt = day
        let purchase = Transaction(type: .expense, amount: money(800), occurredAt: day, accountID: cash, ledgerID: a.id)
        let refund = Transaction(type: .income, amount: money(300), occurredAt: day, accountID: bank, ledgerID: a.id,
                                 refundOfTransactionID: purchase.id)
        let salary = Transaction(type: .income, amount: money(500, "USD"), occurredAt: day, accountID: bank, ledgerID: b.id)
        var loan = salary
        loan.loanID = salary.id
        let rows = [purchase, refund, purchase, salary,
            Transaction(type: .expense, amount: money(900), occurredAt: day, ledgerID: a.id, reimbursementID: UUID()),
            Transaction(type: .income, amount: money(111), occurredAt: day.addingTimeInterval(100), ledgerID: a.id)]
        let value = LedgerOverview(input(rows, ledgers: [archived, a, a]))
        XCTAssertEqual(value.defaultSelection, [a.id])
        XCTAssertEqual(value.combined(value.defaultSelection)?.balance, money(-500))
        let combined = try XCTUnwrap(value.combined([a.id, b.id]))
        XCTAssertEqual(combined.balance, money(3000))
        XCTAssertEqual(combined.recordCount, 3)
        XCTAssertEqual(LedgerOverview(input(rows, account: bank)).combined([a.id, b.id])?.balance, money(3800))
        XCTAssertEqual(LedgerOverview(input([loan])).combined([b.id])?.recordCount, 0)
        XCTAssertNil(value.combined([]))
        XCTAssertNil(value.combined([a.id, UUID()]))
    }

    func testTransfersAndExplicitWalletLegsAreExcludedButUnrelatedEqualPaymentsSurvive() throws {
        let debit = Transaction(type: .expense, amount: money(200), occurredAt: day, accountID: bank, ledgerID: b.id)
        let credit = Transaction(type: .income, amount: money(200), occurredAt: day, accountID: cash, ledgerID: b.id)
        var transfer = Transaction(type: .transfer, amount: money(200), occurredAt: day.addingTimeInterval(-1),
                                   accountID: bank, targetAccountID: cash, ledgerID: a.id)
        transfer.walletDebit = debit.id
        transfer.walletCredit = credit.id
        let same = Transaction(type: .expense, amount: money(200), occurredAt: day, accountID: bank, ledgerID: b.id)
        let internalMove = Transaction(type: .transfer, amount: money(100, "EUR"), occurredAt: day, ledgerID: b.id)
        let report = LedgerOverview(input([debit, credit, transfer, internalMove, same, transfer]))
        XCTAssertEqual(report.combined([b.id])?.expense, money(200))
        XCTAssertEqual(report.combined([a.id, b.id])?.recordCount, 1)
        XCTAssertEqual(report.combined([a.id, b.id])?.income, money(0))
    }

    func testHistoricalAndFixedAmountsAndSharedAccountsUseTheirOwnDates() throws {
        let rows = [
            Transaction(type: .expense, amount: money(100, "USD"), occurredAt: day, ledgerID: b.id),
            Transaction(type: .expense, amount: money(100, "USD"), occurredAt: day, ledgerID: a.id,
                        convertedAmountAtRecord: money(710))]
        let card = Account(name: "Card", type: .creditCard, balance: money(-100, "USD"))
        let ignored = Account(name: "Private", type: .cash, balance: money(500), isIncludedInAssets: false)
        let source = input(rows, accounts: [card, ignored, card])
        let report = LedgerOverview(source)
        XCTAssertEqual(report.combined(report.defaultSelection)?.expense, money(1410))
        XCTAssertEqual(report.assets.total, money(-800))
        XCTAssertEqual(report.assets.includedAccountCount, 1)
        XCTAssertEqual(LedgerOverview(source, currency: "USD").combined([a.id, b.id])?.expense, money(200, "USD"))
    }

    func testMissingRateAndOverflowNeverProducePartialTotals() {
        let row = Transaction(type: .expense, amount: money(1), occurredAt: day, ledgerID: a.id)
        for amount in [money(100, "EUR"), money(.max)] {
            let other = Transaction(type: .expense, amount: amount, occurredAt: day, ledgerID: b.id)
            let report = LedgerOverview(input([row, other]))
            XCTAssertEqual(report.combined([a.id])?.expense, money(1))
            XCTAssertNil(report.combined([a.id, b.id]))
        }
    }

    func testSourceCurrencyRemainsAvailableWhenBothBooksUseTheSameBase() {
        let other = Ledger(name: "Studio", currencyCode: "CNY")
        let card = Account(name: "Card", type: .debitCard, balance: money(1200, "EUR"))
        let row = Transaction(type: .expense, amount: card.balance, occurredAt: day, accountID: card.id, ledgerID: other.id)
        let source = input([row], ledgers: [a, other], accounts: [card])
        let original = LedgerOverview(source)
        XCTAssertEqual(original.availableCurrencies, ["CNY", "EUR"])
        XCTAssertEqual(original.assets.unavailableAccountCount, 1)
        XCTAssertNil(original.combined(original.defaultSelection))
        let euro = LedgerOverview(source, currency: "EUR")
        XCTAssertEqual(euro.combined(euro.defaultSelection)?.expense, card.balance)
        XCTAssertEqual(euro.assets.unavailableAccountCount, 0)
        XCTAssertEqual(euro.assets.total, card.balance)
    }

    func testWalletReferenceMustMatchAmountAccountAndDirection() {
        let reference = UUID()
        var transfer = Transaction(type: .transfer, amount: money(1250), occurredAt: day,
                                   accountID: bank, targetAccountID: cash, ledgerID: a.id)
        transfer.walletDebit = reference
        func leg(_ amount: Int64, _ account: UUID, _ type: TransactionType) -> Transaction {
            var row = Transaction(type: type, amount: money(amount), occurredAt: day, accountID: account, ledgerID: b.id)
            if type == .income { row.walletCredit = reference } else { row.walletDebit = reference }
            return row
        }
        let records = [leg(1250, bank, .expense), leg(1250, cash, .expense), leg(1200, bank, .expense),
                       leg(1250, bank, .income), transfer]
        let value = LedgerOverview(input(records)).combined([b.id])
        XCTAssertEqual(value?.expense, money(2450))
        XCTAssertEqual(value?.income, money(1250))
        XCTAssertEqual(value?.recordCount, 3)
    }
}
