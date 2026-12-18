import SwiftUI
import NumiCore

struct GrowthStorage {
    let defaults: UserDefaults
    static func key(_ id: UUID) -> String { "growth.journal.v1." + id.uuidString }

    func read(_ ledger: UUID) throws -> GrowthJournal? {
        guard let raw = defaults.data(forKey: Self.key(ledger)) else { return nil }
        let journal = try JSONDecoder().decode(GrowthJournal.self, from: raw)
        guard journal.id == ledger, journal.valid else { throw SnapshotImportValidationError.invalidBackupPreferences }
        return journal
    }

    func save(_ journal: GrowthJournal) throws {
        guard journal.valid else { throw SnapshotImportValidationError.invalidBackupPreferences }
        defaults.set(try JSONEncoder().encode(journal), forKey: Self.key(journal.id))
    }
}

/// The app provides value types, never a SwiftData context. Work is scoped to the
/// visible ledger and cancelled when the owning view's load key changes.
public struct GrowthInput: Sendable {
    let ledger: Ledger
    let rows: [NumiCore.Transaction]
    let rates: ExchangeRateHistory
    let budget: BudgetSetting?
    let subscriptions: [Subscription]
    let plans: [InstallmentPlan]
    let categories: [NumiCore.Category]
    let periods: [InstallmentPeriod]

    public init(ledger: Ledger, rows: [NumiCore.Transaction], rates: ExchangeRateHistory,
                budgets: [BudgetSetting], subscriptions: [Subscription], plans: [InstallmentPlan],
                periods: [InstallmentPeriod], categories: [NumiCore.Category] = []) {
        self.categories = categories
        self.ledger = ledger
        self.rows = rows
        self.rates = rates
        budget = budgets.first { $0.ledgerID == ledger.id && $0.period == .month && $0.isEnabled
            && $0.isGeneral }
        self.subscriptions = subscriptions
        self.plans = plans
        self.periods = periods
    }

    func facts(now: Date, wishes: [Wish]) -> GrowthFacts {
        GrowthFacts(ledger: ledger, transactions: rows, wishes: wishes, history: rates, budget: budget,
                    subscriptions: subscriptions, plans: plans, periods: periods, categories: categories, now: now, calendar: .current)
    }
}

@MainActor @Observable public final class GrowthCoordinator {
    public var presented = false {
        didSet { if !presented { opensMailbox = false } }
    }
    private(set) var opensMailbox = false

    func openMailbox() {
        opensMailbox = true
        presented = true
    }

    private(set) var diary: GrowthDiary?
    private(set) var failed = false
    // The album keeps its pending award after the home banner expires.
    private(set) var unlocked: String? {
        didSet {
            highlightDeadline = unlocked == nil ? nil : ContinuousClock.now.advanced(by: .seconds(5))
        }
    }
    private(set) var highlightDeadline: ContinuousClock.Instant?
    var retry = 0
    private var generation = 0
    private var owner: UUID?
    private var pending: [GrowthAction] = []
    private let storage: GrowthStorage

    public init(defaults: UserDefaults = .standard) { storage = GrowthStorage(defaults: defaults) }

    public func send(_ action: GrowthAction) {
        guard var next = diary else {
            if owner != nil && !failed { pending.append(action) }
            return
        }
        next.apply(action)
        guard next.journal != diary?.journal else { return }
        do { try publish(next, stored: diary?.journal) } catch { failed = true }
    }

    func acknowledge() { unlocked = nil }

    private func publish(_ next: GrowthDiary, stored: GrowthJournal?) throws {
        if next.journal != stored { try storage.save(next.journal) }
        if let before = diary, let award = GrowthBadge.all.first(where: {
            next.journal.awards[$0.id] != nil && before.journal.awards[$0.id] == nil
        }) { unlocked = award.id }
        diary = next
        failed = false
    }

    func refresh(id: UUID?, theme: String, load: () async throws -> GrowthInput) async {
        generation += 1
        let request = generation
        if owner != id {
            if owner != nil { presented = false }
            owner = id
            diary = nil
            unlocked = nil
            pending = []
        }
        failed = false
        guard let id else { return }
        do {
            let input = try await load()
            try Task.checkCancellation()
            guard request == generation, input.ledger.id == id else { return }
            let wishData = storage.defaults.data(forKey: LedgerBackup.wishesKey(id))
            let stored = try storage.read(id)
            let work = Task.detached(priority: .utility) {
                try Task.checkCancellation()
                let wishes = try LedgerBackup.decodeWishes(wishData, for: id)
                let facts = input.facts(now: Date(), wishes: wishes)
                try Task.checkCancellation()
                var result = GrowthDiary(facts: facts, journal: stored ?? GrowthJournal(ledgerID: id))
                result.apply(.theme(theme))
                return result
            }
            var result = try await withTaskCancellationHandler(operation: { try await work.value },
                                                               onCancel: { work.cancel() })
            try Task.checkCancellation()
            guard request == generation, owner == id else { return }
            // Keep actions made while the read was in flight, including changes from a restore.
            let latest = try storage.read(id)
            if latest != stored {
                result = GrowthDiary(facts: result.facts, journal: latest ?? GrowthJournal(ledgerID: id))
                result.apply(.theme(theme))
            }
            for action in pending { result.apply(action) }
            try publish(result, stored: latest)
            pending = []
        } catch {
            if !Task.isCancelled && request == generation { failed = true }
        }
    }

    public func quietDays(for ledgerID: UUID) -> Set<Int> {
        guard let diary, diary.journal.id == ledgerID else { return [] }
        return diary.journal.quietDays
    }

    public func widget(ledgerID: UUID?, now: Date) -> WidgetSnapshot.Growth? {
        guard let diary, diary.journal.id == ledgerID, !failed,
              diary.facts.calendar.isDate(now, inSameDayAs: diary.facts.today) else { return nil }
        return .init(days: diary.days.count, active: diary.active, badges: diary.journal.awards.count,
                     stage: diary.stage)
    }
}

private struct GrowthKey: EnvironmentKey {
    static let defaultValue: GrowthCoordinator? = nil
}
extension EnvironmentValues {
    var growth: GrowthCoordinator? {
        get { self[GrowthKey.self] }
        set { self[GrowthKey.self] = newValue }
    }
}

private struct GrowthHost: ViewModifier {
    let model: GrowthCoordinator
    let ledgerID: UUID?
    let revision: Int
    let load: () async throws -> GrowthInput
    let refreshWidget: () -> Void
    @AppStorage var wishes: Data
    @Environment(\.scenePhase) private var phase
    @ObservedObject private var theme = NumiThemeController.shared
    @State private var tick = 0

    private struct Key: Equatable {
        let id: UUID?
        let revision: Int
        let tick: Int
        let retry: Int
        let wishes: Data
    }

    func body(content: Content) -> some View {
        let key = Key(id: ledgerID, revision: revision, tick: tick, retry: model.retry, wishes: wishes)
        return content
            .environment(\.growth, model.diary == nil || model.diary?.journal.id == ledgerID ? model : nil)
            .numiSheet(isPresented: Binding(get: {
                model.presented && ledgerID != nil && model.diary?.journal.id == ledgerID
            }, set: { model.presented = $0 })) {
                if let ledgerID { GrowthCenter(model: model, ledger: ledgerID) }
            }
            .task(id: key) {
                await model.refresh(id: ledgerID, theme: theme.theme.id, load: load)
            }
            .onChange(of: theme.theme.id) { _, value in model.send(.theme(value)) }
            .onChange(of: phase) { _, value in if value == .active { tick += 1 } }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in tick += 1 }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in tick += 1 }
            .onChange(of: model.widget(ledgerID: ledgerID, now: Date())) { _, _ in refreshWidget() }
    }
}

public extension View {
    func numiGrowth(_ model: GrowthCoordinator, ledgerID: UUID?, revision: Int,
                    load: @escaping () async throws -> GrowthInput, refreshWidget: @escaping () -> Void) -> some View {
        let key = ledgerID.map(LedgerBackup.wishesKey) ?? "growth.empty"
        return modifier(GrowthHost(model: model, ledgerID: ledgerID, revision: revision, load: load,
                                   refreshWidget: refreshWidget, wishes: AppStorage(wrappedValue: Data(), key)))
    }
}
