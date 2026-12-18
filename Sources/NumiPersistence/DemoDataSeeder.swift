import Foundation
import NumiCore

public enum DemoDataProfile: String, CaseIterable, Sendable {
    #if DEBUG
    case growthPostcards = "growth_postcards"
    case financialReview = "financial_review"
    case ledgerOverview = "ledger_overview"
    #endif
    case empty
    case foreignExpense = "foreign_expense"
    case showcase
    case screenshotShowcase = "screenshot_showcase"
    case plansFocus = "plans_focus"
}

@MainActor
public enum DemoDataSeeder {
    public static func seed(
        profile: DemoDataProfile,
        into store: SwiftDataBookkeepingStore,
        resetBeforeSeeding: Bool
    ) throws {
        if resetBeforeSeeding {
            try store.resetAllData()
        }

        try store.seedDefaultsIfNeeded()

        switch profile {
        #if DEBUG
        case .growthPostcards:
            guard store.visibleTransactions.isEmpty, let ledger = store.defaultLedger() else { return }
            let cash = try account(type: .cash, in: store)
            let food = try category(icon: "acai-bowl", in: store)
            let travel = try category(icon: "airplane", in: store)
            let now = Date()
            for offset in 0..<31 {
                let trip = offset == 20
                try createExpense(store, amount: "12.50", categoryID: trip ? travel.id : food.id,
                                  accountID: cash.id, ledgerID: ledger.id, note: trip ? "Private trip" : "早餐",
                                  daysAgo: offset, now: now)
            }
        case .ledgerOverview:
            guard store.visibleTransactions.isEmpty, let home = store.defaultLedger() else { return }
            let bank = try account(type: .debitCard, in: store)
            let cash = try account(type: .cash, in: store)
            let food = try category(icon: "acai-bowl", in: store)
            let salary = try category(icon: "cash", in: store)
            _ = try store.createAccount(name: "Savings", type: .debitCard, balance: Money(minorUnits: 350000, currencyCode: "CNY"))
            let travel = try store.createLedger(name: "Travel", currencyCode: "CNY")
            let old = try store.createLedger(name: "Studio", currencyCode: "USD")
            let card = try store.createAccount(name: "Card", type: .debitCard, balance: .zero(currencyCode: "USD"),
                                               isIncludedInAssets: false)
            try store.createTransaction(type: .income, amount: Money(minorUnits: 800000, currencyCode: "CNY"),
                categoryID: salary.id, accountID: bank.id, ledgerID: home.id, note: "Pay")
            try store.createTransaction(type: .expense, amount: Money(minorUnits: 12650, currencyCode: "CNY"),
                categoryID: food.id, accountID: bank.id, ledgerID: home.id, note: "Lunch")
            try store.createTransaction(type: .expense, amount: Money(minorUnits: 48000, currencyCode: "CNY"),
                categoryID: food.id, accountID: cash.id, ledgerID: travel.id, note: "Dinner")
            try store.createTransaction(type: .transfer, amount: Money(minorUnits: 10000, currencyCode: "CNY"),
                categoryID: nil, accountID: bank.id, targetAccountID: cash.id, ledgerID: travel.id, note: "ATM")
            try store.createTransaction(type: .expense, amount: Money(minorUnits: 1200, currencyCode: "USD"),
                categoryID: food.id, accountID: card.id, ledgerID: old.id, note: "Coffee")
            try store.reorderLedgers([home.id, travel.id, old.id], replacing: store.ledgers.activeLedgers.map(\.id))
            try store.setLedgerArchived(true, id: old.id, currentID: home.id)
            UserDefaults.standard.set(home.id.uuidString, forKey: "app.currentLedgerID")
        case .financialReview:
            guard store.visibleTransactions.isEmpty, let ledger = store.defaultLedger() else { return }
            let bank = try account(type: .debitCard, in: store)
            try seedScreenshotShowcase(into: store)
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: Date())
            let food = try category(icon: "acai-bowl", in: store)
            let salary = try category(icon: "cash", in: store)
            let media = try category(icon: "digital-certificate", in: store)
            let price = Money(minorUnits: 2800, currencyCode: ledger.currencyCode)
            let plan = Subscription(ledgerID: ledger.id, name: "Music", amount: price, cycle: .monthly,
                categoryID: media.id, accountID: bank.id, nextBillingDate: calendar.date(byAdding: .day, value: 5, to: today)!)
            try store.createSubscription(plan)
            try store.createSubscription(Subscription(ledgerID: ledger.id, name: "Music", amount: price, cycle: .monthly,
                categoryID: media.id, accountID: bank.id, nextBillingDate: calendar.date(byAdding: .day, value: 9, to: today)!))
            for offset in 0...12 {
                let day = calendar.dateInterval(of: .month, for: calendar.date(byAdding: .month, value: -offset, to: today)!)!.start
                _ = try store.createTransaction(type: .expense, amount: price, categoryID: media.id, accountID: bank.id,
                    ledgerID: ledger.id, note: plan.name, occurredAt: day, matchedPlan: plan.id, planDueDate: day)
                _ = try store.createTransaction(type: .expense, amount: Money(minorUnits: 6400, currencyCode: "CNY"),
                    categoryID: food.id, accountID: bank.id, ledgerID: ledger.id, note: "Lunch", occurredAt: day)
                _ = try store.createTransaction(type: .income, amount: Money(minorUnits: 25000, currencyCode: "CNY"),
                    categoryID: salary.id, accountID: bank.id, ledgerID: ledger.id, note: "Studio", occurredAt: day)
            }
        #endif
        case .empty:
            return
        case .foreignExpense:
            guard let ledger = store.defaultLedger(), store.visibleTransactions.isEmpty else { return }
            let card = try store.createAccount(name: "Travel Card", type: .debitCard,
                                               balance: .zero(currencyCode: "USD"))
            let food = try category(icon: "acai-bowl", in: store)
            _ = try store.createTransaction(type: .expense, amount: Money(minorUnits: 1250, currencyCode: "USD"),
                                            categoryID: food.id, accountID: card.id, ledgerID: ledger.id, note: "Cafe")
        case .showcase:
            if isAlreadySeeded(store, marker: showcaseMarker) { return }
            try seedShowcase(into: store)
        case .screenshotShowcase:
            if isAlreadySeeded(store, marker: screenshotMarker) { return }
            try seedScreenshotShowcase(into: store)
        case .plansFocus:
            if isAlreadySeeded(store, marker: plansMarker) { return }
            try seedPlansFocus(into: store)
        }
    }

    public static func profile(from environment: [String: String]) -> DemoDataProfile? {
        guard let rawValue = environment["NUMI_SEED_PROFILE"]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawValue.isEmpty else {
            return nil
        }
        return DemoDataProfile(rawValue: rawValue)
    }

    public static func shouldReset(from environment: [String: String]) -> Bool {
        let rawValue = environment["NUMI_SEED_RESET"]?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return rawValue == "1" || rawValue == "true" || rawValue == "yes"
    }

    private static let showcaseMarker = "__numi_demo_showcase__"
    private static let screenshotMarker = "__numi_demo_screenshot_showcase__"
    private static let plansMarker = "__numi_demo_plans_focus__"

    private static func seedShowcase(into store: SwiftDataBookkeepingStore) throws {
        guard let ledgerID = store.defaultLedger()?.id else { return }
        let cash = try account(type: .cash, in: store)
        let bank = try account(type: .debitCard, in: store)
        let food = try category(icon: "acai-bowl", in: store)
        let transport = try category(icon: "articulated-bus", in: store)
        let shopping = try category(icon: "bag-of-groceries", in: store)
        let housing = try category(icon: "apartment-building", in: store)
        let subscription = try category(icon: "digital-certificate", in: store)
        let salary = try category(icon: "cash", in: store)
        let refund = try category(icon: "atm-cash-machine", in: store)
        let sideJob = try category(icon: "briefcase", in: store)

        let card = try store.updateAccount(
            id: bank.id,
            name: "招商银行卡",
            type: .debitCard,
            balance: Money(decimalString: "6480.25", currencyCode: "CNY"),
            isIncludedInAssets: true,
            isHidden: false
        )
        let alipay = try store.createAccount(
            name: "支付宝",
            type: .alipay,
            balance: Money(decimalString: "1320.60", currencyCode: "CNY"),
            isIncludedInAssets: true,
            isHidden: false
        )
        let wechat = try store.createAccount(
            name: "微信钱包",
            type: .wechat,
            balance: Money(decimalString: "486.20", currencyCode: "CNY"),
            isIncludedInAssets: true,
            isHidden: false
        )
        let credit = try store.createAccount(
            name: "招商信用卡",
            type: .creditCard,
            balance: Money(decimalString: "-1688.40", currencyCode: "CNY"),
            isIncludedInAssets: false,
            isHidden: false
        )

        let now = Date()
        try createExpense(store, amount: "18.00", categoryID: food.id, accountID: cash.id, ledgerID: ledgerID, note: "早餐 豆浆油条", daysAgo: 0, now: now)
        try createExpense(store, amount: "32.00", categoryID: food.id, accountID: card.id, ledgerID: ledgerID, note: "午餐 轻食沙拉", daysAgo: 0, now: now)
        try createExpense(store, amount: "24.50", categoryID: food.id, accountID: alipay.id, ledgerID: ledgerID, note: "下午咖啡", daysAgo: 1, now: now)
        try createExpense(store, amount: "14.00", categoryID: transport.id, accountID: wechat.id, ledgerID: ledgerID, note: "地铁通勤", daysAgo: 1, now: now)
        try createExpense(store, amount: "399.00", categoryID: shopping.id, accountID: card.id, ledgerID: ledgerID, note: "收纳补货", daysAgo: 2, now: now)
        try createExpense(store, amount: "980.00", categoryID: housing.id, accountID: bank.id, ledgerID: ledgerID, note: "房租分摊", daysAgo: 4, now: now)
        try createExpense(store, amount: "68.00", categoryID: subscription.id, accountID: credit.id, ledgerID: ledgerID, note: "iCloud+ 年费分摊", daysAgo: 5, now: now)

        try createIncome(store, amount: "9200.00", categoryID: salary.id, accountID: card.id, ledgerID: ledgerID, note: "六月工资", daysAgo: 8, now: now)
        try createIncome(store, amount: "600.00", categoryID: sideJob.id, accountID: alipay.id, ledgerID: ledgerID, note: "周末拍摄", daysAgo: 6, now: now)
        try createIncome(store, amount: "88.00", categoryID: refund.id, accountID: wechat.id, ledgerID: ledgerID, note: "外卖退款", daysAgo: 3, now: now)

        _ = try store.createTransaction(
            type: .transfer,
            amount: Money(decimalString: "2000.00", currencyCode: "CNY"),
            categoryID: nil,
            accountID: card.id,
            targetAccountID: alipay.id,
            ledgerID: ledgerID,
            note: "月初转入日常消费",
            occurredAt: offsetDate(now, daysAgo: 7)
        )

        try store.upsertBudgetSetting(
            period: .week,
            amount: Money(decimalString: "500.00", currencyCode: "CNY"),
            isEnabled: true,
            ledgerID: ledgerID
        )
        try store.upsertBudgetSetting(
            period: .month,
            amount: Money(decimalString: "4800.00", currencyCode: "CNY"),
            isEnabled: true,
            ledgerID: ledgerID
        )

        try createMarkerTransaction(store, accountID: cash.id, ledgerID: ledgerID, note: showcaseMarker, now: now)
    }

    private static func seedPlansFocus(into store: SwiftDataBookkeepingStore) throws {
        guard let ledgerID = store.defaultLedger()?.id else { return }
        let bank = try account(type: .debitCard, in: store)
        let food = try category(icon: "acai-bowl", in: store)
        let shopping = try category(icon: "bag-of-groceries", in: store)
        let transport = try category(icon: "articulated-bus", in: store)
        let salary = try category(icon: "cash", in: store)

        let now = Date()
        try createIncome(store, amount: "8600.00", categoryID: salary.id, accountID: bank.id, ledgerID: ledgerID, note: "月收入", daysAgo: 9, now: now)
        try createExpense(store, amount: "980.00", categoryID: food.id, accountID: bank.id, ledgerID: ledgerID, note: "餐饮累计", daysAgo: 1, now: now)
        try createExpense(store, amount: "1280.00", categoryID: shopping.id, accountID: bank.id, ledgerID: ledgerID, note: "家居采购", daysAgo: 2, now: now)
        try createExpense(store, amount: "360.00", categoryID: transport.id, accountID: bank.id, ledgerID: ledgerID, note: "打车与通勤", daysAgo: 3, now: now)

        try store.upsertBudgetSetting(
            period: .week,
            amount: Money(decimalString: "350.00", currencyCode: "CNY"),
            isEnabled: true,
            ledgerID: ledgerID
        )
        try store.upsertBudgetSetting(
            period: .month,
            amount: Money(decimalString: "2400.00", currencyCode: "CNY"),
            isEnabled: true,
            ledgerID: ledgerID
        )

        try createMarkerTransaction(store, accountID: bank.id, ledgerID: ledgerID, note: plansMarker, now: now)
    }

    private static func seedScreenshotShowcase(into store: SwiftDataBookkeepingStore) throws {
        guard let ledgerID = store.defaultLedger()?.id else { return }
        let cash = try account(type: .cash, in: store)
        let bank = try account(type: .debitCard, in: store)
        let food = try category(icon: "acai-bowl", in: store)
        let transport = try category(icon: "articulated-bus", in: store)
        let shopping = try category(icon: "bag-of-groceries", in: store)
        let entertainment = try category(icon: "cinema-clapperboard", in: store)
        let housing = try category(icon: "apartment-building", in: store)
        let salary = try category(icon: "cash", in: store)
        let sideJob = try category(icon: "briefcase", in: store)
        let refund = try category(icon: "atm-cash-machine", in: store)

        let mainBank = try store.updateAccount(
            id: bank.id,
            name: "招商银行卡",
            type: .debitCard,
            balance: Money(decimalString: "12580.90", currencyCode: "CNY"),
            isIncludedInAssets: true,
            isHidden: false
        )
        let alipay = try store.createAccount(
            name: "支付宝",
            type: .alipay,
            balance: Money(decimalString: "1680.80", currencyCode: "CNY"),
            isIncludedInAssets: true,
            isHidden: false
        )
        let wechat = try store.createAccount(
            name: "微信钱包",
            type: .wechat,
            balance: Money(decimalString: "860.30", currencyCode: "CNY"),
            isIncludedInAssets: true,
            isHidden: false
        )
        let emergency = try store.createAccount(
            name: "应急金",
            type: .virtual,
            balance: Money(decimalString: "5000.00", currencyCode: "CNY"),
            isIncludedInAssets: true,
            isHidden: false
        )
        let credit = try store.createAccount(
            name: "招商信用卡",
            type: .creditCard,
            balance: Money(decimalString: "-920.50", currencyCode: "CNY"),
            isIncludedInAssets: false,
            isHidden: false
        )

        let now = Date()
        try createExpense(store, amount: "28.00", categoryID: food.id, accountID: cash.id, ledgerID: ledgerID, note: "早餐 三明治和美式", daysAgo: 0, now: now)
        try createExpense(store, amount: "76.50", categoryID: food.id, accountID: alipay.id, ledgerID: ledgerID, note: "团队午餐", daysAgo: 1, now: now)
        try createExpense(store, amount: "32.00", categoryID: food.id, accountID: wechat.id, ledgerID: ledgerID, note: "夜间水果补给", daysAgo: 3, now: now)
        try createExpense(store, amount: "46.00", categoryID: transport.id, accountID: wechat.id, ledgerID: ledgerID, note: "周内通勤", daysAgo: 2, now: now)
        try createExpense(store, amount: "410.00", categoryID: shopping.id, accountID: credit.id, ledgerID: ledgerID, note: "书桌收纳整理", daysAgo: 4, now: now)
        try createExpense(store, amount: "114.00", categoryID: entertainment.id, accountID: alipay.id, ledgerID: ledgerID, note: "周末市集和展览", daysAgo: 5, now: now)
        try createExpense(store, amount: "960.00", categoryID: housing.id, accountID: mainBank.id, ledgerID: ledgerID, note: "本月房租分摊", daysAgo: 7, now: now)
        try createExpense(store, amount: "1400.00", categoryID: shopping.id, accountID: mainBank.id, ledgerID: ledgerID, note: "年度设备维护", daysAgo: 9, now: now)

        try createIncome(store, amount: "9800.00", categoryID: salary.id, accountID: mainBank.id, ledgerID: ledgerID, note: "六月工资", daysAgo: 10, now: now)
        try createIncome(store, amount: "1580.00", categoryID: sideJob.id, accountID: alipay.id, ledgerID: ledgerID, note: "品牌插画项目", daysAgo: 6, now: now)
        try createIncome(store, amount: "350.00", categoryID: refund.id, accountID: wechat.id, ledgerID: ledgerID, note: "差旅报销", daysAgo: 2, now: now)

        _ = try store.createTransaction(
            type: .transfer,
            amount: Money(decimalString: "1500.00", currencyCode: "CNY"),
            categoryID: nil,
            accountID: mainBank.id,
            targetAccountID: emergency.id,
            ledgerID: ledgerID,
            note: "月初储蓄分配",
            occurredAt: offsetDate(now, daysAgo: 8)
        )
        _ = try store.createTransaction(
            type: .transfer,
            amount: Money(decimalString: "600.00", currencyCode: "CNY"),
            categoryID: nil,
            accountID: mainBank.id,
            targetAccountID: alipay.id,
            ledgerID: ledgerID,
            note: "补充日常开销",
            occurredAt: offsetDate(now, daysAgo: 1)
        )

        try store.upsertBudgetSetting(
            period: .week,
            amount: Money(decimalString: "850.00", currencyCode: "CNY"),
            isEnabled: true,
            ledgerID: ledgerID
        )
        try store.upsertBudgetSetting(
            period: .month,
            amount: Money(decimalString: "5200.00", currencyCode: "CNY"),
            isEnabled: true,
            ledgerID: ledgerID
        )

        try createMarkerTransaction(store, accountID: cash.id, ledgerID: ledgerID, note: screenshotMarker, now: now)
    }

    private static func isAlreadySeeded(_ store: SwiftDataBookkeepingStore, marker: String) -> Bool {
        store.allTransactions.contains { $0.note == marker }
    }

    private static func account(type: AccountType, in store: SwiftDataBookkeepingStore) throws -> Account {
        guard let account = store.accounts.first(where: {
            $0.type == type && NumiBuiltInCatalog.isBuiltInAccountName($0.name, type: type)
        }) else {
            throw DemoDataSeederError.missingAccount(type.rawValue)
        }
        return account
    }

    private static func category(icon: String, in store: SwiftDataBookkeepingStore) throws -> NumiCore.Category {
        guard let category = store.categories.first(where: {
            $0.icon == icon && NumiBuiltInCatalog.isBuiltInCategoryName($0.name, icon: icon)
        }) else {
            throw DemoDataSeederError.missingCategory(icon)
        }
        return category
    }

    private static func createExpense(
        _ store: SwiftDataBookkeepingStore,
        amount: String,
        categoryID: UUID,
        accountID: UUID,
        ledgerID: UUID,
        note: String,
        daysAgo: Int,
        now: Date
    ) throws {
        _ = try store.createTransaction(
            type: .expense,
            amount: Money(decimalString: amount, currencyCode: "CNY"),
            categoryID: categoryID,
            accountID: accountID,
            ledgerID: ledgerID,
            note: note,
            occurredAt: offsetDate(now, daysAgo: daysAgo)
        )
    }

    private static func createIncome(
        _ store: SwiftDataBookkeepingStore,
        amount: String,
        categoryID: UUID,
        accountID: UUID,
        ledgerID: UUID,
        note: String,
        daysAgo: Int,
        now: Date
    ) throws {
        _ = try store.createTransaction(
            type: .income,
            amount: Money(decimalString: amount, currencyCode: "CNY"),
            categoryID: categoryID,
            accountID: accountID,
            ledgerID: ledgerID,
            note: note,
            occurredAt: offsetDate(now, daysAgo: daysAgo)
        )
    }

    private static func createMarkerTransaction(
        _ store: SwiftDataBookkeepingStore,
        accountID: UUID,
        ledgerID: UUID,
        note: String,
        now: Date
    ) throws {
        let marker = try store.createTransaction(
            type: .income,
            amount: Money(decimalString: "0.01", currencyCode: "CNY"),
            categoryID: nil,
            accountID: accountID,
            ledgerID: ledgerID,
            note: note,
            occurredAt: offsetDate(now, daysAgo: 20)
        )
        try store.softDeleteTransaction(id: marker.id)
    }

    private static func offsetDate(_ base: Date, daysAgo: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: -daysAgo, to: base) ?? base
    }
}

public enum DemoDataSeederError: Error, Equatable {
    case missingAccount(String)
    case missingCategory(String)
}

#if DEBUG
extension DemoDataSeeder {
    /// Fixed identifiers let the UI tests simulate a cold launch from a local notification.
    public static func seedReminderPlans(into store: SwiftDataBookkeepingStore) throws {
        guard store.subscriptions.isEmpty, store.installmentPlans.isEmpty, let first = store.defaultLedger() else { return }
        let second = try store.createLedger(name: "Travel", currencyCode: first.currencyCode)
        let account = store.accounts.first?.id
        let amount = Money(minorUnits: 1899, currencyCode: first.currencyCode)
        let start = Calendar.current.startOfDay(for: Date())
        func date(_ offset: Int) -> Date { Calendar.current.date(byAdding: .day, value: offset, to: start)! }
        for (number, name, ledgerID, offset) in [(1, "Music", first.id, 3), (2, "Studio", first.id, 10),
                                               (3, "Transit", second.id, 5)] {
            let id = UUID(uuidString: "17000000-0000-4000-8000-00000000000" + String(number))!
            try store.createSubscription(Subscription(id: id, ledgerID: ledgerID, name: name, amount: amount,
                cycle: .monthly, accountID: account, nextBillingDate: date(offset)))
        }
        let plan = InstallmentPlan(id: UUID(uuidString: "17000000-0000-4000-8000-000000000004")!,
                                   ledgerID: first.id, name: "Camera", totalAmount: amount,
                                   feePerPeriod: .zero(currencyCode: first.currencyCode), periodCount: 3,
                                   firstPaymentDate: date(7), accountID: account)
        try store.createInstallmentPlan(plan)
        UserDefaults.standard.set(first.id.uuidString, forKey: "app.currentLedgerID")
    }
}
#endif
