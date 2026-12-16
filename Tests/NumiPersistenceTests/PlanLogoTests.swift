import XCTest
import NumiCore
@testable import NumiPersistence

final class PlanLogoTests: XCTestCase {
    @MainActor
    func testLogosSurviveReopeningBillingAndEncryptedRestore() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("logos.store")
        let file = folder.appendingPathComponent("backup")
        let data = try XCTUnwrap(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="))
        do {
            let store = try SwiftDataBookkeepingStore(storeURL: url)
            try store.seedDefaultsIfNeeded()
            let ledger = try XCTUnwrap(store.ledgers.first)
            let amount = Money(minorUnits: 1200, currencyCode: ledger.currencyCode)
            var sub = Subscription(ledgerID: ledger.id, name: "Music", amount: amount, cycle: .monthly, nextBillingDate: Date())
            var plan = InstallmentPlan(ledgerID: ledger.id, name: "TV", totalAmount: amount,
                                       feePerPeriod: .zero(currencyCode: ledger.currencyCode), periodCount: 3, firstPaymentDate: Date())
            sub.logo = .brand("spotify")
            plan.logo = .image(data)
            try store.createSubscription(sub)
            try store.createInstallmentPlan(plan)
            XCTAssertTrue(try store.skipNextSubscriptionBilling(id: sub.id))
        }
        let reopened = try SwiftDataBookkeepingStore(storeURL: url)
        try BackupService.shared.protect(reopened.exportSnapshot(), password: "sample", at: file)
        guard case .success(let restored) = BackupService.shared.restoreBackup(from: file, password: "sample") else { return XCTFail() }
        let copy = try SwiftDataBookkeepingStore(inMemory: true)
        try copy.importSnapshot(restored)
        var sub = try XCTUnwrap(copy.subscriptions.first)
        var plan = try XCTUnwrap(copy.installmentPlans.first)
        XCTAssertEqual(sub.logo, .brand("spotify"))
        XCTAssertEqual(plan.logo, .image(data))
        sub.logo = .image(data)
        plan.logo = .brand("apple-light")
        try copy.updateSubscription(sub)
        try copy.updateInstallmentPlan(plan)
        XCTAssertEqual(copy.subscriptions.first?.logo, .image(data))
        XCTAssertEqual(copy.installmentPlans.first?.logo, .brand("apple-light"))
        sub.logo = nil
        plan.logo = nil
        try copy.updateSubscription(sub)
        try copy.updateInstallmentPlan(plan)
        XCTAssertNil(copy.subscriptions.first?.logo)
        XCTAssertNil(copy.installmentPlans.first?.logo)
        XCTAssertEqual(copy.installmentPeriods.count, 3)
    }

    func testLegacyPlansWithoutLogosDecode() throws {
        let amount = Money(minorUnits: 250, currencyCode: "CNY")
        let sub = Subscription(name: "Music", amount: amount, cycle: .monthly, nextBillingDate: Date())
        let plan = InstallmentPlan(name: "Phone", totalAmount: amount, feePerPeriod: .zero(currencyCode: "CNY"),
                                   periodCount: 2, firstPaymentDate: Date())
        XCTAssertNil(try JSONDecoder().decode(Subscription.self, from: JSONEncoder().encode(sub)).logo)
        XCTAssertNil(try JSONDecoder().decode(InstallmentPlan.self, from: JSONEncoder().encode(plan)).logo)
    }
}
