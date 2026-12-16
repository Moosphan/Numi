import XCTest
import NumiCore
@testable import NumiAppUI

final class LedgerBackupTests: XCTestCase {
    private let daily = Ledger(name: "Daily", currencyCode: "CNY")
    private let trip = Ledger(name: "Trip", currencyCode: "JPY")
    private let category = Category(kind: .expense, name: "Food", icon: "food", sortOrder: 0)
    private let cash = Account(name: "Cash", type: .cash, balance: .zero(currencyCode: "CNY"))
    private let amount = Money(minorUnits: 1200, currencyCode: "CNY")
    private var ledger: BookkeepingSnapshot {
        BookkeepingSnapshot(ledgers: [daily, trip], categories: [category], accounts: [cash])
    }

    private func device() throws -> LedgerBackup {
        let name = "NumiBackupTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return LedgerBackup(defaults: defaults)
    }

    private func populated() throws -> LedgerBackup {
        let backup = try device()
        var templates = QuickTemplates()
        for name in ["Tea", "Coffee"] {
            let record = Transaction(type: .expense, amount: amount, categoryID: category.id,
                                     accountID: cash.id, ledgerID: daily.id, note: name)
            templates.save(record, name: name)
        }
        templates.values[0].fixed = false
        backup.defaults.set(templates.rawValue, forKey: "record.templates.v2")
        backup.defaults.set(try JSONEncoder().encode(["Cafe": category.id]), forKey: "wallet.classification")
        for book in [daily, trip] {
            let target = SavingsTarget(amount: Money(minorUnits: 5000, currencyCode: book.currencyCode),
                                       deadline: Date(), accountID: book.id == daily.id ? cash.id : nil,
                                       manual: Money(minorUnits: 800, currencyCode: book.currencyCode))
            backup.defaults.set(try JSONEncoder().encode(target), forKey: "savings." + book.id.uuidString)
        }
        return backup
    }

    func testJSONTransferPreservesTemplateOrderRulesAndGoalsWithoutDeviceSecrets() throws {
        let source = try populated()
        source.defaults.set(true, forKey: "widget.showAmounts")
        source.defaults.set("never-in-backup", forKey: "secret")
        let snapshot = try source.capture(ledger)
        let encoded = try JSONEncoder().encode(snapshot)
        XCTAssertFalse(String(decoding: encoded, as: UTF8.self).contains("never-in-backup"))
        let imported = try JSONDecoder().decode(BookkeepingSnapshot.self, from: encoded)
        let destination = try device()
        try destination.restore(imported) { XCTAssertTrue($0.transactions.isEmpty) }
        XCTAssertFalse(destination.defaults.bool(forKey: "widget.showAmounts"))
        let copy = try XCTUnwrap(destination.capture(ledger).backupPreferences)
        XCTAssertEqual(copy, snapshot.backupPreferences)
        XCTAssertEqual(copy.templates.map(\.name), ["Coffee", "Tea"])
        XCTAssertEqual(copy.templates.map(\.fixed), [false, true])
        XCTAssertEqual(copy.merchantRules, ["Cafe": category.id])
        XCTAssertEqual(copy.goals.map(\.ledgerID), [daily.id, trip.id])
        XCTAssertEqual(copy.goals[0].target.accountID, cash.id)
        XCTAssertEqual(copy.goals[1].target.manual.minorUnits, 800)
    }

    func testWishesSurviveLegacyRestoreAndRoundTripByLedger() throws {
        let backup = try populated()
        let a = Wish(ledgerID: daily.id, name: "Music", logo: .brand("qq-music"), amount: amount, deadline: Date())
        let b = Wish(ledgerID: daily.id, name: "Trip", logo: nil, amount: amount, deadline: Date())
        let paid = try XCTUnwrap(a.applying(amount)?.completed())
        let key = LedgerBackup.wishesKey(daily.id)
        backup.defaults.set(try JSONEncoder().encode([paid, b]), forKey: key)
        let snapshot = try backup.capture(ledger)
        let encoded = try JSONEncoder().encode(snapshot)
        let copy = try JSONDecoder().decode(BookkeepingSnapshot.self, from: encoded)
        let destination = try device()
        try destination.restore(copy) { _ in }
        XCTAssertEqual(try destination.capture(ledger).backupPreferences?.wishes, [paid, b])
        XCTAssertNil(destination.defaults.data(forKey: LedgerBackup.wishesKey(trip.id)))
        var old = copy
        old.backupPreferences?.wishes = nil
        let legacy = try JSONDecoder().decode(BookkeepingSnapshot.self, from: JSONEncoder().encode(old))
        try destination.restore(legacy) { _ in }
        XCTAssertEqual(try destination.capture(ledger).backupPreferences?.wishes, [paid, b])
        var invalid = copy
        invalid.backupPreferences?.wishes = [paid, paid]
        XCTAssertThrowsError(try destination.restore(invalid) { _ in XCTFail("invalid wishes") })
        invalid.backupPreferences?.wishes = []
        try destination.restore(invalid) { _ in }
        XCTAssertNil(destination.defaults.data(forKey: key))
    }

    func testEmptyClearsAndBothRecoveryFormatsUndoReplacement() throws {
        let device = try populated()
        let before = try device.capture(ledger)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let point = ImportRecoveryPointService(directory: dir)
        try point.save(before)
        let url = dir.appendingPathComponent("undo.numibackup")
        try BackupService.shared.protect(before, password: "test", at: url)
        guard case .success(let encrypted) = BackupService.shared.restoreBackup(from: url, password: "test") else {
            return XCTFail("Unable to read recovery copy")
        }
        var empty = ledger
        empty.backupPreferences = BackupPreferences()
        for original in [try point.load(), encrypted] {
            try device.restore(empty) { _ in }
            XCTAssertEqual(try device.capture(ledger).backupPreferences, BackupPreferences())
            try device.restore(original) { _ in }
            XCTAssertEqual(try device.capture(ledger).backupPreferences, before.backupPreferences)
        }
    }

    func testEncryptedRestoreKeepsBothHistoricalQuoteAndSettlementOverride() throws {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let card = Account(name: "Travel", type: .debitCard, balance: .zero(currencyCode: "USD"))
        let settled = Money(minorUnits: 8925, currencyCode: "CNY")
        let record = Transaction(type: .expense, amount: .init(minorUnits: 1250, currencyCode: "USD"),
                                 occurredAt: date, categoryID: category.id, accountID: card.id, ledgerID: daily.id,
                                 convertedAmountAtRecord: settled)
        let history = ExchangeRateHistory(snapshots: [
            .init(baseCode: "USD", rates: ["USD": 1, "CNY": 7], effectiveDate: date)
        ])
        let snapshot = BookkeepingSnapshot(ledgers: [daily], categories: [category], accounts: [card],
                                           transactions: [record], exchangeRateHistory: history)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".numibackup")
        defer { try? FileManager.default.removeItem(at: url) }
        try BackupService.shared.protect(snapshot, password: "test", at: url)
        guard case .success(let restored) = BackupService.shared.restoreBackup(from: url, password: "test") else {
            return XCTFail("Cannot restore encrypted snapshot")
        }
        XCTAssertEqual(restored.exchangeRateHistory, history)
        let restoredRecord = try XCTUnwrap(restored.transactions.first)
        XCTAssertEqual(LedgerConversion(restoredRecord, currencyCode: daily.currencyCode,
                                        history: restored.exchangeRateHistory), .fixed(settled))
    }

    func testLegacyFileAndFailedWritesLeavePreferencesUntouched() throws {
        let device = try populated()
        let before = try device.capture(ledger)
        let old = try JSONDecoder().decode(BookkeepingSnapshot.self, from: JSONEncoder().encode(ledger))
        XCTAssertNil(old.backupPreferences)
        try device.restore(old) { _ in }
        var incoming = ledger
        incoming.backupPreferences = BackupPreferences()
        XCTAssertThrowsError(try device.restore(incoming) { _ in throw CocoaError(.fileWriteOutOfSpace) })
        XCTAssertEqual(try device.capture(ledger).backupPreferences, before.backupPreferences)
    }

    func testDuplicateOrForeignSettingsAreRejectedBeforeWriting() throws {
        let device = try populated()
        var invalid = try device.capture(ledger)
        let goal = try XCTUnwrap(invalid.backupPreferences?.goals.first)
        invalid.backupPreferences?.goals.append(goal)
        XCTAssertThrowsError(try device.restore(invalid) { _ in XCTFail("Unexpected write") })
        invalid.backupPreferences?.goals = [.init(ledgerID: UUID(), target: goal.target)]
        XCTAssertThrowsError(try device.restore(invalid) { _ in XCTFail("Unexpected write") })
        device.defaults.set(Data("damaged".utf8), forKey: "wallet.classification")
        XCTAssertThrowsError(try device.capture(ledger))
    }

    func testOldPinsAreIncludedWithoutMutatingTheSource() throws {
        let device = try device()
        var source = ledger
        let entry = Transaction(type: .expense, amount: amount, categoryID: category.id,
                                accountID: cash.id, ledgerID: daily.id)
        source.transactions = [entry]
        device.defaults.set(entry.id.uuidString, forKey: "record.templatePins")
        let captured = try device.capture(source)
        XCTAssertEqual(captured.backupPreferences?.templates.map(\.id), [entry.id])
        XCTAssertEqual(device.defaults.string(forKey: "record.templatePins"), entry.id.uuidString)
        try device.restore(captured) { _ in }
        XCTAssertNil(device.defaults.string(forKey: "record.templatePins"))
    }

    func testReviewDistinguishesOlderFilesFromEmptySettingsAndRejectsDuplicateIDs() throws {
        let device = try populated()
        let current = try device.capture(ledger)
        let legacy = try RestoreReview(source: .json, incoming: ledger, current: current)
        XCTAssertNil(legacy.incoming.backupPreferences)
        var empty = ledger
        empty.backupPreferences = BackupPreferences()
        let encrypted = try RestoreReview(source: .encrypted, incoming: empty, current: current)
        XCTAssertNotNil(encrypted.incoming.backupPreferences)
        XCTAssertNotEqual(legacy.actionTitle, encrypted.actionTitle)
        empty.ledgers.append(daily)
        XCTAssertThrowsError(try RestoreReview(source: .json, incoming: empty, current: current))
        XCTAssertEqual(try device.capture(ledger).backupPreferences, current.backupPreferences)
    }

    func testReviewLabelsAreLocalized() {
        NumiAppUILocalization.registerBundle()
        for code in ["zh-Hans", "en", "zh-Hant", "ja"] {
            let locale = Locale(identifier: code)
            for key in ["review", "device", "file", "extras", "legacy", "jsonAction", "jsonWarning",
                        "invalidSettings", "duplicate"] {
                let fullKey = "nm.restore." + key
                let value = NumiLocalized.lookup(fullKey, locale: locale)
                XCTAssertFalse(value.isEmpty)
                XCTAssertNotEqual(value, fullKey)
            }
        }
    }
}
