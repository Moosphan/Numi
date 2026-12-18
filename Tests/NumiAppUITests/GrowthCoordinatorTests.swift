import XCTest
import NumiCore
@testable import NumiAppUI

final class GrowthCoordinatorTests: XCTestCase {
    private let ledger = Ledger(name: "Local", currencyCode: "CNY")
    private let other = Ledger(name: "Other", currencyCode: "CNY")

    private func defaults() throws -> UserDefaults {
        let name = "NumiGrowthTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return defaults
    }

    private func input(_ book: Ledger, empty: Bool = false) -> GrowthInput {
        let entry = Transaction(type: .expense, amount: Money(minorUnits: 200, currencyCode: "CNY"),
                                ledgerID: book.id, note: "not-for-the-journal")
        return GrowthInput(ledger: book, rows: empty ? [] : [entry], rates: .init(), budgets: [],
                           subscriptions: [], plans: [], periods: [])
    }

    @MainActor func testReadStatePinsAndProgressSurviveRelaunchAndSwitch() async throws {
        let defaults = try defaults()
        let model = GrowthCoordinator(defaults: defaults)
        await model.refresh(id: ledger.id, theme: "warm") { self.input(self.ledger) }
        XCTAssertNil(model.unlocked)
        model.send(.read("welcome0"))
        model.send(.goal(3))
        model.send(.pin("hello"))
        let saved = try XCTUnwrap(model.diary?.journal)
        XCTAssertEqual(saved.pins, ["hello"])
        XCTAssertTrue(saved.letters.first?.read == true)
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(saved), as: UTF8.self).contains("not-for-the-journal"))
        await model.refresh(id: other.id, theme: "warm") { self.input(self.other, empty: true) }
        XCTAssertEqual(model.diary?.unread, 0)
        XCTAssertEqual(model.diary?.journal.weeklyGoal, 7)
        XCTAssertNil(model.widget(ledgerID: ledger.id, now: Date()))
        let reopened = GrowthCoordinator(defaults: defaults)
        await reopened.refresh(id: ledger.id, theme: "warm") { self.input(self.ledger) }
        XCTAssertEqual(reopened.diary?.journal, saved)
        XCTAssertNil(reopened.unlocked)
    }

    @MainActor func testBadgeNoticeSurvivesRefreshWithoutRestartingAndClearsOnLedgerSwitch() async throws {
        let model = GrowthCoordinator(defaults: try defaults())
        await model.refresh(id: ledger.id, theme: "warm") { self.input(self.ledger, empty: true) }
        model.send(.quiet(true))
        let deadline = try XCTUnwrap(model.highlightDeadline)
        XCTAssertEqual(model.unlocked, "pause")
        await model.refresh(id: ledger.id, theme: "warm") { self.input(self.ledger, empty: true) }
        XCTAssertEqual(model.highlightDeadline, deadline)
        model.openMailbox()
        await model.refresh(id: other.id, theme: "warm") { self.input(self.other, empty: true) }
        XCTAssertNil(model.highlightDeadline)
        XCTAssertNil(model.unlocked)
        XCTAssertFalse(model.presented)
        XCTAssertFalse(model.opensMailbox)
    }

    @MainActor func testUnreadableSettingsAreNotOverwrittenAndReloadCanRecover() async throws {
        let defaults = try defaults()
        let key = GrowthStorage.key(ledger.id)
        let bad = Data([0xff])
        defaults.set(bad, forKey: key)
        let model = GrowthCoordinator(defaults: defaults)
        await model.refresh(id: ledger.id, theme: "warm") { self.input(self.ledger) }
        XCTAssertTrue(model.failed)
        XCTAssertNil(model.widget(ledgerID: ledger.id, now: Date()))
        XCTAssertEqual(defaults.data(forKey: key), bad)
        defaults.removeObject(forKey: key)
        await model.refresh(id: ledger.id, theme: "warm") { self.input(self.ledger) }
        XCTAssertFalse(model.failed)
        XCTAssertNotNil(model.widget(ledgerID: ledger.id, now: Date()))
    }

    func testCompleteBackupAndLegacyRestoration() throws {
        let backup = LedgerBackup(defaults: try defaults())
        let storage = GrowthStorage(defaults: backup.defaults)
        let snapshot = BookkeepingSnapshot(ledgers: [ledger, other], categories: [], accounts: [])
        let facts = GrowthFacts(ledger: ledger, transactions: [], now: Date(), calendar: .current)
        var diary = GrowthDiary(facts: facts, journal: GrowthJournal(ledgerID: ledger.id))
        diary.apply(.quiet(true))
        diary.apply(.goal(5))
        diary.apply(.decorate(.cushion))
        diary.apply(.reviewed)
        try storage.save(diary.journal)
        let captured = try backup.capture(snapshot)
        let encoded = try NumiJSONExporter.exportSnapshot(from: captured)
        let copy = try NumiJSONExporter.importSnapshot(from: encoded)
        let destination = LedgerBackup(defaults: try defaults())
        let reader = GrowthStorage(defaults: destination.defaults)
        try destination.restore(copy) { _ in }
        XCTAssertEqual(try reader.read(ledger.id), diary.journal)
        XCTAssertNil(try reader.read(other.id))
        var old = copy
        old.backupPreferences?.journals = nil
        try destination.restore(old) { _ in }
        XCTAssertEqual(try reader.read(ledger.id), diary.journal)
        old.backupPreferences?.journals = [diary.journal, diary.journal]
        XCTAssertThrowsError(try destination.restore(old) { _ in XCTFail("Duplicate journal") })
        old.backupPreferences?.journals = []
        try destination.restore(old) { _ in }
        XCTAssertNil(try reader.read(ledger.id))
    }

    func testCompanionCatalog() {
        NumiAppUILocalization.registerBundle()
        var keys = RoomDecoration.allCases.map { "companion.item." + $0.rawValue }
        for mood in GrowthMood.allCases {
            keys.append("companion.mood." + mood.rawValue)
            if let mark = mood.mark { XCTAssertNotNil(PicnicArt.bitmap(mark)) }
        }
        for kind in GrowthMemory.Kind.allCases {
            keys += ["companion.memory." + kind.rawValue, "companion.story." + kind.rawValue]
        }
        for kind in GrowthChallenge.Kind.allCases {
            keys += ["companion.task." + kind.rawValue, "companion.how." + kind.rawValue]
        }
        for language in NumiBuiltInCatalog.supportedLanguageCodes {
            for key in keys { XCTAssertNotEqual(NumiLocalized.lookup(key, locale: Locale(identifier: language)), key) }
        }
    }

    func testEveryBadgeHasArtworkAndFourTranslations() {
        NumiAppUILocalization.registerBundle()
        XCTAssertEqual(GrowthBadge.all.count, 36)
        XCTAssertNotNil(PicnicArt.bitmap("diary"))
        XCTAssertEqual(Set(GrowthBadge.all.map(\.id)).count, 36)
        for badge in GrowthBadge.all {
            XCTAssertNotNil(PicnicArt.bitmap(GrowthArt.badge(badge.id)))
            for language in NumiBuiltInCatalog.supportedLanguageCodes {
                for prefix in ["badge.", "story."] {
                    let key = prefix + badge.id
                    XCTAssertNotEqual(NumiLocalized.lookup(key, locale: Locale(identifier: language)), key)
                }
            }
        }
    }

    func testAllPlantStagesAndHarvestAreLedgerScoped() throws {
        let now = Date()
        let price = Money(minorUnits: 100, currencyCode: "CNY")
        var wish = Wish(ledgerID: ledger.id, name: "Trip", logo: nil, amount: price, deadline: now)
        XCTAssertEqual(WishPlant.phase(wish), 0)
        for (index, change) in [10, 15, 25, 25, 25].enumerated() {
            wish = try XCTUnwrap(wish.applying(Money(minorUnits: Int64(change), currencyCode: "CNY"), at: now))
            XCTAssertEqual(WishPlant.phase(wish), index + 1)
        }
        let less = try XCTUnwrap(wish.applying(Money(minorUnits: -75, currencyCode: "CNY"), at: now))
        XCTAssertEqual(WishPlant.phase(less), 2)
        let paid = try XCTUnwrap(wish.completed())
        let facts = GrowthFacts(ledger: ledger, transactions: [], wishes: [paid], now: now, calendar: .current)
        let result = GrowthDiary(facts: facts, journal: GrowthJournal(ledgerID: ledger.id))
        XCTAssertEqual(result.journal.keepsakes[wish.id], 1)
        let after = GrowthFacts(ledger: ledger, transactions: [], now: now, calendar: .current)
        XCTAssertEqual(GrowthDiary(facts: after, journal: result.journal).journal.keepsakes[wish.id], 1)
    }
}
