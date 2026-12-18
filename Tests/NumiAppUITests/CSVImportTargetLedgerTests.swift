import XCTest
@testable import NumiAppUI
@testable import NumiCore

final class CSVImportTargetLedgerTests: XCTestCase {
    func testResolvesTheCurrentLedgerInsteadOfTheFirstExportedLedger() {
        let firstLedger = Ledger(name: "Personal", currencyCode: "CNY")
        let currentLedger = Ledger(name: "Travel", currencyCode: "USD")

        let resolved = CSVImportTargetLedger.resolve(
            currentLedgerID: currentLedger.id,
            from: [firstLedger, currentLedger]
        )

        XCTAssertEqual(resolved, currentLedger)
    }

    func testFallsBackToTheFirstLedgerWhenTheCurrentLedgerIsUnavailable() {
        let fallbackLedger = Ledger(name: "Personal", currencyCode: "CNY")

        let resolved = CSVImportTargetLedger.resolve(
            currentLedgerID: UUID(),
            from: [fallbackLedger]
        )

        XCTAssertEqual(resolved, fallbackLedger)
    }

    func testAnArchivedTargetDoesNotSilentlyRedirectToAnotherLedger() {
        let home = Ledger(name: "Home", currencyCode: "CNY")
        var trip = Ledger(name: "Trip", currencyCode: "CNY")
        trip.archivedAt = Date()
        XCTAssertNil(CSVImportTargetLedger.resolve(currentLedgerID: trip.id, from: [trip, home]))
        XCTAssertEqual(CSVImportTargetLedger.resolve(currentLedgerID: nil, from: [trip, home]), home)
    }
}
