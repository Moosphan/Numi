import Foundation
import SwiftData
import NumiCore

@Model
final class LedgerEntity {
    @Attribute(.unique) var id: UUID
    var name: String
    var builtInKey: String?
    var currencyCode: String
    var sortOrder: Int?
    var archivedAt: Date?

    init(id: UUID, name: String, builtInKey: String? = nil, currencyCode: String) {
        self.id = id
        self.name = name
        self.builtInKey = builtInKey
        self.currencyCode = currencyCode
    }
}

@Model
final class CategoryEntity {
    @Attribute(.unique) var id: UUID
    var kindRawValue: String
    var name: String
    var builtInKey: String?
    var icon: String
    var isHidden: Bool
    var sortOrder: Int

    init(id: UUID, kind: CategoryKind, name: String, builtInKey: String? = nil, icon: String, isHidden: Bool, sortOrder: Int) {
        self.id = id
        self.kindRawValue = kind.rawValue
        self.name = name
        self.builtInKey = builtInKey
        self.icon = icon
        self.isHidden = isHidden
        self.sortOrder = sortOrder
    }
}

@Model
final class AccountEntity {
    var creditData: Data?
    var checkData: Data?
    @Attribute(.unique) var id: UUID
    var name: String
    var builtInKey: String?
    var typeRawValue: String
    var balanceMinorUnits: Int64
    var currencyCode: String
    var isIncludedInAssets: Bool
    var isHidden: Bool

    init(
        id: UUID,
        name: String,
        builtInKey: String? = nil,
        type: AccountType,
        balance: Money,
        isIncludedInAssets: Bool,
        isHidden: Bool
    ) {
        self.id = id
        self.name = name
        self.builtInKey = builtInKey
        self.typeRawValue = type.rawValue
        self.balanceMinorUnits = balance.minorUnits
        self.currencyCode = balance.currencyCode
        self.isIncludedInAssets = isIncludedInAssets
        self.isHidden = isHidden
    }
}

@Model
final class TransactionEntity {
    var tagText: String?
    var proofCount: Int?
    var proofBytes: Int?
    @Attribute(.externalStorage) var proofData: Data?
    var loanID: UUID?
    var loanDue: Date?
    var loanReminder: Bool?
    var walletCredit: UUID?
    var splitID: UUID?
    var walletDebit: UUID?
    var matchedPlan: UUID?
    var planDueDate: Date?
    // Local undo marker only. Periods own their live transaction link.
    var deletedPeriodID: UUID?
    var pendingRefund: Bool?
    var refundCategoryID: UUID?
    @Attribute(.unique) var id: UUID
    var typeRawValue: String
    var amountMinorUnits: Int64
    var currencyCode: String
    var occurredAt: Date
    var categoryID: UUID?
    var accountID: UUID?
    var targetAccountID: UUID?
    var ledgerID: UUID
    var note: String
    var reimbursementID: UUID?
    var refundOfTransactionID: UUID?
    var convertedAmountMinorUnits: Int64?
    var convertedCurrencyCode: String?
    var isSoftDeleted: Bool

    init(
        id: UUID,
        type: TransactionType,
        amount: Money,
        occurredAt: Date,
        categoryID: UUID?,
        accountID: UUID?,
        targetAccountID: UUID?,
        ledgerID: UUID,
        note: String,
        reimbursementID: UUID? = nil,
        refundOfTransactionID: UUID? = nil,
        convertedAmountAtRecord: Money? = nil,
        isSoftDeleted: Bool
    ) {
        self.id = id
        self.typeRawValue = type.rawValue
        self.amountMinorUnits = amount.minorUnits
        self.currencyCode = amount.currencyCode
        self.occurredAt = occurredAt
        self.categoryID = categoryID
        self.accountID = accountID
        self.targetAccountID = targetAccountID
        self.ledgerID = ledgerID
        self.note = note
        self.reimbursementID = reimbursementID
        self.refundOfTransactionID = refundOfTransactionID
        self.convertedAmountMinorUnits = convertedAmountAtRecord?.minorUnits
        self.convertedCurrencyCode = convertedAmountAtRecord?.currencyCode
        self.isSoftDeleted = isSoftDeleted
    }
}

@Model
final class BudgetSettingEntity {
    var cycleData: Data?
    @Attribute(.unique) var id: UUID
    var periodRawValue: String
    var amountMinorUnits: Int64
    var currencyCode: String
    var isEnabled: Bool
    var isRolloverEnabled: Bool = false
    var ledgerID: UUID
    var categoryID: UUID?
    var accountID: UUID?

    init(
        id: UUID,
        period: BudgetPeriod,
        amount: Money,
        isEnabled: Bool,
        isRolloverEnabled: Bool = false,
        ledgerID: UUID,
        categoryID: UUID? = nil,
        accountID: UUID? = nil
    ) {
        self.id = id
        self.periodRawValue = period.rawValue
        self.amountMinorUnits = amount.minorUnits
        self.currencyCode = amount.currencyCode
        self.isEnabled = isEnabled
        self.isRolloverEnabled = isRolloverEnabled
        self.ledgerID = ledgerID
        self.categoryID = categoryID
        self.accountID = accountID
    }
}

@Model
final class SubscriptionEntity {
    var logoData: Data?
    var ledgerID: UUID?
    @Attribute(.unique) var id: UUID
    var name: String
    var amountMinorUnits: Int64
    var currencyCode: String
    var cycleRawValue: String
    var customIntervalValue: Int?
    var customIntervalUnitRawValue: String?
    var originalBillingDay: Int?
    var confirmationOverride: Bool?
    var termsData: Data?
    var categoryID: UUID?
    var accountID: UUID?
    var nextBillingDate: Date
    var isEnabled: Bool
    var note: String

    init(id: UUID, name: String, amountMinorUnits: Int64, currencyCode: String, cycleRawValue: String, customIntervalValue: Int? = nil, customIntervalUnitRawValue: String? = nil, categoryID: UUID?, accountID: UUID?, nextBillingDate: Date, isEnabled: Bool, note: String) {
        self.id = id
        self.name = name
        self.amountMinorUnits = amountMinorUnits
        self.currencyCode = currencyCode
        self.cycleRawValue = cycleRawValue
        self.customIntervalValue = customIntervalValue
        self.customIntervalUnitRawValue = customIntervalUnitRawValue
        self.categoryID = categoryID
        self.accountID = accountID
        self.nextBillingDate = nextBillingDate
        self.isEnabled = isEnabled
        self.note = note
    }
}

@Model
final class InstallmentPlanEntity {
    var logoData: Data?
    var ledgerID: UUID?
    @Attribute(.unique) var id: UUID
    var name: String
    var totalAmountMinorUnits: Int64
    var currencyCode: String
    var feePerPeriodMinorUnits: Int64
    var periodCount: Int
    var firstPaymentDate: Date
    var accountID: UUID?
    var categoryID: UUID?
    var note: String

    init(id: UUID, name: String, totalAmountMinorUnits: Int64, currencyCode: String, feePerPeriodMinorUnits: Int64, periodCount: Int, firstPaymentDate: Date, accountID: UUID?, categoryID: UUID?, note: String) {
        self.id = id
        self.name = name
        self.totalAmountMinorUnits = totalAmountMinorUnits
        self.currencyCode = currencyCode
        self.feePerPeriodMinorUnits = feePerPeriodMinorUnits
        self.periodCount = periodCount
        self.firstPaymentDate = firstPaymentDate
        self.accountID = accountID
        self.categoryID = categoryID
        self.note = note
    }
}

@Model
final class InstallmentPeriodEntity {
    @Attribute(.unique) var id: UUID
    var planID: UUID
    var periodIndex: Int
    var dueDate: Date
    var isRecorded: Bool
    var isPaid: Bool
    var isSkipped: Bool
    var transactionID: UUID?

    init(id: UUID, planID: UUID, periodIndex: Int, dueDate: Date, isRecorded: Bool, isPaid: Bool, isSkipped: Bool = false, transactionID: UUID?) {
        self.id = id
        self.planID = planID
        self.periodIndex = periodIndex
        self.dueDate = dueDate
        self.isRecorded = isRecorded
        self.isPaid = isPaid
        self.isSkipped = isSkipped
        self.transactionID = transactionID
    }
}

@MainActor
public final class SwiftDataBookkeepingStore: ObservableObject {
    @Published public private(set) var changeRevision = 0

    private let container: ModelContainer
    private let context: ModelContext

    public init(inMemory: Bool = false, enableCloudSync: Bool = false) throws {
        let configuration: ModelConfiguration
        if inMemory {
            configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        } else if enableCloudSync {
            configuration = ModelConfiguration(
                "NumiCloud",
                cloudKitDatabase: .private("iCloud.com.local.Numi")
            )
        } else {
            configuration = ModelConfiguration(isStoredInMemoryOnly: false, cloudKitDatabase: .none)
        }
        self.container = try ModelContainer(
            for: LedgerEntity.self,
            CategoryEntity.self,
            AccountEntity.self,
            TransactionEntity.self,
            BudgetSettingEntity.self,
            SubscriptionEntity.self,
            RecurringEntity.self,
            InstallmentPlanEntity.self,
            InstallmentPeriodEntity.self,
            configurations: configuration
        )
        self.context = ModelContext(container)
    }

    public init(storeURL: URL) throws {
        let configuration = ModelConfiguration(url: storeURL, cloudKitDatabase: .none)
        self.container = try ModelContainer(
            for: LedgerEntity.self,
            CategoryEntity.self,
            AccountEntity.self,
            TransactionEntity.self,
            BudgetSettingEntity.self,
            SubscriptionEntity.self,
            RecurringEntity.self,
            InstallmentPlanEntity.self,
            InstallmentPeriodEntity.self,
            configurations: configuration
        )
        self.context = ModelContext(container)
    }

    public var ledgers: [Ledger] {
        fetchLedgerEntities().map(\.domainModel)
    }

    public var categories: [NumiCore.Category] {
        fetchCategoryEntities().map(\.domainModel)
    }

    public var accounts: [Account] {
        fetchAccountEntities().map(\.domainModel)
    }

    public var visibleTransactions: [Transaction] {
        fetchTransactionEntities(includeDeleted: false).map(\.domainModel)
    }

    public var allTransactions: [Transaction] {
        fetchTransactionEntities(includeDeleted: true).map(\.domainModel)
    }

    /// Invalidates view-derived data after another process, such as an App Intent,
    /// writes to the same persistent store.
    public func refreshFromExternalChanges() {
        context.processPendingChanges()
        changeRevision += 1
        objectWillChange.send()
    }

    public var budgetSettings: [BudgetSetting] {
        fetchBudgetSettingEntities().map(\.domainModel)
    }

    public func seedDefaultsIfNeeded(currencyCode: String = "CNY") throws {
        guard fetchLedgerEntities().isEmpty,
              fetchCategoryEntities().isEmpty,
              fetchAccountEntities().isEmpty
        else {
            // 已有数据，执行账本迁移
            try migrateTransactionsToLedgerIfNeeded()
            try backfillBuiltInKeysIfNeeded()
            return
        }

        let defaultLedger = LedgerEntity(
            id: UUID(),
            name: NumiLocalized.string("ledger.default.name"),
            builtInKey: NumiBuiltInCatalog.defaultLedgerKey,
            currencyCode: currencyCode
        )
        context.insert(defaultLedger)
        for (index, item) in Self.defaultExpenseCategories().enumerated() {
            context.insert(CategoryEntity(id: UUID(), kind: .expense, name: item.name, builtInKey: item.key, icon: item.icon, isHidden: false, sortOrder: index))
        }
        for (index, item) in Self.defaultIncomeCategories().enumerated() {
            context.insert(CategoryEntity(id: UUID(), kind: .income, name: item.name, builtInKey: item.key, icon: item.icon, isHidden: false, sortOrder: index))
        }
        context.insert(AccountEntity(
            id: UUID(),
            name: NumiLocalized.string("account.default.cash"),
            builtInKey: "account.default.cash",
            type: .cash,
            balance: .zero(currencyCode: currencyCode),
            isIncludedInAssets: true,
            isHidden: false
        ))
        context.insert(AccountEntity(
            id: UUID(),
            name: NumiLocalized.string("account.default.bankCard"),
            builtInKey: "account.default.bankCard",
            type: .debitCard,
            balance: .zero(currencyCode: currencyCode),
            isIncludedInAssets: true,
            isHidden: false
        ))
        try save()
    }

    /// 将旧数据中 ledgerID 不匹配任何已有账本的交易和预算迁移到默认账本
    private func migrateTransactionsToLedgerIfNeeded() throws {
        let books = try context.fetch(FetchDescriptor<LedgerEntity>()).map(\.domainModel)
        let existingLedgerIDs = Set(books.map(\.id))
        guard let defaultLedgerID = books.activeLedgers.first?.id else { return }

        var needsSave = false

        // 迁移交易
        let allTxs = fetchTransactionEntities(includeDeleted: true)
        for tx in allTxs where !existingLedgerIDs.contains(tx.ledgerID) {
            tx.ledgerID = defaultLedgerID
            needsSave = true
        }

        // 迁移预算
        let allBudgets = fetchBudgetSettingEntities()
        for budget in allBudgets where !existingLedgerIDs.contains(budget.ledgerID) {
            budget.ledgerID = defaultLedgerID
            needsSave = true
        }

        if needsSave {
            try save()
            changeRevision += 1
            objectWillChange.send()
        }
    }

    private func backfillBuiltInKeysIfNeeded() throws {
        var needsSave = false

        for ledger in fetchLedgerEntities() where ledger.builtInKey == nil {
            if let key = NumiBuiltInCatalog.builtInLedgerKey(name: ledger.name) {
                ledger.builtInKey = key
                needsSave = true
            }
        }

        for category in fetchCategoryEntities() where category.builtInKey == nil {
            if let key = NumiBuiltInCatalog.builtInCategoryKey(name: category.name, icon: category.icon) {
                category.builtInKey = key
                needsSave = true
            }
        }

        for account in fetchAccountEntities() where account.builtInKey == nil {
            let type = AccountType(rawValue: account.typeRawValue) ?? .other
            if let key = NumiBuiltInCatalog.builtInAccountKey(name: account.name, type: type) {
                account.builtInKey = key
                needsSave = true
            }
        }

        if needsSave {
            try save()
            changeRevision += 1
            objectWillChange.send()
        }
    }

    @discardableResult
    public func createCategory(
        kind: CategoryKind,
        name: String,
        icon: String,
        isHidden: Bool = false
    ) throws -> NumiCore.Category {
        let existing = fetchCategoryEntities().filter { $0.kindRawValue == kind.rawValue }
        let maxOrder = existing.map(\.sortOrder).max() ?? 0
        let entity = CategoryEntity(
            id: UUID(),
            kind: kind,
            name: name,
            icon: icon,
            isHidden: isHidden,
            sortOrder: maxOrder + 1
        )
        context.insert(entity)
        try save()
        changeRevision += 1
        objectWillChange.send()
        return entity.domainModel
    }

    public func deleteCategory(id: UUID) throws {
        guard let entity = fetchCategoryEntities().first(where: { $0.id == id }) else { return }
        context.delete(entity)
        try save()
        changeRevision += 1
        objectWillChange.send()
    }

    // MARK: - Subscriptions

    /// A failed read must not be mistaken for deletion of all reminder choices.
    public func reminderPlans() throws -> (subscriptions: [Subscription], plans: [InstallmentPlan], periods: [InstallmentPeriod]) {
        let subscriptions = try context.fetch(FetchDescriptor<SubscriptionEntity>()).map(\.domainModel)
        let plans = try context.fetch(FetchDescriptor<InstallmentPlanEntity>()).map(\.domainModel)
        let periods = try context.fetch(FetchDescriptor<InstallmentPeriodEntity>()).map(\.domainModel)
        return (subscriptions, plans, periods)
    }

    public var recurringRules: [RecurringRule] {
        ((try? context.fetch(FetchDescriptor<RecurringEntity>())) ?? []).compactMap(\.rule)
    }

    private func validateRule(_ rule: RecurringRule) throws {
        guard rule.valid, let ledger = ledgers.first(where: { $0.id == rule.ledgerID && !$0.isArchived }),
              let account = accounts.first(where: { $0.id == rule.accountID && !$0.isHidden }),
              ledger.currencyCode == account.balance.currencyCode,
              rule.amount == nil || rule.amount?.currencyCode == ledger.currencyCode,
              categories.contains(where: {
                $0.id == rule.categoryID && !$0.isHidden && $0.kind == (rule.income ? .income : .expense)
              }) else { throw SwiftDataBookkeepingStoreError.invalidSubscriptionSchedule }
    }

    public func addRecurringRule(_ rule: RecurringRule) throws {
        try validateRule(rule)
        guard rule.index == 0, rule.due() != nil, !recurringRules.contains(where: { $0.id == rule.id }) else {
            throw SwiftDataBookkeepingStoreError.invalidSubscriptionSchedule
        }
        context.insert(try RecurringEntity(rule))
        do { try save() } catch { context.rollback(); throw error }
        changeRevision += 1
    }

    private func currentRule(_ expected: RecurringRule) throws -> RecurringEntity {
        let id = expected.id
        let request = FetchDescriptor<RecurringEntity>(predicate: #Predicate { $0.id == id })
        guard let entity = try context.fetch(request).first, entity.rule == expected else {
            throw SwiftDataBookkeepingStoreError.invalidSubscriptionSchedule
        }
        return entity
    }

    public func stopRecurringRule(_ expected: RecurringRule) throws {
        context.delete(try currentRule(expected))
        do { try save() } catch { context.rollback(); throw error }
        changeRevision += 1
    }

    @discardableResult
    public func settleRecurringRule(_ expected: RecurringRule, amount: Money?, asOf now: Date = Date(),
                                    calendar: Calendar = .current) throws -> Transaction {
        let entity = try currentRule(expected)
        try validateRule(expected)
        guard let due = expected.due(calendar: calendar), due <= now,
              let value = expected.amount ?? amount, value.minorUnits > 0,
              value.currencyCode == accounts.first(where: { $0.id == expected.accountID })?.balance.currencyCode else {
            throw SwiftDataBookkeepingStoreError.invalidSubscriptionSchedule
        }
        let next = try PropertyListEncoder().encode(expected.advanced())
        return try createTransaction(type: expected.income ? .income : .expense, amount: value,
            categoryID: expected.categoryID, accountID: expected.accountID, ledgerID: expected.ledgerID,
            note: expected.name, occurredAt: due, matchedPlan: expected.id, planDueDate: due) { _ in
                entity.payload = next
            }
    }

    @discardableResult
    public func processRecurringRules(asOf now: Date = Date(), calendar: Calendar = .current) throws -> Int {
        var count = 0
        for var rule in recurringRules where rule.automatic && rule.amount != nil {
            while let day = rule.due(calendar: calendar), day <= now {
                do { try settleRecurringRule(rule, amount: nil, asOf: now, calendar: calendar) }
                catch SwiftDataBookkeepingStoreError.invalidSubscriptionSchedule { break }
                rule = rule.advanced()
                count += 1
            }
        }
        return count
    }

    public var subscriptions: [Subscription] {
        fetchSubscriptionEntities().map(\.domainModel)
    }

    public func createSubscription(_ sub: Subscription) throws {
        let entity = SubscriptionEntity(
            id: sub.id,
            name: sub.name,
            amountMinorUnits: sub.amount.minorUnits,
            currencyCode: sub.amount.currencyCode,
            cycleRawValue: sub.cycle.rawValue,
            customIntervalValue: sub.customInterval?.value,
            customIntervalUnitRawValue: sub.customInterval?.unit.rawValue,
            categoryID: sub.categoryID,
            accountID: sub.accountID,
            nextBillingDate: sub.nextBillingDate,
            isEnabled: sub.isEnabled,
            note: sub.note
        )
        entity.logoData = try sub.logo.map { try PropertyListEncoder().encode($0) }
        entity.ledgerID = sub.ledgerID
        entity.confirmationOverride = sub.confirmationOverride
        try entity.setBillingDate(from: sub)
        context.insert(entity)
        try save()
        changeRevision += 1
        objectWillChange.send()
    }

    public func updateSubscription(_ sub: Subscription) throws {
        guard let entity = fetchSubscriptionEntities().first(where: { $0.id == sub.id }) else { return }
        var sub = sub
        let old = entity.domainModel
        if old.amount != sub.amount {
            var terms = sub.terms ?? SubscriptionTerms()
            terms.recordPrice(from: old.amount, to: sub.amount)
            sub.terms = terms
        }
        entity.logoData = try sub.logo.map { try PropertyListEncoder().encode($0) }
        entity.ledgerID = sub.ledgerID ?? entity.ledgerID
        entity.name = sub.name
        entity.amountMinorUnits = sub.amount.minorUnits
        entity.currencyCode = sub.amount.currencyCode
        entity.cycleRawValue = sub.cycle.rawValue
        entity.customIntervalValue = sub.customInterval?.value
        entity.customIntervalUnitRawValue = sub.customInterval?.unit.rawValue
        entity.categoryID = sub.categoryID
        entity.accountID = sub.accountID
        entity.confirmationOverride = sub.confirmationOverride
        try entity.setBillingDate(from: sub)
        entity.isEnabled = sub.isEnabled
        entity.note = sub.note
        try save()
        changeRevision += 1
        objectWillChange.send()
    }

    public func subscriptionCharges(id: UUID, ledgerID: UUID) throws -> [Transaction] {
        let request = FetchDescriptor<TransactionEntity>(predicate: #Predicate {
            !$0.isSoftDeleted && $0.ledgerID == ledgerID && $0.matchedPlan == id
        }, sortBy: [SortDescriptor(\.occurredAt, order: .reverse)])
        return try context.fetch(request).map(\.domainModel).filter { $0.type == .expense }
    }

    public func deleteSubscription(id: UUID) throws {
        guard let entity = fetchSubscriptionEntities().first(where: { $0.id == id }) else { return }
        let linked = FetchDescriptor<TransactionEntity>(predicate: #Predicate { $0.matchedPlan == id })
        for tx in try context.fetch(linked) {
            tx.matchedPlan = nil
            tx.planDueDate = nil
        }
        context.delete(entity)
        do { try save() } catch { context.rollback(); throw error }
        changeRevision += 1
        objectWillChange.send()
    }

    @discardableResult
    public func skipNextSubscriptionBilling(id: UUID, calendar: Calendar = .current) throws -> Bool {
        guard let entity = fetchSubscriptionEntities().first(where: { $0.id == id }), entity.isEnabled else {
            return false
        }
        guard entity.domainModel.scheduled(entity.nextBillingDate, calendar: calendar),
              let next = entity.domainModel.advanced(calendar: calendar) else { return false }
        try entity.setBillingDate(from: next)
        do { try save() } catch { context.rollback(); throw error }
        changeRevision += 1
        objectWillChange.send()
        return true
    }

    private func owner(_ id: UUID?) -> Ledger? {
        let books = ledgers
        if let id { return books.first { $0.id == id && !$0.isArchived } }
        // An archived book still counts when determining ownership of legacy plans.
        return books.count == 1 ? books.activeLedgers.first : nil
    }

    public func recordNextSubscriptionBilling(
        id: UUID,
        asOf date: Date = Date(),
        calendar: Calendar = .current,
        expected: Subscription? = nil
    ) throws -> Transaction? {
        guard let subscription = subscriptions.first(where: { $0.id == id }),
              expected == nil || expected == subscription,
              let ledger = owner(subscription.ledgerID),
              subscription.scheduled(subscription.nextBillingDate, calendar: calendar),
              subscription.nextBillingDate <= date,
              let accountID = subscription.accountID ?? accounts.first?.id,
              let account = accounts.first(where: { $0.id == accountID }),
              account.balance.currencyCode == subscription.amount.currencyCode,
              account.balance.currencyCode == ledger.currencyCode else {
            return nil
        }

        guard let entity = fetchSubscriptionEntities().first(where: { $0.id == id }) else { return nil }
        guard let next = subscription.advanced(calendar: calendar) else { return nil }
        let termsData = try next.terms.map { try PropertyListEncoder().encode($0) }
        let transaction = try createTransaction(
            type: .expense, amount: subscription.nextPrice, categoryID: subscription.categoryID,
            accountID: accountID, ledgerID: ledger.id,
            note: subscription.note.isEmpty ? subscription.name : subscription.note,
            occurredAt: subscription.nextBillingDate, matchedPlan: id, planDueDate: subscription.nextBillingDate
        ) { _ in
            entity.ledgerID = ledger.id
            entity.nextBillingDate = next.nextBillingDate
            entity.originalBillingDay = next.originalBillingDay
            entity.termsData = termsData
        }
        objectWillChange.send()
        return transaction
    }

    @discardableResult
    public func processDueSubscriptions(asOf date: Date = Date(), calendar: Calendar = .current,
                                        globalConfirmation: Bool = false) throws -> Int {
        var processed = 0
        for sub in subscriptions where sub.isEnabled && !sub.requiresConfirmation(global: globalConfirmation) {
            for due in sub.dueDates(through: date, calendar: calendar) {
                guard try recordNextSubscriptionBilling(id: sub.id, asOf: due, calendar: calendar) != nil else { break }
                processed += 1
            }
        }
        return processed
    }

    private func fetchSubscriptionEntities() -> [SubscriptionEntity] {
        (try? context.fetch(FetchDescriptor<SubscriptionEntity>())) ?? []
    }

    // MARK: - Installment Plans

    public var installmentPlans: [InstallmentPlan] {
        fetchInstallmentPlanEntities().map(\.domainModel)
    }

    public var installmentPeriods: [InstallmentPeriod] {
        fetchInstallmentPeriodEntities().map(\.domainModel)
    }

    public func createInstallmentPlan(_ plan: InstallmentPlan) throws {
        let entity = InstallmentPlanEntity(
            id: plan.id,
            name: plan.name,
            totalAmountMinorUnits: plan.totalAmount.minorUnits,
            currencyCode: plan.totalAmount.currencyCode,
            feePerPeriodMinorUnits: plan.feePerPeriod.minorUnits,
            periodCount: plan.periodCount,
            firstPaymentDate: plan.firstPaymentDate,
            accountID: plan.accountID,
            categoryID: plan.categoryID,
            note: plan.note
        )
        entity.logoData = try plan.logo.map { try PropertyListEncoder().encode($0) }
        entity.ledgerID = plan.ledgerID
        context.insert(entity)

        // 自动生成每期记录
        let dueDates = plan.generateDueDates()
        for (index, date) in dueDates.enumerated() {
            let period = InstallmentPeriodEntity(
                id: UUID(),
                planID: plan.id,
                periodIndex: index,
                dueDate: date,
                isRecorded: false,
                isPaid: false,
                isSkipped: false,
                transactionID: nil
            )
            context.insert(period)
        }

        try save()
        changeRevision += 1
        objectWillChange.send()
    }

    public func updateInstallmentPlan(_ plan: InstallmentPlan) throws {
        guard let entity = fetchInstallmentPlanEntities().first(where: { $0.id == plan.id }) else {
            throw SwiftDataBookkeepingStoreError.installmentPlanNotFound
        }

        let periods = fetchInstallmentPeriodEntities().filter { $0.planID == plan.id }
        let lockedPeriodCount = plan.minimumPeriodCount(in: periods.map(\.domainModel))
        let effectivePeriodCount = max(plan.periodCount, lockedPeriodCount)
        var effectivePlan = plan
        effectivePlan.periodCount = effectivePeriodCount
        let dueDates = effectivePlan.generateDueDates()
        let shouldReschedulePendingPeriods = entity.firstPaymentDate != effectivePlan.firstPaymentDate

        for period in periods where period.periodIndex >= effectivePeriodCount {
            context.delete(period)
        }

        let existingPeriodIndexes = Set(
            periods
                .filter { $0.periodIndex < effectivePeriodCount }
                .map(\.periodIndex)
        )
        for index in 0 ..< effectivePeriodCount where !existingPeriodIndexes.contains(index) {
            context.insert(
                InstallmentPeriodEntity(
                    id: UUID(),
                    planID: effectivePlan.id,
                    periodIndex: index,
                    dueDate: dueDates[index],
                    isRecorded: false,
                    isPaid: false,
                    isSkipped: false,
                    transactionID: nil
                )
            )
        }

        if shouldReschedulePendingPeriods {
            for period in periods where period.periodIndex < effectivePeriodCount {
                guard !period.isPaid, !period.isSkipped, period.transactionID == nil else { continue }
                period.dueDate = dueDates[period.periodIndex]
            }
        }

        entity.logoData = try plan.logo.map { try PropertyListEncoder().encode($0) }
        entity.ledgerID = plan.ledgerID ?? entity.ledgerID
        entity.name = effectivePlan.name
        entity.totalAmountMinorUnits = effectivePlan.totalAmount.minorUnits
        entity.currencyCode = effectivePlan.totalAmount.currencyCode
        entity.feePerPeriodMinorUnits = effectivePlan.feePerPeriod.minorUnits
        entity.periodCount = effectivePlan.periodCount
        entity.firstPaymentDate = effectivePlan.firstPaymentDate
        entity.accountID = effectivePlan.accountID
        entity.categoryID = effectivePlan.categoryID
        entity.note = effectivePlan.note
        try save()
        changeRevision += 1
        objectWillChange.send()
    }

    public func deleteInstallmentPlan(id: UUID) throws {
        // 删除关联的期次
        let periods = fetchInstallmentPeriodEntities().filter { $0.planID == id }
        let linked = try batchTransactions(Set(periods.compactMap(\.transactionID)))
        for tx in linked {
            tx.matchedPlan = nil
            tx.planDueDate = nil
        }
        for period in periods { context.delete(period) }
        // 删除计划
        if let entity = fetchInstallmentPlanEntities().first(where: { $0.id == id }) {
            context.delete(entity)
        }
        do { try save() } catch { context.rollback(); throw error }
        changeRevision += 1
        objectWillChange.send()
    }

    public func updateInstallmentPeriod(_ period: InstallmentPeriod) throws {
        guard let entity = fetchInstallmentPeriodEntities().first(where: { $0.id == period.id }) else { return }
        if !period.isPaid,
           let transactionID = period.transactionID ?? entity.transactionID {
            if let tx = fetchTransactionEntity(id: transactionID), tx.matchedPlan != nil {
                tx.matchedPlan = nil
                tx.planDueDate = nil
            } else { try softDeleteTransaction(id: transactionID) }
            entity.transactionID = nil
        } else {
            entity.transactionID = period.transactionID
        }
        entity.dueDate = period.dueDate
        entity.isRecorded = period.isRecorded
        entity.isPaid = period.isPaid
        entity.isSkipped = period.isSkipped
        try save()
        changeRevision += 1
        objectWillChange.send()
    }

    @discardableResult
    public func rescheduleInstallmentPeriod(periodID: UUID, dueDate: Date) throws -> Bool {
        guard let entity = fetchInstallmentPeriodEntities().first(where: { $0.id == periodID }) else {
            return false
        }
        guard !entity.isPaid, !entity.isSkipped, entity.transactionID == nil else {
            return false
        }
        entity.dueDate = dueDate
        try save()
        changeRevision += 1
        objectWillChange.send()
        return true
    }

    public func settlements(for ledger: UUID) throws -> [Settlement] {
        let claims = FetchDescriptor<TransactionEntity>(predicate: #Predicate {
            $0.ledgerID == ledger && ($0.reimbursementID != nil || $0.pendingRefund == true)
        })
        let links = FetchDescriptor<TransactionEntity>(predicate: #Predicate {
            $0.ledgerID == ledger && ($0.loanID != nil || $0.refundOfTransactionID != nil)
        })
        let combined = try context.fetch(claims) + context.fetch(links)
        var seen = Set<UUID>()
        var rows = combined.filter { !$0.isSoftDeleted && seen.insert($0.id).inserted }.map(\.domainModel)
        // CSV receipts can point to originals that predate the pending-refund flag.
        let missing = Set(rows.compactMap(\.refundOfTransactionID)).subtracting(rows.map(\.id))
        if !missing.isEmpty {
            rows += try batchTransactions(missing).filter { !$0.isSoftDeleted && $0.ledgerID == ledger }.map(\.domainModel)
        }
        return Settlement.entries(rows, ledger: ledger)
    }

    private func loanRows(_ id: UUID) throws -> [Transaction] {
        let query = FetchDescriptor<TransactionEntity>(predicate: #Predicate { !$0.isSoftDeleted && $0.loanID == id })
        return try context.fetch(query).map(\.domainModel)
    }

    public func loanReminders(now: Date = Date()) throws -> [UUID: [Date]] {
        let query = FetchDescriptor<TransactionEntity>(predicate: #Predicate { !$0.isSoftDeleted && $0.loanID != nil })
        let groups = Dictionary(grouping: try context.fetch(query).map(\.domainModel), by: \.loanID)
        var dates = [UUID: [Date]]()
        for rows in groups.values {
            if let loan = Settlement.loan(rows), let date = loan.reminder(after: now) { dates[loan.id] = [date] }
        }
        return dates
    }

    @discardableResult
    public func recordLoan(_ action: LoanAction, ledger: UUID, account: UUID, amount: Money,
                           now: Date = Date(), calendar: Calendar = .current) throws -> Transaction {
        guard let book = fetchLedgerEntity(id: ledger), book.archivedAt == nil,
              let source = fetchAccountEntity(id: account),
              !source.isHidden, source.currencyCode == amount.currencyCode, amount.minorUnits > 0
        else { throw SwiftDataBookkeepingStoreError.invalidCollection }
        var row: Transaction
        switch action {
        case let .start(borrowed, name, due, remind):
            let counterparty = name.trimmingCharacters(in: .whitespacesAndNewlines)
            row = Transaction(type: borrowed ? .income : .expense, amount: amount, occurredAt: now,
                              accountID: account, ledgerID: ledger, note: counterparty)
            row.loanID = row.id
            // Store the end of the due day so same-day loans are valid.
            row.loanDue = due.flatMap { calendar.dateInterval(of: .day, for: $0)?.end.addingTimeInterval(-1) }
            row.loanReminder = remind
            guard let loan = Settlement.loan([row]), !remind || loan.reminder(after: now, calendar: calendar) != nil
            else { throw SwiftDataBookkeepingStoreError.invalidCollection }
        case let .repay(id):
            let rows = try loanRows(id)
            guard let loan = Settlement.loan(rows), loan.original.ledgerID == ledger,
                  loan.remaining.currencyCode == amount.currencyCode, loan.remaining.minorUnits >= amount.minorUnits,
                  now >= loan.original.occurredAt else { throw SwiftDataBookkeepingStoreError.invalidCollection }
            row = Transaction(type: loan.kind == .borrowed ? .expense : .income, amount: amount, occurredAt: now,
                              accountID: account, ledgerID: ledger, note: loan.original.note)
            row.loanID = id
        }
        do {
            try updateBalances(reversing: nil, applying: row)
            insertTransaction(row)
            try save()
        } catch {
            context.rollback()
            throw error
        }
        changeRevision += 1
        return row
    }

    public func updateCollection(expenseID: UUID, action: CollectionAction) throws {
        guard let expense = fetchTransactionEntity(id: expenseID), !expense.isSoftDeleted,
              expense.loanID == nil, expense.domainModel.type == .expense else { throw SwiftDataBookkeepingStoreError.transactionNotFound }
        let state = CollectionState(expense: expense.domainModel, records: visibleTransactions(for: expense.ledgerID))
        switch action {
        case .start(let kind):
            guard state.kind == nil, expense.splitID == nil || kind == .refund else { throw SwiftDataBookkeepingStoreError.invalidCollection }
            expense.pendingRefund = kind == .refund
            expense.reimbursementID = kind == .reimbursement ? expense.id : nil
        case .receive(let source, let amount):
            guard let kind = state.kind, amount.minorUnits > 0,
                  amount.currencyCode == state.remaining.currencyCode, amount.minorUnits <= state.remaining.minorUnits,
                  let account = fetchAccountEntity(id: source), !account.isHidden else {
                throw SwiftDataBookkeepingStoreError.invalidCollection
            }
            let key = kind == .refund ? "category.default.income.refund" :
                (expense.splitID == nil ? "category.default.income.reimbursement" : "split.repaid")
            _ = try createTransaction(type: .income, amount: amount, categoryID: nil, accountID: source,
                                      ledgerID: expense.ledgerID, note: NumiLocalized.string(key),
                                      reimbursementID: expense.reimbursementID,
                                      refundOfTransactionID: kind == .refund ? expense.id : nil)
            return
        case .clear:
            guard state.linked.isEmpty, expense.splitID == nil || expense.reimbursementID == nil else { throw SwiftDataBookkeepingStoreError.invalidCollection }
            expense.pendingRefund = nil
            expense.reimbursementID = nil
        case .link(let id):
            guard let kind = state.kind, state.candidates.contains(where: { $0.id == id }),
                  let receipt = fetchTransactionEntity(id: id) else { throw SwiftDataBookkeepingStoreError.invalidCollection }
            if kind == .refund {
                receipt.refundOfTransactionID = expense.id
                receipt.refundCategoryID = expense.categoryID
            } else { receipt.reimbursementID = expense.reimbursementID }
        case .unlink(let id):
            guard state.linked.contains(where: { $0.id == id }), let receipt = fetchTransactionEntity(id: id)
            else { throw SwiftDataBookkeepingStoreError.invalidCollection }
            receipt.refundOfTransactionID = nil
            receipt.refundCategoryID = nil
            receipt.reimbursementID = nil
        }
        do { try save() } catch { context.rollback(); throw error }
        changeRevision += 1
        objectWillChange.send()
    }

    public func matchPlan(_ item: UpcomingPlanCashflowItem, expenseID: UUID, calendar: Calendar = .current) throws {
        guard let source = item.sourceID, let tx = fetchTransactionEntity(id: expenseID),
              !tx.isSoftDeleted, tx.domainModel.type == .expense, tx.domainModel.amount == item.amount,
              tx.loanID == nil, tx.reimbursementID == nil, tx.matchedPlan == nil,
              !fetchInstallmentPeriodEntities().contains(where: { $0.transactionID == expenseID })
        else { throw SwiftDataBookkeepingStoreError.duplicateTransaction }
        switch item.kind {
        case .subscription:
            guard let sub = fetchSubscriptionEntities().first(where: { $0.id == source }),
                  sub.domainModel.scheduled(item.dueDate, calendar: calendar), sub.domainModel.nextPrice == item.amount,
                  sub.nextBillingDate == item.dueDate, owner(sub.ledgerID)?.id == tx.ledgerID,
                  sub.accountID == nil || sub.accountID == tx.accountID else { throw SwiftDataBookkeepingStoreError.ledgerNotFound }
            guard let next = sub.domainModel.advanced(calendar: calendar) else {
                throw SwiftDataBookkeepingStoreError.invalidSubscriptionSchedule
            }
            try sub.setBillingDate(from: next)
        case .installment:
            guard let period = fetchInstallmentPeriodEntities().first(where: { $0.id == source }),
                  !period.isPaid, !period.isSkipped, period.dueDate == item.dueDate,
                  let plan = installmentPlans.first(where: { $0.id == period.planID }),
                  owner(plan.ledgerID)?.id == tx.ledgerID, plan.accountID == nil || plan.accountID == tx.accountID
            else { throw SwiftDataBookkeepingStoreError.installmentPeriodNotFound }
            period.isRecorded = true
            period.isPaid = true
            period.transactionID = expenseID
        }
        tx.matchedPlan = source
        tx.planDueDate = item.dueDate
        do { try save() } catch { context.rollback(); throw error }
        changeRevision += 1
        objectWillChange.send()
    }

    public func skipInstallmentPeriod(periodID: UUID) throws {
        guard let entity = fetchInstallmentPeriodEntities().first(where: { $0.id == periodID }) else {
            throw SwiftDataBookkeepingStoreError.installmentPeriodNotFound
        }
        if let transactionID = entity.transactionID {
            if let tx = fetchTransactionEntity(id: transactionID), tx.matchedPlan != nil {
                tx.matchedPlan = nil
                tx.planDueDate = nil
            } else { try softDeleteTransaction(id: transactionID) }
        }
        entity.isRecorded = true
        entity.isPaid = false
        entity.isSkipped = true
        entity.transactionID = nil
        try save()
        changeRevision += 1
        objectWillChange.send()
    }

    @discardableResult
    public func recordInstallmentPayment(
        periodID: UUID,
        ledgerID: UUID,
        occurredAt: Date? = nil
    ) throws -> Transaction {
        guard let period = fetchInstallmentPeriodEntities().first(where: { $0.id == periodID }) else {
            throw SwiftDataBookkeepingStoreError.installmentPeriodNotFound
        }
        guard !period.isSkipped else {
            throw SwiftDataBookkeepingStoreError.installmentPeriodSkipped
        }
        if let transactionID = period.transactionID,
           let transaction = fetchTransactionEntity(id: transactionID) {
            return transaction.domainModel
        }
        guard let plan = fetchInstallmentPlanEntities().first(where: { $0.id == period.planID }) else {
            throw SwiftDataBookkeepingStoreError.installmentPlanNotFound
        }
        guard let accountID = plan.accountID ?? fetchAccountEntities().first?.id else {
            throw SwiftDataBookkeepingStoreError.accountNotFound
        }
        let fallback = "category.default.expense.shopping"
        guard let categoryID = plan.categoryID ?? fetchCategoryEntities().first(where: {
            $0.builtInKey == fallback && !$0.isHidden && $0.kindRawValue == CategoryKind.expense.rawValue
        })?.id else {
            throw SwiftDataBookkeepingStoreError.categoryNotFound
        }
        guard plan.periodCount > 0 else {
            throw SwiftDataBookkeepingStoreError.installmentPlanNotFound
        }
        guard let account = fetchAccountEntity(id: accountID) else {
            throw SwiftDataBookkeepingStoreError.accountNotFound
        }
        guard fetchCategoryEntity(id: categoryID) != nil else {
            throw SwiftDataBookkeepingStoreError.categoryNotFound
        }
        guard let ledger = owner(plan.ledgerID), ledgerID == ledger.id else {
            throw SwiftDataBookkeepingStoreError.ledgerNotFound
        }
        let amount = plan.domainModel.amount(for: period.periodIndex)
        guard account.currencyCode == amount.currencyCode,
              ledger.currencyCode == amount.currencyCode else {
            throw SwiftDataBookkeepingStoreError.installmentCurrencyMismatch
        }

        let transaction = try createTransaction(
            type: .expense,
            amount: amount,
            categoryID: categoryID,
            accountID: accountID,
            ledgerID: ledgerID,
            note: plan.name,
            occurredAt: occurredAt ?? period.dueDate, planDueDate: period.dueDate
        ) { id in
            plan.ledgerID = ledger.id
            period.isRecorded = true
            period.isPaid = true
            period.transactionID = id
        }
        objectWillChange.send()
        return transaction
    }

    @discardableResult
    public func settleInstallmentPlan(
        planID: UUID,
        ledgerID: UUID,
        occurredAt: Date? = nil
    ) throws -> Int {
        guard fetchInstallmentPlanEntities().contains(where: { $0.id == planID }) else {
            throw SwiftDataBookkeepingStoreError.installmentPlanNotFound
        }
        let remainingPeriods = fetchInstallmentPeriodEntities()
            .filter { $0.planID == planID && !$0.isPaid && !$0.isSkipped }
            .sorted { $0.periodIndex < $1.periodIndex }

        for period in remainingPeriods {
            _ = try recordInstallmentPayment(
                periodID: period.id,
                ledgerID: ledgerID,
                occurredAt: occurredAt ?? period.dueDate
            )
        }
        return remainingPeriods.count
    }

    private func fetchInstallmentPlanEntities() -> [InstallmentPlanEntity] {
        (try? context.fetch(FetchDescriptor<InstallmentPlanEntity>())) ?? []
    }

    private func fetchInstallmentPeriodEntities() -> [InstallmentPeriodEntity] {
        (try? context.fetch(FetchDescriptor<InstallmentPeriodEntity>())) ?? []
    }

    public func deleteAccount(id: UUID) throws {
        guard let entity = fetchAccountEntities().first(where: { $0.id == id }) else { return }
        context.delete(entity)
        try save()
        changeRevision += 1
        objectWillChange.send()
    }

    // MARK: - Ledgers

    @discardableResult
    public func createLedger(name: String, currencyCode: String) throws -> Ledger {
        let entity = LedgerEntity(id: UUID(), name: name, currencyCode: currencyCode)
        context.insert(entity)
        try save()
        changeRevision += 1
        objectWillChange.send()
        return entity.domainModel
    }

    @discardableResult
    public func updateLedger(id: UUID, name: String, currencyCode: String) throws -> Ledger {
        guard let entity = fetchLedgerEntity(id: id) else {
            throw SwiftDataBookkeepingStoreError.ledgerNotFound
        }
        entity.name = name
        entity.builtInKey = NumiBuiltInCatalog.builtInLedgerKey(name: name)
        entity.currencyCode = currencyCode
        try save()
        changeRevision += 1
        objectWillChange.send()
        return entity.domainModel
    }

    /// Reorder active books only. Preserve the archived slots for later restoration.
    public func reorderLedgers(_ ids: [UUID], replacing expected: [UUID]) throws {
        let rows = try context.fetch(FetchDescriptor<LedgerEntity>())
        let ordered = rows.map(\.domainModel).sortedForLocalizedDisplay()
        guard ordered.filter({ !$0.isArchived }).map(\.id) == expected,
              ids.count == expected.count, Set(ids) == Set(expected) else {
            throw SwiftDataBookkeepingStoreError.ledgerNotFound
        }
        let byID = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })
        var remaining = ids.makeIterator()
        for (index, book) in ordered.enumerated() {
            let id = book.isArchived ? book.id : remaining.next()
            if let id { byID[id]?.sortOrder = index }
        }
        try saveLedgerOrganization()
    }

    public func setLedgerArchived(_ archived: Bool, id: UUID, currentID: UUID) throws {
        let rows = try context.fetch(FetchDescriptor<LedgerEntity>())
        guard let row = rows.first(where: { $0.id == id }),
              rows.contains(where: { $0.id == currentID && $0.archivedAt == nil }),
              id != currentID, row.domainModel.isArchived != archived else {
            throw SwiftDataBookkeepingStoreError.ledgerNotFound
        }
        row.archivedAt = archived ? Date() : nil
        try saveLedgerOrganization()
    }

    private func saveLedgerOrganization() throws {
        do { try save() } catch { context.rollback(); throw error }
        changeRevision += 1
    }

    public func deleteLedger(id: UUID) throws {
        guard let entity = fetchLedgerEntity(id: id) else { return }
        guard entity.archivedAt == nil, ledgers.contains(where: { !$0.isArchived && $0.id != id }) else {
            throw SwiftDataBookkeepingStoreError.ledgerNotFound
        }
        for rule in try context.fetch(FetchDescriptor<RecurringEntity>()) where rule.rule?.ledgerID == id {
            context.delete(rule)
        }
        // 级联删除关联交易
        let transactions = fetchTransactionEntities(includeDeleted: true).filter { $0.ledgerID == id }
        for tx in transactions {
            context.delete(tx)
        }
        // 删除关联预算设置
        let budgets = fetchBudgetSettingEntities().filter { $0.ledgerID == id }
        for budget in budgets {
            context.delete(budget)
        }
        context.delete(entity)
        try save()
        changeRevision += 1
        objectWillChange.send()
    }

    public func transactions(for ledgerID: UUID) -> [Transaction] {
        visibleTransactions(for: ledgerID)
    }

    public func visibleTransactions(for ledgerID: UUID, in interval: DateInterval? = nil) -> [Transaction] {
        let predicate: Predicate<TransactionEntity>
        if let interval {
            let start = interval.start
            let end = interval.end
            predicate = #Predicate {
                !$0.isSoftDeleted && $0.ledgerID == ledgerID && $0.occurredAt >= start && $0.occurredAt < end
            }
        } else {
            predicate = #Predicate { !$0.isSoftDeleted && $0.ledgerID == ledgerID }
        }
        let request = FetchDescriptor(predicate: predicate, sortBy: [SortDescriptor(\.occurredAt, order: .reverse)])
        return (try? context.fetch(request))?.map(\.domainModel) ?? []
    }

    /// Only value types cross the actor boundary. Never pass the main context's models to a search task.
    public func transactionHistory(for ledgerID: UUID) async throws -> [Transaction] {
        try await Self.readHistory(in: container, ledgerID: ledgerID)
    }

    private nonisolated static func readHistory(in container: ModelContainer, ledgerID: UUID) async throws -> [Transaction] {
        let reader = ModelContext(container)
        var request = FetchDescriptor<TransactionEntity>(
            predicate: #Predicate { !$0.isSoftDeleted && $0.ledgerID == ledgerID },
            sortBy: [SortDescriptor(\.occurredAt, order: .reverse)]
        )
        request.includePendingChanges = false
        let entities = try reader.fetch(request, batchSize: 256)
        var results = [Transaction]()
        results.reserveCapacity(entities.count)
        for entity in entities {
            if results.count.isMultiple(of: 128) { try Task.checkCancellation() }
            results.append(entity.domainModel)
        }
        return results
    }

    // Background recognition must fail closed on read errors, including tombstones.
    func receiptRecord(_ id: UUID) throws -> (row: Transaction, deleted: Bool)? {
        let request = FetchDescriptor<TransactionEntity>(predicate: #Predicate { $0.id == id })
        return try context.fetch(request).first.map { ($0.domainModel, $0.isSoftDeleted) }
    }

    func paymentCandidates(for row: Transaction) throws -> [Transaction] {
        let ledger = row.ledgerID
        let amount = row.amount.minorUnits
        let start = row.occurredAt.addingTimeInterval(-86400)
        let end = row.occurredAt.addingTimeInterval(86400)
        let request = FetchDescriptor<TransactionEntity>(predicate: #Predicate {
            !$0.isSoftDeleted && $0.ledgerID == ledger && $0.amountMinorUnits == amount &&
                $0.occurredAt >= start && $0.occurredAt <= end
        })
        return try context.fetch(request).map(\.domainModel)
    }

    public func visibleTransaction(id: UUID) -> Transaction? {
        guard let entity = fetchTransactionEntity(id: id), !entity.isSoftDeleted else { return nil }
        return entity.domainModel
    }

    /// Stop at the first usable expense. A hidden account can invalidate any number of recent records.
    public func latestExpense(for ledgerID: UUID, matching accepts: (Transaction) -> Bool) -> Transaction? {
        let expense = TransactionType.expense.rawValue
        var request = FetchDescriptor<TransactionEntity>(
            predicate: #Predicate { !$0.isSoftDeleted && $0.ledgerID == ledgerID && $0.typeRawValue == expense },
            sortBy: [SortDescriptor(\.occurredAt, order: .reverse)]
        )
        request.includePendingChanges = false
        guard let records = try? context.fetch(request, batchSize: 32) else { return nil }
        for entity in records {
            let record = entity.domainModel
            if accepts(record) { return record }
        }
        return nil
    }

    public func defaultLedger() -> Ledger? {
        ledgers.activeLedgers.first
    }

    public func proofPages(for expected: Transaction) throws -> [Data] {
        guard let row = fetchTransactionEntity(id: expected.id), !row.isSoftDeleted,
              row.domainModel == expected else { throw RecordProof.Failure.conflict }
        let pages = try row.readProofs()
        guard pages.count == (expected.proofCount ?? 0) else { throw RecordProof.Failure.invalid }
        return pages
    }

    private func checkProofCapacity(adding bytes: Int) throws {
        guard bytes > 0 else { return }
        let request = FetchDescriptor<TransactionEntity>(predicate: #Predicate { !$0.isSoftDeleted && $0.proofBytes != nil })
        let used = try context.fetch(request).reduce(0) { $0 + ($1.proofBytes ?? 0) }
        guard used + bytes <= RecordProof.storageLimit else { throw RecordProof.Failure.capacity }
    }

    public func saveExtras(for expected: Transaction, original: [Data], tags: [String], pages: [Data]) throws {
        guard let row = fetchTransactionEntity(id: expected.id), !row.isSoftDeleted,
              row.domainModel == expected, try row.readProofs() == original else { throw RecordProof.Failure.conflict }
        guard RecordTags.valid(tags) else { throw RecordProof.Failure.invalid }
        if pages != original {
            try RecordProof.validate(pages)
            let size = pages.reduce(0) { $0 + $1.count }
            try checkProofCapacity(adding: size - (row.proofBytes ?? 0))
            try row.writeProofs(pages)
        }
        row.tagText = tags.isEmpty ? nil : tags.joined(separator: ",")
        do { try save() } catch { context.rollback(); throw error }
        changeRevision += 1
    }

    // MARK: - Snapshot

    public func exportSnapshot() -> BookkeepingSnapshot {
        let rows = fetchTransactionEntities(includeDeleted: false)
        var snapshot = BookkeepingSnapshot(
            ledgers: ledgers,
            categories: categories,
            accounts: accounts,
            transactions: rows.map(\.domainModel),
            budgetSettings: budgetSettings,
            subscriptions: subscriptions,
            installmentPlans: installmentPlans,
            installmentPeriods: installmentPeriods
        )
        for row in rows where row.proofCount != nil {
            // An unreadable sidecar must fail validation, never silently become an empty backup.
            if snapshot.proofs == nil { snapshot.proofs = [:] }
            snapshot.proofs?[row.id] = (try? row.readProofs()) ?? []
        }
        let rules = recurringRules.sorted { $0.id.uuidString < $1.id.uuidString }
        snapshot.recurringRules = rules.isEmpty ? nil : rules
        return snapshot
    }

    public func importSnapshot(_ snapshot: BookkeepingSnapshot) throws {
        try snapshot.validateForRestore()
        try replaceAllData { try insertSnapshot(snapshot) }
    }

    private func insertSnapshot(_ snapshot: BookkeepingSnapshot) throws {

        // 导入账本
        for ledger in snapshot.ledgers {
            let entity = LedgerEntity(id: ledger.id, name: ledger.name, builtInKey: ledger.builtInKey, currencyCode: ledger.currencyCode)
            entity.sortOrder = ledger.sortOrder
            entity.archivedAt = ledger.archivedAt
            context.insert(entity)
        }

        // 导入分类
        for cat in snapshot.categories {
            let entity = CategoryEntity(
                id: cat.id, kind: cat.kind, name: cat.name, builtInKey: cat.builtInKey,
                icon: cat.icon, isHidden: cat.isHidden, sortOrder: cat.sortOrder
            )
            context.insert(entity)
        }

        // 导入账户
        for acc in snapshot.accounts {
            let entity = AccountEntity(
                id: acc.id, name: acc.name, builtInKey: acc.builtInKey, type: acc.type,
                balance: acc.balance, isIncludedInAssets: acc.isIncludedInAssets,
                isHidden: acc.isHidden
            )
            entity.creditData = try acc.creditTerms.map { try JSONEncoder().encode($0) }
            entity.checkData = try acc.checks.map { try JSONEncoder().encode($0) }
            context.insert(entity)
        }

        // 导入交易
        for tx in snapshot.transactions {
            let entity = TransactionEntity(
                id: tx.id, type: tx.type, amount: tx.amount,
                occurredAt: tx.occurredAt, categoryID: tx.categoryID,
                accountID: tx.accountID, targetAccountID: tx.targetAccountID,
                ledgerID: tx.ledgerID,
                note: tx.note,
                reimbursementID: tx.reimbursementID,
                refundOfTransactionID: tx.refundOfTransactionID,
                convertedAmountAtRecord: tx.convertedAmountAtRecord,
                isSoftDeleted: false
            )
            entity.tagText = tx.tags?.joined(separator: ",")
            if let pages = snapshot.proofs?[tx.id] { try entity.writeProofs(pages) }
            entity.matchedPlan = tx.matchedPlan
            entity.planDueDate = tx.planDueDate
            entity.loanID = tx.loanID
            entity.loanDue = tx.loanDue
            entity.loanReminder = tx.loanReminder
            entity.splitID = tx.splitID
            entity.walletDebit = tx.walletDebit
            entity.walletCredit = tx.walletCredit
            entity.pendingRefund = tx.pendingRefund
            entity.refundCategoryID = tx.refundCategoryID
            context.insert(entity)
        }

        // 导入预算
        for budget in snapshot.budgetSettings {
            let entity = BudgetSettingEntity(
                id: budget.id, period: budget.period,
                amount: budget.amount, isEnabled: budget.isEnabled,
                isRolloverEnabled: budget.isRolloverEnabled,
                ledgerID: budget.ledgerID,
                categoryID: budget.categoryID,
                accountID: budget.accountID
            )
            entity.cycleData = try budget.cycle.encoded()
            context.insert(entity)
        }

        // 导入订阅
        for rule in snapshot.recurringRules ?? [] { context.insert(try RecurringEntity(rule)) }
        for sub in snapshot.subscriptions {
            let entity = SubscriptionEntity(
                id: sub.id, name: sub.name,
                amountMinorUnits: sub.amount.minorUnits,
                currencyCode: sub.amount.currencyCode,
                cycleRawValue: sub.cycle.rawValue,
                customIntervalValue: sub.customInterval?.value,
                customIntervalUnitRawValue: sub.customInterval?.unit.rawValue,
                categoryID: sub.categoryID,
                accountID: sub.accountID,
                nextBillingDate: sub.nextBillingDate,
                isEnabled: sub.isEnabled,
                note: sub.note
            )
            entity.logoData = try sub.logo.map { try PropertyListEncoder().encode($0) }
            entity.ledgerID = sub.ledgerID
            entity.confirmationOverride = sub.confirmationOverride
            try entity.setBillingDate(from: sub)
            context.insert(entity)
        }

        // 导入分期计划
        for plan in snapshot.installmentPlans {
            let entity = InstallmentPlanEntity(
                id: plan.id, name: plan.name,
                totalAmountMinorUnits: plan.totalAmount.minorUnits,
                currencyCode: plan.totalAmount.currencyCode,
                feePerPeriodMinorUnits: plan.feePerPeriod.minorUnits,
                periodCount: plan.periodCount,
                firstPaymentDate: plan.firstPaymentDate,
                accountID: plan.accountID,
                categoryID: plan.categoryID,
                note: plan.note
            )
            entity.logoData = try plan.logo.map { try PropertyListEncoder().encode($0) }
            entity.ledgerID = plan.ledgerID
            context.insert(entity)
        }

        // 导入分期期次
        for period in snapshot.installmentPeriods {
            let entity = InstallmentPeriodEntity(
                id: period.id, planID: period.planID,
                periodIndex: period.periodIndex, dueDate: period.dueDate,
            isRecorded: period.isRecorded, isPaid: period.isPaid,
                isSkipped: period.isSkipped,
                transactionID: period.transactionID
            )
            context.insert(entity)
        }
    }

    public func resetAllData() throws {
        try replaceAllData {}
    }

    /// Stage every deletion and insertion in the same context. Never commit a partially cleared ledger.
    private func replaceAllData(insert: () throws -> Void) throws {
        func removeAll<T: PersistentModel>(_ type: T.Type) throws {
            for model in try context.fetch(FetchDescriptor<T>()) { context.delete(model) }
        }
        do {
            try removeAll(TransactionEntity.self)
            try removeAll(InstallmentPeriodEntity.self)
            try removeAll(InstallmentPlanEntity.self)
            try removeAll(RecurringEntity.self)
            try removeAll(SubscriptionEntity.self)
            try removeAll(BudgetSettingEntity.self)
            try removeAll(AccountEntity.self)
            try removeAll(CategoryEntity.self)
            try removeAll(LedgerEntity.self)
            try insert()
            try save()
        } catch {
            context.rollback()
            throw error
        }
        changeRevision += 1
        objectWillChange.send()
    }

    @discardableResult
    public func createAccount(
        name: String,
        type: AccountType,
        balance: Money,
        isIncludedInAssets: Bool = true,
        isHidden: Bool = false
    ) throws -> Account {
        let account = AccountEntity(
            id: UUID(),
            name: name,
            type: type,
            balance: balance,
            isIncludedInAssets: isIncludedInAssets,
            isHidden: isHidden
        )
        context.insert(account)
        try save()
        objectWillChange.send()
        return account.domainModel
    }

    @discardableResult
    public func createTransaction(
        type: TransactionType,
        amount: Money,
        categoryID: UUID?,
        accountID: UUID,
        targetAccountID: UUID? = nil,
        ledgerID: UUID,
        note: String,
        occurredAt: Date = Date(),
        reimbursementID: UUID? = nil,
        refundOfTransactionID: UUID? = nil,
        convertedAmountAtRecord: Money? = nil,
        matchedPlan: UUID? = nil,
        planDueDate: Date? = nil,
        purchaseID: UUID? = nil,
        beforeSave: ((UUID) -> Void)? = nil
    ) throws -> Transaction {
        guard let ledger = fetchLedgerEntity(id: ledgerID), ledger.archivedAt == nil else {
            throw SwiftDataBookkeepingStoreError.ledgerNotFound
        }
        try validateTransactionAccounts(
            type: type,
            amount: amount,
            accountID: accountID,
            targetAccountID: targetAccountID
        )
        // A wish always uses the same ID, even if the app exits before its local flag is written.
        if let purchaseID {
            let descriptor = FetchDescriptor<TransactionEntity>(predicate: #Predicate { $0.id == purchaseID })
            guard try context.fetchCount(descriptor) == 0 else { throw SwiftDataBookkeepingStoreError.duplicateTransaction }
        }
        let transaction = TransactionEntity(
            id: purchaseID ?? UUID(),
            type: type,
            amount: amount,
            occurredAt: occurredAt,
            categoryID: categoryID,
            accountID: accountID,
            targetAccountID: targetAccountID,
            ledgerID: ledgerID,
            note: note,
            reimbursementID: reimbursementID,
            refundOfTransactionID: refundOfTransactionID,
            convertedAmountAtRecord: convertedAmountAtRecord,
            isSoftDeleted: false
        )
        if let original = refundOfTransactionID {
            transaction.refundCategoryID = fetchTransactionEntity(id: original)?.categoryID
        }
        transaction.matchedPlan = matchedPlan
        transaction.planDueDate = planDueDate
        do {
            // Validate both sides of a transfer before SwiftData sees a pending insert.
            // On iOS 17 an intervening fetch can leave that insert visible after rollback.
            try applyBalanceEffect(type: type, amount: amount, accountID: accountID, targetAccountID: targetAccountID)
            context.insert(transaction)
            beforeSave?(transaction.id)
            try save()
        } catch {
            context.rollback()
            throw error
        }
        changeRevision += 1
        return transaction.domainModel
    }

    @discardableResult
    public func createSplit(_ split: SplitExpense) throws -> Transaction {
        guard let first = split.rows.first, let group = first.splitID,
              let ledger = fetchLedgerEntity(id: first.ledgerID), ledger.archivedAt == nil, ledger.currencyCode == split.total.currencyCode else {
            throw SwiftDataBookkeepingStoreError.invalidCollection
        }
        let query = FetchDescriptor<TransactionEntity>(predicate: #Predicate { $0.splitID == group })
        guard try context.fetchCount(query) == 0 else { throw SwiftDataBookkeepingStoreError.duplicateTransaction }
        for row in split.rows {
            guard let categoryID = row.categoryID,
                  let category = fetchCategoryEntity(id: categoryID), !category.isHidden,
                  category.kindRawValue == CategoryKind.expense.rawValue else {
                throw SwiftDataBookkeepingStoreError.invalidCategory
            }
        }
        let balances = try splitBalances(split.rows, reversing: false, requireVisible: true)
        do {
            for row in split.rows { insertTransaction(row) }
            for (account, amount) in balances { account.balanceMinorUnits = amount.minorUnits }
            try save()
        } catch { context.rollback(); throw error }
        changeRevision += 1
        return first
    }

    /// Finish all arithmetic before changing any managed object, including repeated debits to one account.
    private func splitBalances(_ rows: [Transaction], reversing: Bool, requireVisible: Bool = false) throws -> [(AccountEntity, Money)] {
        var changes = [UUID: (AccountEntity, Money)]()
        for row in rows {
            guard row.type == .expense, row.amount.minorUnits > 0, let id = row.accountID else {
                throw SwiftDataBookkeepingStoreError.invalidCollection
            }
            let lookup = FetchDescriptor<AccountEntity>(predicate: #Predicate { $0.id == id })
            guard let account = try changes[id]?.0 ?? context.fetch(lookup).first else {
                // Like ordinary undo, leave a permanently removed account absent.
                if requireVisible { throw SwiftDataBookkeepingStoreError.accountNotFound }
                continue
            }
            if requireVisible && account.isHidden { throw SwiftDataBookkeepingStoreError.accountNotFound }
            let current = changes[id]?.1 ?? account.domainModel.balance
            let updated = try reversing ? current.adding(row.amount) : current.subtracting(row.amount)
            changes[id] = (account, updated)
        }
        return Array(changes.values)
    }

    private func insertTransaction(_ transaction: Transaction) {
        let entity = TransactionEntity(
            id: transaction.id,
            type: transaction.type,
            amount: transaction.amount,
            occurredAt: transaction.occurredAt,
            categoryID: transaction.categoryID,
            accountID: transaction.accountID,
            targetAccountID: transaction.targetAccountID,
            ledgerID: transaction.ledgerID,
            note: transaction.note,
            reimbursementID: transaction.reimbursementID,
            refundOfTransactionID: transaction.refundOfTransactionID,
            convertedAmountAtRecord: transaction.convertedAmountAtRecord,
            isSoftDeleted: false
        )
        entity.tagText = transaction.tags?.joined(separator: ",")
        entity.loanID = transaction.loanID
        entity.loanDue = transaction.loanDue
        entity.loanReminder = transaction.loanReminder
        entity.splitID = transaction.splitID
        entity.refundCategoryID = transaction.refundCategoryID
        context.insert(entity)
    }

    public func appendTransactions(_ transactions: [Transaction]) throws {
        try applyStatement(StatementBatch(transactions: transactions))
    }

    public func applyStatement(_ batch: StatementBatch) throws {
        do { try writeStatement(batch) }
        catch { context.rollback(); throw error }
    }

    private func writeStatement(_ batch: StatementBatch) throws {
        let writable = Set(try context.fetch(FetchDescriptor<LedgerEntity>()).filter { $0.archivedAt == nil }.map(\.id))
        guard batch.transactions.allSatisfy({ writable.contains($0.ledgerID) }),
              batch.resolutions.allSatisfy({ writable.contains($0.existing.ledgerID) && writable.contains($0.incoming.ledgerID) })
        else { throw SwiftDataBookkeepingStoreError.ledgerNotFound }
        let prior = try context.fetch(FetchDescriptor<TransactionEntity>())
        var ids = Set(prior.map(\.id))
        for tx in prior {
            if let id = tx.walletCredit { ids.insert(id) }
            if let id = tx.walletDebit { ids.insert(id) }
        }
        var transactions = batch.transactions
        let targets = Set(batch.resolutions.map { $0.existing.id })
        let linked = Dictionary(uniqueKeysWithValues: prior.filter { !$0.isSoftDeleted && targets.contains($0.id) }.map { ($0.id, $0) })
        var remaining: [UUID: Int64] = [:]
        var updates: [(TransactionEntity, WalletResolution)] = []
        var debits: Set<UUID> = []
        var credits: Set<UUID> = []
        let visible = batch.resolutions.contains { $0.kind == .refund } ? prior.filter { !$0.isSoftDeleted }.map(\.domainModel) : []
        for match in batch.resolutions {
            guard match.valid, let original = linked[match.existing.id], original.domainModel == match.existing,
                  let account = match.incoming.accountID, let entity = fetchAccountEntity(id: account), !entity.isHidden,
                  entity.currencyCode == match.incoming.amount.currencyCode else {
                throw SwiftDataBookkeepingStoreError.invalidCollection
            }
            if let refund = match.refund {
                let available = remaining[original.id] ?? CollectionState(expense: match.existing, records: visible).remaining.minorUnits
                guard available >= refund.amount.minorUnits else { throw SwiftDataBookkeepingStoreError.invalidCollection }
                remaining[original.id] = available - refund.amount.minorUnits
                transactions.append(refund)
            } else {
                guard ids.insert(match.incoming.id).inserted,
                      match.credit ? credits.insert(original.id).inserted : debits.insert(original.id).inserted
                else { throw SwiftDataBookkeepingStoreError.duplicateTransaction }
            }
            updates.append((original, match))
        }
        for transaction in transactions {
            guard transaction.proofCount == nil, transaction.tags.map({ !$0.isEmpty && RecordTags.valid($0) }) ?? true
            else { throw RecordProof.Failure.invalid }
            guard ids.insert(transaction.id).inserted else { throw SwiftDataBookkeepingStoreError.duplicateTransaction }
            try validateTransactionAccounts(
                type: transaction.type,
                amount: transaction.amount,
                accountID: transaction.accountID,
                targetAccountID: transaction.targetAccountID
            )
        }

        let loanRows = transactions.filter { $0.loanID != nil }
        if !loanRows.isEmpty {
            let ids = Set(loanRows.compactMap(\.loanID))
            let existing = prior.filter { !$0.isSoftDeleted && $0.loanID.map(ids.contains) == true }.map(\.domainModel)
            for group in Dictionary(grouping: loanRows + existing, by: \.loanID).values {
                guard Settlement.loan(group) != nil else { throw SwiftDataBookkeepingStoreError.invalidCollection }
            }
        }
        for (original, match) in updates {
            if match.kind == .refund { original.pendingRefund = true }
            else if match.credit { original.walletCredit = match.incoming.id }
            else { original.walletDebit = match.incoming.id }
        }
        for transaction in transactions {
            insertTransaction(transaction)
            if let accountID = transaction.accountID {
                try applyBalanceEffect(
                    type: transaction.type,
                    amount: transaction.amount,
                    accountID: accountID,
                    targetAccountID: transaction.targetAccountID
                )
            }
        }
        try save()
        changeRevision += 1
        objectWillChange.send()
    }

    @discardableResult
    public func updateTransaction(
        id: UUID,
        type: TransactionType,
        amount: Money,
        categoryID: UUID?,
        accountID: UUID,
        targetAccountID: UUID? = nil,
        note: String,
        occurredAt: Date? = nil,
        reimbursementID: UUID? = nil,
        refundOfTransactionID: UUID? = nil,
        convertedAmountAtRecord: Money? = nil,
        replaceConvertedAmountAtRecord: Bool = false
    ) throws -> Transaction {
        guard let transaction = fetchTransactionEntity(id: id) else {
            throw SwiftDataBookkeepingStoreError.transactionNotFound
        }

        try validateTransactionAccounts(
            type: type,
            amount: amount,
            accountID: accountID,
            targetAccountID: targetAccountID
        )

        guard transaction.loanID == nil else { throw SwiftDataBookkeepingStoreError.invalidCollection }
        let oldDomain = transaction.domainModel
        if type != oldDomain.type, try oldDomain.matchedPlan != nil || linkedPeriod(for: id) != nil {
            throw SwiftDataBookkeepingStoreError.invalidCategory
        }
        if oldDomain.splitID != nil || oldDomain.reimbursementID != nil || oldDomain.refundOfTransactionID != nil || oldDomain.pendingRefund == true {
            guard oldDomain.type == type, oldDomain.amount == amount else { throw SwiftDataBookkeepingStoreError.invalidCollection }
        }
        let updatedDomain = Transaction(
            id: transaction.id,
            type: type,
            amount: amount,
            occurredAt: occurredAt ?? transaction.occurredAt,
            categoryID: categoryID,
            accountID: accountID,
            targetAccountID: targetAccountID,
            ledgerID: transaction.ledgerID,
            note: note,
            reimbursementID: reimbursementID ?? oldDomain.reimbursementID,
            refundOfTransactionID: refundOfTransactionID ?? oldDomain.refundOfTransactionID,
            convertedAmountAtRecord: replaceConvertedAmountAtRecord
                ? convertedAmountAtRecord
                : (convertedAmountAtRecord ?? oldDomain.convertedAmountAtRecord)
        )

        let balanceChanged = oldDomain.type != type || oldDomain.amount != amount
            || oldDomain.accountID != accountID || oldDomain.targetAccountID != targetAccountID
        if !transaction.isSoftDeleted && balanceChanged {
            try updateBalances(reversing: oldDomain, applying: updatedDomain)
        }

        transaction.typeRawValue = type.rawValue
        transaction.amountMinorUnits = amount.minorUnits
        transaction.currencyCode = amount.currencyCode
        transaction.occurredAt = occurredAt ?? transaction.occurredAt
        transaction.categoryID = categoryID
        transaction.accountID = accountID
        transaction.targetAccountID = targetAccountID
        transaction.note = note
        transaction.reimbursementID = updatedDomain.reimbursementID
        transaction.refundOfTransactionID = updatedDomain.refundOfTransactionID
        transaction.convertedAmountMinorUnits = updatedDomain.convertedAmountAtRecord?.minorUnits
        transaction.convertedCurrencyCode = updatedDomain.convertedAmountAtRecord?.currencyCode
        do {
            try save()
        } catch {
            context.rollback()
            throw error
        }
        changeRevision += 1
        return transaction.domainModel
    }

    /// A settlement correction changes reporting only. Never replay the
    /// account movement or write back other fields from an old detail sheet.
    public func setLedgerConversion(_ amount: Money?, for expected: Transaction, ledgerCurrency: String) throws {
        guard let transaction = fetchTransactionEntity(id: expected.id), !transaction.isSoftDeleted,
              transaction.domainModel == expected, expected.type != .transfer,
              let ledger = fetchLedgerEntity(id: expected.ledgerID), ledger.currencyCode == ledgerCurrency,
              expected.amount.currencyCode != ledgerCurrency else {
            throw SwiftDataBookkeepingStoreError.invalidConversion
        }
        if let amount {
            guard amount.currencyCode == ledgerCurrency, amount.minorUnits > 0 else {
                throw SwiftDataBookkeepingStoreError.invalidConversion
            }
        }
        guard amount != expected.convertedAmountAtRecord else { return }
        transaction.convertedAmountMinorUnits = amount?.minorUnits
        transaction.convertedCurrencyCode = amount?.currencyCode
        do {
            try save()
        } catch {
            context.rollback()
            throw error
        }
        changeRevision += 1
    }

    @discardableResult
    public func updateTransactionCategories(ids: Set<UUID>, categoryID: UUID) throws -> Int {
        try changeTransactionCategories(ids: ids, categoryID: categoryID).count
    }

    @discardableResult
    public func changeTransactionCategories(
        ids: Set<UUID>,
        categoryID: UUID,
        expected: [UUID: Transaction]? = nil
    ) throws -> [BatchTransactionCategoryChange] {
        guard !ids.isEmpty else { return [] }
        guard let category = fetchCategoryEntity(id: categoryID), !category.isHidden,
              let targetKind = CategoryKind(rawValue: category.kindRawValue) else {
            throw SwiftDataBookkeepingStoreError.categoryNotFound
        }

        let transactions = try batchTransactions(ids)
        guard transactions.count == ids.count else {
            throw SwiftDataBookkeepingStoreError.transactionNotFound
        }

        for transaction in transactions {
            if let expected, expected[transaction.id] != transaction.domainModel {
                throw SwiftDataBookkeepingStoreError.transactionNotFound
            }
            guard transaction.loanID == nil, !transaction.isSoftDeleted,
                  let type = TransactionType(rawValue: transaction.typeRawValue),
                  let expectedKind = Self.categoryKind(for: type),
                  expectedKind == targetKind else {
                throw SwiftDataBookkeepingStoreError.invalidCategory
            }
        }

        let changes = transactions.map {
            BatchTransactionCategoryChange(transactionID: $0.id, previousCategoryID: $0.categoryID)
        }
        for transaction in transactions {
            transaction.categoryID = categoryID
        }
        do { try save() } catch { context.rollback(); throw error }
        changeRevision += 1
        objectWillChange.send()
        return changes
    }

    public func restoreTransactionCategories(_ changes: [BatchTransactionCategoryChange]) throws {
        guard !changes.isEmpty else { return }
        let transactionIDs = Set(changes.map(\.transactionID))
        guard transactionIDs.count == changes.count else {
            throw SwiftDataBookkeepingStoreError.transactionNotFound
        }

        let transactions = try batchTransactions(transactionIDs)
        guard transactions.count == changes.count else {
            throw SwiftDataBookkeepingStoreError.transactionNotFound
        }

        let categories = Dictionary(uniqueKeysWithValues: fetchCategoryEntities().map { ($0.id, $0.kindRawValue) })
        let previousCategories = Dictionary(uniqueKeysWithValues: changes.map {
            ($0.transactionID, $0.previousCategoryID)
        })
        for transaction in transactions {
            guard transaction.loanID == nil, !transaction.isSoftDeleted,
                  let type = TransactionType(rawValue: transaction.typeRawValue),
                  let expectedKind = Self.categoryKind(for: type),
                  let previousCategoryID = previousCategories[transaction.id] else {
                throw SwiftDataBookkeepingStoreError.invalidCategory
            }

            if let previousCategoryID, categories[previousCategoryID] != expectedKind.rawValue {
                throw SwiftDataBookkeepingStoreError.invalidCategory
            }
        }

        for transaction in transactions {
            transaction.categoryID = previousCategories[transaction.id]!
        }
        do { try save() } catch { context.rollback(); throw error }
        changeRevision += 1
        objectWillChange.send()
    }

    /// Bound the number of SQL parameters without issuing one fetch per selected row.
    private func batchTransactions(_ ids: Set<UUID>) throws -> [TransactionEntity] {
        let keys = Array(ids)
        var rows = [TransactionEntity]()
        rows.reserveCapacity(keys.count)
        let sliceSize = 400
        for start in stride(from: 0, to: keys.count, by: sliceSize) {
            let slice = Array(keys[start..<min(start + sliceSize, keys.count)])
            let request = FetchDescriptor<TransactionEntity>(predicate: #Predicate { slice.contains($0.id) })
            rows.append(contentsOf: try context.fetch(request))
        }
        return rows
    }

    private func linkedPeriod(for id: UUID) throws -> InstallmentPeriodEntity? {
        var query = FetchDescriptor<InstallmentPeriodEntity>(predicate: #Predicate { $0.transactionID == id })
        query.fetchLimit = 1
        return try context.fetch(query).first
    }

    private func setSplitDeleted(_ group: UUID, ledger: UUID, deleted: Bool) throws {
        let request = FetchDescriptor<TransactionEntity>(predicate: #Predicate { $0.splitID == group })
        let members = try context.fetch(request)
        guard members.count >= 2, members.allSatisfy({ $0.ledgerID == ledger && $0.isSoftDeleted != deleted }) else {
            throw SwiftDataBookkeepingStoreError.invalidCollection
        }
        if deleted {
            let query = FetchDescriptor<TransactionEntity>(predicate: #Predicate {
                !$0.isSoftDeleted && $0.ledgerID == ledger && ($0.reimbursementID != nil || $0.refundOfTransactionID != nil)
            })
            let ids = Set(members.map(\.id))
            for row in try context.fetch(query) where row.typeRawValue == TransactionType.income.rawValue {
                if row.reimbursementID.map(ids.contains) == true || row.refundOfTransactionID.map(ids.contains) == true {
                    throw SwiftDataBookkeepingStoreError.invalidCollection
                }
            }
        }
        if !deleted { try checkProofCapacity(adding: members.reduce(0) { $0 + ($1.proofBytes ?? 0) }) }
        let balances = try splitBalances(members.map(\.domainModel), reversing: deleted)
        do {
            for (account, amount) in balances { account.balanceMinorUnits = amount.minorUnits }
            for member in members { member.isSoftDeleted = deleted }
            try save()
        } catch { context.rollback(); throw error }
        changeRevision += 1
    }

    public func softDeleteTransaction(id: UUID) throws {
        guard let transaction = fetchTransactionEntity(id: id), !transaction.isSoftDeleted else { return }
        if let group = transaction.splitID { return try setSplitDeleted(group, ledger: transaction.ledgerID, deleted: true) }
        if transaction.loanID == id, try loanRows(id).count > 1 {
            throw SwiftDataBookkeepingStoreError.invalidCollection
        }
        if transaction.domainModel.type == .expense {
            // An imported refund can link to the original even without the pending flag.
            var refunds = FetchDescriptor<TransactionEntity>(predicate: #Predicate {
                !$0.isSoftDeleted && $0.refundOfTransactionID == id
            })
            refunds.fetchLimit = 1
            guard try context.fetch(refunds).isEmpty else { throw SwiftDataBookkeepingStoreError.invalidCollection }
            if transaction.reimbursementID != nil {
                let state = CollectionState(expense: transaction.domainModel, records: visibleTransactions(for: transaction.ledgerID))
                guard state.linked.isEmpty else { throw SwiftDataBookkeepingStoreError.invalidCollection }
            }
        }
        let period = try linkedPeriod(for: id)
        try updateBalances(reversing: transaction.domainModel, applying: nil)
        if let period {
            transaction.deletedPeriodID = period.id
            period.transactionID = nil
            period.isRecorded = false
            period.isPaid = false
        }
        transaction.isSoftDeleted = true
        do { try save() } catch { context.rollback(); throw error }
        changeRevision += 1
    }

    public func restoreTransaction(id: UUID) throws {
        guard let transaction = fetchTransactionEntity(id: id), transaction.isSoftDeleted else { return }
        if let group = transaction.splitID { return try setSplitDeleted(group, ledger: transaction.ledgerID, deleted: false) }
        try checkProofCapacity(adding: transaction.proofBytes ?? 0)
        if let loan = transaction.loanID, try Settlement.loan(loanRows(loan) + [transaction.domainModel]) == nil {
            throw SwiftDataBookkeepingStoreError.invalidCollection
        }
        if let originalID = transaction.reimbursementID ?? transaction.refundOfTransactionID,
           transaction.domainModel.type == .income, let original = fetchTransactionEntity(id: originalID) {
            let state = CollectionState(expense: original.domainModel, records: visibleTransactions(for: original.ledgerID))
            guard !original.isSoftDeleted, state.remaining.minorUnits >= transaction.amountMinorUnits,
                  state.kind == (transaction.reimbursementID == nil ? .refund : .reimbursement) else {
                throw SwiftDataBookkeepingStoreError.invalidCollection
            }
        }
        if let periodID = transaction.deletedPeriodID {
            guard let period = fetchInstallmentPeriodEntities().first(where: { $0.id == periodID }),
                  !period.isPaid, !period.isSkipped, period.transactionID == nil else {
                throw SwiftDataBookkeepingStoreError.duplicateTransaction
            }
            try updateBalances(reversing: nil, applying: transaction.domainModel)
            period.transactionID = id
            period.isPaid = true
            period.isRecorded = true
            transaction.deletedPeriodID = nil
        } else {
            try updateBalances(reversing: nil, applying: transaction.domainModel)
        }
        transaction.isSoftDeleted = false
        do { try save() } catch { context.rollback(); throw error }
        changeRevision += 1
    }

    @discardableResult
    public func updateCategoryVisibility(id: UUID, isHidden: Bool) throws -> NumiCore.Category {
        guard let category = fetchCategoryEntity(id: id) else {
            throw SwiftDataBookkeepingStoreError.categoryNotFound
        }

        category.isHidden = isHidden
        try save()
        changeRevision += 1
        objectWillChange.send()
        return category.domainModel
    }

    public func creditRecords(_ id: UUID) throws -> [Transaction] {
        let query = FetchDescriptor<TransactionEntity>(predicate: #Predicate {
            !$0.isSoftDeleted && ($0.accountID == id || $0.targetAccountID == id)
        })
        return try context.fetch(query).map(\.domainModel)
    }

    public func creditReminders(now: Date = Date()) throws -> [UUID: [Date]] {
        let cards = try context.fetch(FetchDescriptor<AccountEntity>()).map(\.domainModel)
        var result = [UUID: [Date]]()
        for card in cards where !card.isHidden && card.creditTerms?.remind == true {
            let rows = try creditRecords(card.id)
            result[card.id] = CreditStatement(account: card, records: rows, now: now)?.reminders(after: now)
        }
        return result
    }

    public func configureCredit(id: UUID, terms: CreditTerms) throws {
        guard let card = fetchAccountEntity(id: id), !card.isHidden, terms.valid(for: card.domainModel) else {
            throw SwiftDataBookkeepingStoreError.invalidCredit
        }
        card.creditData = try JSONEncoder().encode(terms)
        do { try save() } catch { context.rollback(); throw error }
        changeRevision += 1
    }

    @discardableResult
    public func repayCredit(cardID: UUID, from sourceID: UUID, amount: Money, ledgerID: UUID, note: String) throws -> Transaction {
        guard let card = fetchAccountEntity(id: cardID), !card.isHidden,
              card.domainModel.creditTerms?.valid(for: card.domainModel) == true,
              let source = fetchAccountEntity(id: sourceID), !source.isHidden, !source.domainModel.type.supportsCredit,
              fetchLedgerEntity(id: ledgerID) != nil, amount.minorUnits > 0,
              card.balanceMinorUnits <= -amount.minorUnits else { throw SwiftDataBookkeepingStoreError.invalidCredit }
        return try createTransaction(type: .transfer, amount: amount, categoryID: nil, accountID: sourceID,
                                     targetAccountID: cardID, ledgerID: ledgerID, note: note)
    }

    @discardableResult
    public func updateAccountVisibility(id: UUID, isHidden: Bool) throws -> Account {
        guard let account = fetchAccountEntity(id: id) else {
            throw SwiftDataBookkeepingStoreError.accountNotFound
        }

        account.isHidden = isHidden
        try save()
        changeRevision += 1
        objectWillChange.send()
        return account.domainModel
    }

    @discardableResult
    public func updateAccount(
        id: UUID,
        name: String,
        type: AccountType,
        balance: Money,
        isIncludedInAssets: Bool,
        isHidden: Bool,
        checkReason: String? = nil
    ) throws -> Account {
        guard let account = fetchAccountEntity(id: id) else {
            throw SwiftDataBookkeepingStoreError.accountNotFound
        }

        if let checkReason {
            let previous = account.domainModel
            guard previous.balance.currencyCode == balance.currencyCode else {
                throw Money.ArithmeticError.currencyMismatch(left: previous.balance.currencyCode, right: balance.currencyCode)
            }
            var checks = previous.checks ?? []
            checks.append(BalanceCheck(before: previous.balance, after: balance, reason: checkReason))
            account.checkData = try JSONEncoder().encode(checks)
        }
        account.name = name
        if !type.supportsCredit || balance.currencyCode != account.currencyCode { account.creditData = nil }
        account.typeRawValue = type.rawValue
        account.builtInKey = NumiBuiltInCatalog.builtInAccountKey(name: name, type: type)
        account.balanceMinorUnits = balance.minorUnits
        account.currencyCode = balance.currencyCode
        account.isIncludedInAssets = isIncludedInAssets
        account.isHidden = isHidden
        try save()
        changeRevision += 1
        objectWillChange.send()
        return account.domainModel
    }

    public func deleteScopedBudget(id: UUID, ledger: UUID) throws {
        guard let row = fetchBudgetSettingEntities().first(where: { $0.id == id && $0.ledgerID == ledger }),
              !row.domainModel.isGeneral else { throw CocoaError(.coderInvalidValue) }
        context.delete(row)
        do { try save() } catch { context.rollback(); throw error }
        changeRevision += 1
    }

    @discardableResult
    public func upsertBudgetSetting(
        period: BudgetPeriod,
        amount: Money,
        isEnabled: Bool,
        isRolloverEnabled: Bool? = nil,
        ledgerID: UUID,
        categoryID: UUID? = nil,
        accountID: UUID? = nil,
        cycle: BudgetCycle? = nil
    ) throws -> BudgetSetting {
        let setting: BudgetSettingEntity
        let existing = fetchBudgetSettingEntities().first(where: {
            $0.periodRawValue == period.rawValue && $0.ledgerID == ledgerID
                && $0.categoryID == categoryID && $0.accountID == accountID
                && (!period.isProject || $0.domainModel.cycle == cycle)
        })
        let schedule = cycle ?? existing?.domainModel.cycle ?? BudgetCycle()
        guard schedule.valid(for: period), !period.isProject || isRolloverEnabled != true else {
            throw CocoaError(.coderInvalidValue)
        }
        let encoded = try schedule.encoded()
        if let existing {
            setting = existing
        } else {
            setting = BudgetSettingEntity(
                id: UUID(), period: period, amount: amount, isEnabled: isEnabled,
                isRolloverEnabled: isRolloverEnabled ?? false, ledgerID: ledgerID,
                categoryID: categoryID, accountID: accountID
            )
            context.insert(setting)
        }

        setting.cycleData = encoded
        setting.periodRawValue = period.rawValue
        setting.amountMinorUnits = amount.minorUnits
        setting.currencyCode = amount.currencyCode
        setting.isEnabled = isEnabled
        if let isRolloverEnabled { setting.isRolloverEnabled = isRolloverEnabled }
        setting.categoryID = categoryID
        setting.accountID = accountID
        do { try save() } catch { context.rollback(); throw error }
        changeRevision += 1
        objectWillChange.send()
        return setting.domainModel
    }

    @discardableResult
    public func updateBudgetSetting(
        id: UUID,
        period: BudgetPeriod,
        amount: Money,
        isEnabled: Bool,
        categoryID: UUID?,
        accountID: UUID?,
        isRolloverEnabled: Bool? = nil,
        cycle: BudgetCycle? = nil
    ) throws -> Bool {
        guard let setting = fetchBudgetSettingEntities().first(where: { $0.id == id }) else {
            return false
        }

        let schedule = cycle ?? (setting.periodRawValue == period.rawValue ? setting.domainModel.cycle : BudgetCycle())
        guard schedule.valid(for: period), !period.isProject || !(isRolloverEnabled ?? setting.isRolloverEnabled) else {
            throw CocoaError(.coderInvalidValue)
        }
        setting.cycleData = try schedule.encoded()
        setting.periodRawValue = period.rawValue
        setting.amountMinorUnits = amount.minorUnits
        setting.currencyCode = amount.currencyCode
        setting.isEnabled = isEnabled
        if let isRolloverEnabled {
            setting.isRolloverEnabled = isRolloverEnabled
        }
        setting.categoryID = categoryID
        setting.accountID = accountID
        do { try save() } catch { context.rollback(); throw error }
        changeRevision += 1
        objectWillChange.send()
        return true
    }

    private func applyBalanceEffect(type: TransactionType, amount: Money, accountID: UUID, targetAccountID: UUID?) throws {
        let transaction = Transaction(type: type, amount: amount, accountID: accountID, targetAccountID: targetAccountID)
        try updateBalances(reversing: nil, applying: transaction)
    }

    private func validateTransactionAccounts(
        type: TransactionType,
        amount: Money,
        accountID: UUID?,
        targetAccountID: UUID?
    ) throws {
        guard let accountID else { throw SwiftDataBookkeepingStoreError.accountNotFound }
        guard let source = fetchAccountEntity(id: accountID) else {
            throw SwiftDataBookkeepingStoreError.accountNotFound
        }
        guard source.currencyCode == amount.currencyCode else {
            throw type == .transfer
                ? SwiftDataBookkeepingStoreError.transferCurrencyMismatch
                : SwiftDataBookkeepingStoreError.accountCurrencyMismatch
        }
        guard type == .transfer else { return }
        guard let targetAccountID else {
            throw SwiftDataBookkeepingStoreError.transferTargetRequired
        }
        guard accountID != targetAccountID else {
            throw SwiftDataBookkeepingStoreError.transferAccountsMustDiffer
        }
        guard let target = fetchAccountEntity(id: targetAccountID) else {
            throw SwiftDataBookkeepingStoreError.accountNotFound
        }
        guard target.currencyCode == amount.currencyCode else {
            throw SwiftDataBookkeepingStoreError.transferCurrencyMismatch
        }
    }

    private func updateBalances(reversing oldTransaction: Transaction?, applying newTransaction: Transaction?) throws {
        var balancesByAccountID: [UUID: Money] = [:]

        func balance(for accountID: UUID) throws -> Money? {
            if let balance = balancesByAccountID[accountID] {
                return balance
            }
            guard let account = fetchAccountEntity(id: accountID) else { return nil }
            let balance = Money(minorUnits: account.balanceMinorUnits, currencyCode: account.currencyCode)
            balancesByAccountID[accountID] = balance
            return balance
        }

        if let oldTransaction {
            try oldTransaction.reversalAdjustments().forEach { accountID, effect in
                guard var current = try balance(for: accountID) else { return }
                current = try effect.apply(to: current)
                balancesByAccountID[accountID] = current
            }
        }

        if let newTransaction {
            try newTransaction.balanceAdjustments().forEach { accountID, effect in
                guard var current = try balance(for: accountID) else { return }
                current = try effect.apply(to: current)
                balancesByAccountID[accountID] = current
            }
        }

        for (accountID, balance) in balancesByAccountID {
            guard let account = fetchAccountEntity(id: accountID) else { continue }
            account.balanceMinorUnits = balance.minorUnits
            account.currencyCode = balance.currencyCode
        }
    }

    private func fetchLedgerEntities() -> [LedgerEntity] {
        let descriptor = FetchDescriptor<LedgerEntity>(sortBy: [SortDescriptor(\.name)])
        return (try? context.fetch(descriptor)) ?? []
    }

    private func fetchLedgerEntity(id: UUID) -> LedgerEntity? {
        let descriptor = FetchDescriptor<LedgerEntity>(predicate: #Predicate { $0.id == id })
        return try? context.fetch(descriptor).first
    }

    private func fetchCategoryEntities() -> [CategoryEntity] {
        let descriptor = FetchDescriptor<CategoryEntity>(sortBy: [
            SortDescriptor(\.kindRawValue),
            SortDescriptor(\.sortOrder)
        ])
        return (try? context.fetch(descriptor)) ?? []
    }

    private func fetchCategoryEntity(id: UUID) -> CategoryEntity? {
        let descriptor = FetchDescriptor<CategoryEntity>(predicate: #Predicate { $0.id == id })
        return try? context.fetch(descriptor).first
    }

    private static func categoryKind(for type: TransactionType) -> CategoryKind? {
        switch type {
        case .expense: .expense
        case .income: .income
        case .transfer: nil
        }
    }

    private func fetchAccountEntities() -> [AccountEntity] {
        let descriptor = FetchDescriptor<AccountEntity>(sortBy: [SortDescriptor(\.name)])
        return (try? context.fetch(descriptor)) ?? []
    }

    private func fetchTransactionEntities(includeDeleted: Bool) -> [TransactionEntity] {
        var descriptor = FetchDescriptor<TransactionEntity>(sortBy: [SortDescriptor(\.occurredAt, order: .reverse)])
        if !includeDeleted {
            descriptor.predicate = #Predicate { !$0.isSoftDeleted }
        }
        return (try? context.fetch(descriptor)) ?? []
    }

    private func fetchBudgetSettingEntities() -> [BudgetSettingEntity] {
        let descriptor = FetchDescriptor<BudgetSettingEntity>(sortBy: [SortDescriptor(\.periodRawValue)])
        return (try? context.fetch(descriptor)) ?? []
    }

    private func fetchTransactionEntity(id: UUID) -> TransactionEntity? {
        let descriptor = FetchDescriptor<TransactionEntity>(predicate: #Predicate { $0.id == id })
        return try? context.fetch(descriptor).first
    }

    private func fetchAccountEntity(id: UUID) -> AccountEntity? {
        let descriptor = FetchDescriptor<AccountEntity>(predicate: #Predicate { $0.id == id })
        return try? context.fetch(descriptor).first
    }

    private func save() throws {
        if context.hasChanges {
            try context.save()
        }
    }

    private static func defaultExpenseCategories() -> [(key: String, name: String, icon: String)] {
        NumiBuiltInCatalog.defaultExpenseCategories.map { item in
            (key: item.key, name: NumiLocalized.string(item.key), icon: item.icon)
        }
    }

    private static func defaultIncomeCategories() -> [(key: String, name: String, icon: String)] {
        NumiBuiltInCatalog.defaultIncomeCategories.map { item in
            (key: item.key, name: NumiLocalized.string(item.key), icon: item.icon)
        }
    }
}

public enum SwiftDataBookkeepingStoreError: Error, Equatable {
    case accountNotFound
    case accountCurrencyMismatch
    case categoryNotFound
    case invalidCategory
    case transactionNotFound
    case invalidCollection
    case invalidCredit
    case invalidConversion
    case duplicateTransaction
    case ledgerNotFound
    case transferTargetRequired
    case transferAccountsMustDiffer
    case transferCurrencyMismatch
    case installmentPeriodNotFound
    case installmentPlanNotFound
    case installmentCurrencyMismatch
    case installmentPeriodSkipped
    case invalidSubscriptionSchedule
}

private enum BalanceAdjustment {
    case add(Money)
    case subtract(Money)

    func apply(to balance: Money) throws -> Money {
        switch self {
        case .add(let money):
            try balance.adding(money)
        case .subtract(let money):
            try balance.subtracting(money)
        }
    }
}

private extension Transaction {
    func balanceAdjustments() -> [(UUID, BalanceAdjustment)] {
        switch type {
        case .expense:
            guard let accountID else { return [] }
            return [(accountID, .subtract(amount))]
        case .income:
            guard let accountID else { return [] }
            return [(accountID, .add(amount))]
        case .transfer:
            guard let accountID, let targetAccountID else { return [] }
            return [
                (accountID, .subtract(amount)),
                (targetAccountID, .add(amount))
            ]
        }
    }

    func reversalAdjustments() -> [(UUID, BalanceAdjustment)] {
        switch type {
        case .expense:
            guard let accountID else { return [] }
            return [(accountID, .add(amount))]
        case .income:
            guard let accountID else { return [] }
            return [(accountID, .subtract(amount))]
        case .transfer:
            guard let accountID, let targetAccountID else { return [] }
            return [
                (accountID, .add(amount)),
                (targetAccountID, .subtract(amount))
            ]
        }
    }
}

private extension LedgerEntity {
    var domainModel: Ledger {
        var ledger = Ledger(id: id, name: name, builtInKey: builtInKey, currencyCode: currencyCode)
        ledger.sortOrder = sortOrder
        ledger.archivedAt = archivedAt
        return ledger
    }
}

private extension CategoryEntity {
    var domainModel: NumiCore.Category {
        NumiCore.Category(
            id: id,
            kind: CategoryKind(rawValue: kindRawValue) ?? .expense,
            name: name,
            builtInKey: builtInKey,
            icon: icon,
            isHidden: isHidden,
            sortOrder: sortOrder
        )
    }
}

private extension AccountEntity {
    var domainModel: Account {
        var result = Account(
            id: id,
            name: name,
            builtInKey: builtInKey,
            type: AccountType(rawValue: typeRawValue) ?? .other,
            balance: Money(minorUnits: balanceMinorUnits, currencyCode: currencyCode),
            isIncludedInAssets: isIncludedInAssets,
            isHidden: isHidden
        )
        result.creditTerms = creditData.flatMap { try? JSONDecoder().decode(CreditTerms.self, from: $0) }
        result.checks = checkData.flatMap { try? JSONDecoder().decode([BalanceCheck].self, from: $0) }
        return result
    }
}

private extension TransactionEntity {
    func readProofs() throws -> [Data] {
        guard let proofData else { return [] }
        return try PropertyListDecoder().decode([Data].self, from: proofData)
    }

    func writeProofs(_ pages: [Data]) throws {
        proofData = pages.isEmpty ? nil : try PropertyListEncoder().encode(pages)
        proofCount = pages.isEmpty ? nil : pages.count
        proofBytes = pages.isEmpty ? nil : pages.reduce(0) { $0 + $1.count }
    }

    var domainModel: Transaction {
        var result = Transaction(
            id: id,
            type: TransactionType(rawValue: typeRawValue) ?? .expense,
            amount: Money(minorUnits: amountMinorUnits, currencyCode: currencyCode),
            occurredAt: occurredAt,
            categoryID: categoryID,
            accountID: accountID,
            targetAccountID: targetAccountID,
            ledgerID: ledgerID,
            note: note,
            reimbursementID: reimbursementID,
            refundOfTransactionID: refundOfTransactionID,
            convertedAmountAtRecord: {
                guard let convertedAmountMinorUnits, let convertedCurrencyCode else { return nil }
                return Money(minorUnits: convertedAmountMinorUnits, currencyCode: convertedCurrencyCode)
            }()
        )
        result.tags = tagText?.components(separatedBy: ",")
        result.proofCount = proofCount
        result.matchedPlan = matchedPlan
        result.planDueDate = planDueDate
        result.loanID = loanID
        result.loanDue = loanDue
        result.loanReminder = loanReminder
        result.splitID = splitID
        result.walletDebit = walletDebit
        result.walletCredit = walletCredit
        result.pendingRefund = pendingRefund
        result.refundCategoryID = refundCategoryID
        return result
    }
}

private extension BudgetCycle {
    func encoded() throws -> Data? {
        self == BudgetCycle() ? nil : try PropertyListEncoder().encode(self)
    }
}

private extension BudgetSettingEntity {
    var domainModel: BudgetSetting {
        BudgetSetting(
            id: id,
            period: BudgetPeriod(rawValue: periodRawValue) ?? .month,
            amount: Money(minorUnits: amountMinorUnits, currencyCode: currencyCode),
            isEnabled: isEnabled,
            isRolloverEnabled: isRolloverEnabled,
            ledgerID: ledgerID,
            categoryID: categoryID,
            accountID: accountID,
            cycle: cycleData.flatMap { try? PropertyListDecoder().decode(BudgetCycle.self, from: $0) } ?? BudgetCycle()
        )
    }
}

private extension SubscriptionEntity {
    func setBillingDate(from subscription: Subscription) throws {
        termsData = try subscription.terms.map { try PropertyListEncoder().encode($0) }
        nextBillingDate = subscription.nextBillingDate
        originalBillingDay = subscription.originalBillingDay
    }

    var domainModel: Subscription {
        let customInterval = customIntervalValue.flatMap { value in
            customIntervalUnitRawValue
                .flatMap(SubscriptionIntervalUnit.init(rawValue:))
                .flatMap { SubscriptionInterval(value: value, unit: $0) }
        }
        var result = Subscription(
            id: id,
            ledgerID: ledgerID,
            name: name,
            amount: Money(minorUnits: amountMinorUnits, currencyCode: currencyCode),
            cycle: SubscriptionCycle(rawValue: cycleRawValue) ?? .monthly,
            customInterval: customInterval,
            categoryID: categoryID,
            accountID: accountID,
            nextBillingDate: nextBillingDate,
            isEnabled: isEnabled,
            note: note
        )
        result.logo = logoData.flatMap { try? PropertyListDecoder().decode(PlanLogo.self, from: $0) }
        result.originalBillingDay = originalBillingDay
        if let termsData {
            result.terms = try? PropertyListDecoder().decode(SubscriptionTerms.self, from: termsData)
            if result.terms == nil { result.isEnabled = false }
        }
        result.confirmationOverride = confirmationOverride
        return result
    }
}

private extension InstallmentPlanEntity {
    var domainModel: InstallmentPlan {
        var result = InstallmentPlan(
            id: id,
            ledgerID: ledgerID,
            name: name,
            totalAmount: Money(minorUnits: totalAmountMinorUnits, currencyCode: currencyCode),
            feePerPeriod: Money(minorUnits: feePerPeriodMinorUnits, currencyCode: currencyCode),
            periodCount: periodCount,
            firstPaymentDate: firstPaymentDate,
            accountID: accountID,
            categoryID: categoryID,
            note: note
        )
        result.logo = logoData.flatMap { try? PropertyListDecoder().decode(PlanLogo.self, from: $0) }
        return result
    }
}

private extension InstallmentPeriodEntity {
    var domainModel: InstallmentPeriod {
        InstallmentPeriod(
            id: id,
            planID: planID,
            periodIndex: periodIndex,
            dueDate: dueDate,
            isRecorded: isRecorded,
            isPaid: isPaid,
            isSkipped: isSkipped,
            transactionID: transactionID
        )
    }
}
