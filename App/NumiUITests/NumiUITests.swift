import XCTest
import StoreKitTest
final class NumiUITests: XCTestCase {
    private var uiTestStoreID: String!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        uiTestStoreID = UUID().uuidString
    }

    func testLocalStoreKitLifecycle() async throws {
        let session = try localStoreKitSession()
        let monthly = "com.local.Numi.pro.monthly"
        let lifetime = "com.local.Numi.pro.lifetime"
        _ = try await session.buyProduct(identifier: monthly)
        try session.forceRenewalOfSubscription(productIdentifier: monthly)
        XCTAssertGreaterThanOrEqual(session.allTransactions().filter { $0.productIdentifier == monthly }.count, 2)
        try session.expireSubscription(productIdentifier: monthly)
        XCTAssertTrue(session.allTransactions().filter { $0.productIdentifier == monthly }.allSatisfy {
            ($0.expirationDate ?? .distantFuture) <= Date()
        })
        _ = try await session.buyProduct(identifier: lifetime)
        let purchase = try XCTUnwrap(session.allTransactions().first { $0.productIdentifier == lifetime })
        try session.refundTransaction(identifier: purchase.identifier)
        XCTAssertNotNil(session.allTransactions().first { $0.identifier == purchase.identifier }?.cancelDate)
    }

    private func localStoreKitSession() throws -> SKTestSession {
        let session = try SKTestSession(configurationFileNamed: "NumiPro")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        addTeardownBlock {
            session.clearTransactions()
            session.resetToDefaultState()
        }
        return session
    }

    private func openMembershipSettings(in app: XCUIApplication) {
        XCTAssertTrue(app.scrollViews["scroll.transactionsHome"].waitForExistence(timeout: 10))
        let tab = app.buttons["tab.settings"]
        tab.tap()
        let settings = app.scrollViews["scroll.settingsHome"]
        if !settings.waitForExistence(timeout: 3), !tab.isSelected { tab.tap() }
        XCTAssertTrue(app.buttons["settings.membership"].waitForExistence(timeout: 5))
    }

    private let localMonthly = "com.local.Numi.pro.monthly"

    @MainActor
    private func expireWhileEditing(_ session: SKTestSession, in app: XCUIApplication,
                                    save: XCUIElement, shot: String, english: Bool = false) async throws {
        let blocked = NSPredicate(format: "value CONTAINS %@", english ? "Pro required" : "需要 Pro")
        try session.expireSubscription(productIdentifier: localMonthly)
        await fulfillment(of: [XCTNSPredicateExpectation(predicate: blocked, object: save)], timeout: 20)
        save.tap()
        XCTAssertTrue(app.staticTexts["membership.details.title"].waitForExistence(timeout: 6))
        saveScreenshot(named: "quota-" + shot)
        app.buttons["membership.close"].tap()
        XCTAssertTrue(save.waitForExistence(timeout: 5))
    }

    func testLedgerOrderArchiveAndRestore() {
        let app = reminderApp()
        func manage() {
            openMembershipSettings(in: app)
            openDataManagement(in: app)
            app.buttons["settings.ledgers"].tap()
            XCTAssertTrue(app.staticTexts["Travel"].waitForExistence(timeout: 6))
        }
        manage()
        let sort = app.buttons["ledger.sort"]
        let title = app.staticTexts["Travel"]
        sort.tap()
        let up = app.buttons.matching(identifier: "ledger.moveUp")
        let down = app.buttons.matching(identifier: "ledger.moveDown")
        XCTAssertTrue(up.firstMatch.waitForExistence(timeout: 4))
        let first = title.frame.midY < down.firstMatch.frame.maxY
        let move = first ? down.firstMatch : up.element(boundBy: 1)
        XCTAssertTrue(move.isEnabled)
        move.tap()
        let reordered = NSPredicate { _, _ in
            (title.frame.midY < down.firstMatch.frame.maxY) != first
        }
        wait(for: [XCTNSPredicateExpectation(predicate: reordered, object: title)], timeout: 5)
        saveScreenshot(named: "ledger-order")
        sort.tap()
        let options = app.buttons.matching(NSPredicate(format: "value == 'Travel'")).firstMatch
        let confirm = app.buttons["ledger.confirmArchive"]
        func archive() {
            XCTAssertTrue(options.waitForExistence(timeout: 5))
            options.tap()
            app.buttons["归档"].tap()
            XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        }
        archive()
        app.buttons["prompt.dismiss"].tap()
        XCTAssertTrue(sort.waitForExistence(timeout: 5))
        archive()
        saveScreenshot(named: "ledger-prompt")
        confirm.tap()
        let restore = app.buttons["ledger.restore"]
        XCTAssertTrue(restore.waitForExistence(timeout: 5))
        XCTAssertFalse(sort.exists)
        saveScreenshot(named: "ledger-archive")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.scrollViews["scroll.transactionsHome"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["button.ledgerSwitcher"].exists)
        manage()
        restore.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(sort.waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        let switcher = app.buttons["button.ledgerSwitcher"]
        XCTAssertTrue(switcher.waitForExistence(timeout: 8))
        switcher.tap()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'ledger.option.'"))
        XCTAssertTrue(rows.element(boundBy: 1).waitForExistence(timeout: 5))
        XCTAssertEqual(rows.firstMatch.label.contains("Travel"), !first)
        saveScreenshot(named: "ledger-home")
    }

    func testArchivedLedgerReminderEnglishDark() {
        let app = reminderApp(english: true)
        openMembershipSettings(in: app)
        openDataManagement(in: app)
        app.buttons["settings.ledgers"].tap()
        let options = app.buttons.matching(NSPredicate(format: "value == 'Travel'")).firstMatch
        XCTAssertTrue(options.waitForExistence(timeout: 5))
        options.tap()
        app.buttons["Archive"].tap()
        let confirm = app.buttons["ledger.confirmArchive"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.buttons["ledger.restore"].waitForExistence(timeout: 5))
        app.terminate()
        let reminder = reminderApp(3, english: true)
        let manageArchived = reminder.buttons["prompt.confirm"]
        XCTAssertTrue(manageArchived.waitForExistence(timeout: 8))
        XCTAssertFalse(reminder.buttons["reminder.confirmLedger"].exists)
        manageArchived.tap()
        XCTAssertTrue(reminder.buttons["ledger.restore"].waitForExistence(timeout: 5))
        saveScreenshot(named: "ledger-dark")
        reminder.buttons["ledger.close"].tap()
        XCTAssertTrue(reminder.scrollViews["scroll.transactionsHome"].waitForExistence(timeout: 6))
    }

    @MainActor
    func testLocalStoreKitLedgerDraftSurvivesExpiry() async throws {
        let session = try localStoreKitSession()
        _ = try await session.buyProduct(identifier: localMonthly)
        let app = reminderApp()
        openMembershipSettings(in: app)
        openDataManagement(in: app)
        app.buttons["settings.ledgers"].tap()
        let add = app.buttons["button.addLedger"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let field = app.textFields["input.ledgerName"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Family")
        let save = app.buttons["action.saveLedger"]
        try await expireWhileEditing(session, in: app, save: save, shot: "ledger-draft")
        XCTAssertEqual(field.value as? String, "Family")
        _ = try await session.buyProduct(identifier: localMonthly)
        let unlocked = NSPredicate(format: "NOT (value CONTAINS '需要 Pro')")
        await fulfillment(of: [XCTNSPredicateExpectation(predicate: unlocked, object: save)], timeout: 10)
        XCTAssertEqual(field.value as? String, "Family")
        save.tap()
        XCTAssertTrue(app.staticTexts["Family"].waitForExistence(timeout: 5))
        try session.expireSubscription(productIdentifier: localMonthly)
        let notice = app.staticTexts["membership.quota.limitLedger"]
        XCTAssertTrue(notice.waitForExistence(timeout: 8))
        XCTAssertTrue(notice.label.contains("3"))
        saveScreenshot(named: "quota-limit")
        app.swipeUp()
        saveScreenshot(named: "quota-ledger")
        add.tap()
        XCTAssertTrue(app.staticTexts["membership.details.title"].waitForExistence(timeout: 5))
        app.buttons["membership.close"].tap()
        let options = app.buttons.matching(NSPredicate(format: "value == 'Family'")).firstMatch
        XCTAssertTrue(options.waitForExistence(timeout: 5))
        options.tap()
        app.buttons["编辑"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.clearText()
        field.typeText("Garden")
        save.tap()
        XCTAssertTrue(app.staticTexts["Garden"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        openMembershipSettings(in: app)
        openDataManagement(in: app)
        app.buttons["settings.ledgers"].tap()
        XCTAssertTrue(app.staticTexts["Garden"].waitForExistence(timeout: 5))
        XCTAssertTrue(notice.label.contains("3"))
    }

    @MainActor
    func testLocalStoreKitAccountCanReturnToDefaultAfterExpiry() async throws {
        let session = try localStoreKitSession()
        _ = try await session.buyProduct(identifier: localMonthly)
        let app = launchApp(languageCode: "en", theme: "ocean", mode: "dark",
                            arguments: ["-app.currency.default", "CNY", "-app.privacy.lockEnabled", "NO"])
        openMembershipSettings(in: app)
        openDataManagement(in: app)
        app.buttons["settings.accounts"].tap()
        app.buttons["action.addAccount"].tap()
        let field = app.textFields["input.accountName"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let currency = app.descendants(matching: .any)["picker.accountCurrency"].firstMatch
        currency.tap()
        app.buttons["currency.USD"].tap()
        field.tap()
        field.typeText("Pocket")
        let save = app.buttons["action.saveAccount"]
        try await expireWhileEditing(session, in: app, save: save, shot: "currency", english: true)
        XCTAssertEqual(field.value as? String, "Pocket")
        let returnKey = app.keyboards.buttons["Return"]
        if returnKey.exists && returnKey.isHittable { returnKey.tap() }
        XCTAssertTrue(currency.label.contains("USD"))
        currency.tap()
        let defaultCurrency = app.buttons["currency.CNY"]
        XCTAssertTrue(defaultCurrency.waitForExistence(timeout: 4))
        defaultCurrency.tap()
        XCTAssertTrue(currency.label.contains("CNY"))
        saveScreenshot(named: "quota-default")
        save.tap()
        XCTAssertTrue(app.staticTexts["Pocket"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testLocalStoreKitSubscriptionDraftOnDowngrade() async throws {
        try await verifyPlanDraftOnDowngrade(installment: false)
    }

    @MainActor
    func testLocalStoreKitInstallmentDraftOnDowngrade() async throws {
        try await verifyPlanDraftOnDowngrade(installment: true)
    }

    @MainActor
    private func verifyPlanDraftOnDowngrade(installment: Bool) async throws {
        let session = try localStoreKitSession()
        _ = try await session.buyProduct(identifier: localMonthly)
        let app = reminderApp(english: installment)
        XCTAssertTrue(app.scrollViews["scroll.transactionsHome"].waitForExistence(timeout: 10))
        app.buttons["tab.plans"].tap()
        let scroll = app.scrollViews["scroll.plansHome"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        let kind = installment ? "Installment" : "Subscription"
        let name = app.textFields[installment ? "input.installmentName" : "input.subscriptionName"]
        let amount = app.textFields[installment ? "input.installmentTotal" : "input.subscriptionAmount"]
        let save = app.buttons["action.save" + kind]
        // The fixture starts one short of each limit in this ledger.
        for title in ["Radio", "Piano"] {
            app.buttons["action.addPlan"].tap()
            app.buttons["action.add" + kind].tap()
            XCTAssertTrue(name.waitForExistence(timeout: 5))
            name.tap()
            name.typeText(title)
            amount.tap()
            amount.typeText("120")
            if title == "Radio" { save.tap() }
        }
        try await expireWhileEditing(session, in: app, save: save, shot: kind, english: installment)
        XCTAssertEqual(name.value as? String, "Piano")
        XCTAssertEqual(amount.value as? String, "120")
        app.buttons[installment ? "Cancel" : "action.cancelSubscription"].firstMatch.tap()
        let notice = app.staticTexts["membership.quota.limit" + kind]
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        let id = installment ? "plans.installment.17000000-0000-4000-8000-000000000004"
                             : "plans.subscription.17000000-0000-4000-8000-000000000001"
        let row = app.buttons[id]
        for _ in 0..<5 where !row.isHittable { scroll.swipeUp() }
        XCTAssertTrue(row.isHittable)
        saveScreenshot(named: "quota-list-" + kind)
        row.press(forDuration: 1)
        app.buttons[installment ? "Edit" : "编辑"].tap()
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.clearText()
        name.typeText("Edited")
        if installment {
            // The legacy Camera fixture has no explicit expense category.
            let category = app.buttons["picker.installmentCategory"]
            if !category.isHittable { app.swipeUp() }
            category.tap()
            app.buttons["Shopping"].firstMatch.tap()
        }
        save.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("Edited"), row.label)
        XCTAssertFalse(app.staticTexts["membership.details.title"].exists)
        XCTAssertTrue(notice.exists)
    }

    @MainActor
    func testLocalStoreKitGracePeriod() async throws {
        let session = try localStoreKitSession()
        session.shouldEnterBillingRetryOnRenewal = true
        session.billingGracePeriodIsEnabled = true
        let monthly = "com.local.Numi.pro.monthly"
        _ = try await session.buyProduct(identifier: monthly)
        try session.forceRenewalOfSubscription(productIdentifier: monthly)
        let app = launchApp(languageCode: "en", theme: "iris", mode: "dark")
        openMembershipSettings(in: app)
        app.buttons["settings.membership"].tap()
        XCTAssertTrue(app.staticTexts["membership.subscription.grace"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["membership.subscription.manage"].isHittable)
        XCTAssertTrue(app.descendants(matching: .any)["membership.comparison.aiQuickRecord"].isHittable)
        saveScreenshot(named: "pro-grace")
    }

    @MainActor
    func testLocalStoreKitSubscriptionManagement() async throws {
        let session = try localStoreKitSession()
        let monthly = "com.local.Numi.pro.monthly"
        let purchase = try await session.buyProduct(identifier: monthly)
        let app = launchApp(theme: "default", mode: "light")
        openMembershipSettings(in: app)
        let card = app.buttons["settings.membership"]
        XCTAssertTrue(card.label.contains("Pro 已激活"), card.label)
        card.tap()
        let manage = app.buttons["membership.subscription.manage"]
        let automatic = app.staticTexts["membership.subscription.automatic"]
        XCTAssertTrue(automatic.waitForExistence(timeout: 8))
        XCTAssertTrue(manage.isHittable)
        saveScreenshot(named: "pro-recurring")
        _ = try await session.buyProduct(identifier: "com.local.Numi.pro.lifetime")
        let notice = app.staticTexts["membership.subscription.lifetime"]
        XCTAssertTrue(notice.waitForExistence(timeout: 8))
        XCTAssertTrue(automatic.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["membership.purchase"].exists)
        XCTAssertTrue(manage.isHittable)
        XCTAssertTrue(app.descendants(matching: .any)["membership.comparison.aiQuickRecord"].isHittable)
        saveScreenshot(named: "pro-lifetime-renewing")
        try session.disableAutoRenewForTransaction(identifier: UInt(purchase.id))
        XCTAssertTrue(app.staticTexts["membership.subscription.ending"].waitForExistence(timeout: 8))
        XCTAssertTrue(manage.isHittable)
        saveScreenshot(named: "pro-lifetime-ending")
        try session.expireSubscription(productIdentifier: monthly)
        await fulfillment(of: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: manage)], timeout: 8)
        XCTAssertFalse(notice.exists)
        XCTAssertFalse(app.buttons["membership.purchase"].exists)
        saveScreenshot(named: "pro-lifetime-only")
    }

    @MainActor
    func testWidgetSpendingLinksAndBudgetNavigation() {
        let app = launchApp(seedProfile: "screenshot_showcase", arguments: [
            "-app.privacy.lockEnabled", "NO", "-app.privacy.hideAmounts", "NO", "-widget.showAmounts", "YES"
        ])
        XCTAssertTrue(app.scrollViews["scroll.transactionsHome"].waitForExistence(timeout: 8))
        for (path, expected) in [("today", "¥28.00"), ("week", "¥706.50"), ("category", "¥410.00")] {
            XCUIDevice.shared.system.open(URL(string: "numi://\(path)")!)
            let total = app.staticTexts["search.total.expense"]
            XCTAssertTrue(total.waitForExistence(timeout: 8))
            XCTAssertEqual(total.label, expected)
            let highest = app.staticTexts["search.total.highest"]
            if path == "week" { XCTAssertEqual(highest.label, "¥410.00") }
            else { XCTAssertFalse(highest.exists) }
            XCTAssertFalse(app.staticTexts["search.total.income"].exists)
            XCTAssertTrue(app.buttons["search.remove.date"].exists)
            XCTAssertTrue(app.buttons["search.remove.type"].exists)
            XCTAssertFalse(app.keyboards.firstMatch.exists)
            saveScreenshot(named: "widget-" + path)
            app.buttons["action.clearTransactionFilters"].tap()
            XCTAssertFalse(total.exists)
            app.buttons["action.closeTransactionSearch"].tap()
        }
        XCUIDevice.shared.system.open(URL(string: "numi://budget")!)
        XCTAssertTrue(app.scrollViews["scroll.plansHome"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["action.undoSave"].exists)
    }

    @MainActor
    func testWidgetYesterdayAndWeekThroughYesterday() {
        let app = launchApp(seedProfile: "screenshot_showcase", arguments: [
            "-app.privacy.lockEnabled", "NO", "-app.privacy.hideAmounts", "NO", "-widget.showAmounts", "YES"
        ])
        XCTAssertTrue(app.scrollViews["scroll.transactionsHome"].waitForExistence(timeout: 8))
        for (path, expected) in [("yesterday", "¥76.50"), ("previousweek", "¥1,638.50")] {
            XCUIDevice.shared.system.open(URL(string: "numi://\(path)")!)
            let total = app.staticTexts["search.total.expense"]
            XCTAssertTrue(total.waitForExistence(timeout: 8))
            XCTAssertEqual(total.label, expected)
            XCTAssertTrue(app.buttons["search.remove.date"].exists)
            XCTAssertTrue(app.buttons["search.remove.type"].exists)
            XCTAssertFalse(app.staticTexts["search.total.income"].exists)
            saveScreenshot(named: "widget-" + path)
            app.buttons["action.closeTransactionSearch"].tap()
        }
    }

    @MainActor
    func testWidgetRefreshKeepsPageAndOpensNoDraft() {
        let app = launchApp(arguments: ["-app.privacy.lockEnabled", "NO", "-widget.showAmounts", "YES"])
        app.buttons["tab.settings"].tap()
        let page = app.scrollViews["scroll.settingsHome"]
        XCTAssertTrue(page.waitForExistence(timeout: 5))
        XCUIDevice.shared.system.open(URL(string: "numi://refresh")!)
        XCTAssertTrue(app.staticTexts["已请求刷新桌面小组件"].waitForExistence(timeout: 5))
        XCTAssertTrue(page.isHittable)
        XCTAssertFalse(app.buttons["action.undoSave"].exists)
    }

    func testLockProtectsNormalLaunchAndAllowsRetry() {
        let app = launchApp(seedProfile: "screenshot_showcase", arguments: [
            "-app.privacy.lockEnabled", "YES", "-app.privacy.lockMethod", "passcode",
            "-app.privacy.passcode", "456123"
        ])
        let locked = app.staticTexts["应用已锁定"]
        XCTAssertTrue(locked.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["button.addRecord"].exists)
        XCTAssertFalse(app.staticTexts["summary.home.expense.value"].exists)
        app.buttons["密码解锁"].tap()
        for digit in "123123" { app.buttons[String(digit)].tap() }
        XCTAssertTrue(app.staticTexts["密码错误"].waitForExistence(timeout: 4))
        XCTAssertTrue(locked.exists)
        saveScreenshot(named: "lock-retry")
        for digit in "456123" { app.buttons[String(digit)].tap() }
        XCTAssertTrue(app.buttons["home.period.title"].waitForExistence(timeout: 5))
        XCTAssertFalse(locked.exists)
    }

    @MainActor
    func testWidgetRefreshWaitsForUnlock() {
        let app = launchApp(arguments: ["-app.privacy.lockEnabled", "YES", "-app.privacy.lockMethod", "passcode",
                                        "-app.privacy.passcode", "456123"])
        XCTAssertTrue(app.staticTexts["应用已锁定"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.scrollViews["scroll.transactionsHome"].exists)
        XCUIDevice.shared.system.open(URL(string: "numi://refresh")!)
        XCTAssertTrue(app.staticTexts["应用已锁定"].waitForExistence(timeout: 6))
        let message = app.staticTexts["已请求刷新桌面小组件"]
        XCTAssertFalse(message.exists)
        app.buttons["密码解锁"].tap()
        for digit in "456123" { app.buttons[String(digit)].tap() }
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        XCTAssertTrue(app.scrollViews["scroll.transactionsHome"].isHittable)
    }

    @MainActor
    func testHiddenSpendingDoesNotRevealTopCategoryOrTotals() {
        let app = launchApp(seedProfile: "screenshot_showcase", arguments: [
            "-app.privacy.lockEnabled", "NO", "-app.privacy.hideAmounts", "YES", "-widget.showAmounts", "YES"
        ])
        XCTAssertTrue(app.scrollViews["scroll.transactionsHome"].waitForExistence(timeout: 8))
        XCUIDevice.shared.system.open(URL(string: "numi://category")!)
        XCTAssertTrue(app.staticTexts["search.resultCount"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["search.remove.category"].exists)
        XCTAssertFalse(app.staticTexts["search.total.expense"].exists)
        XCTAssertFalse(app.staticTexts["search.total.highest"].exists)
    }

    @MainActor
    func testWidgetSpendingLinkRespectsLock() {
        let app = launchApp(arguments: ["-app.privacy.lockEnabled", "YES"])
        XCTAssertTrue(app.staticTexts["应用已锁定"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.scrollViews["scroll.transactionsHome"].exists)
        XCUIDevice.shared.system.open(URL(string: "numi://week")!)
        XCTAssertTrue(app.staticTexts["应用已锁定"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.staticTexts["search.total.expense"].exists)
        XCTAssertFalse(app.buttons["search.remove.date"].exists)
    }

    @MainActor
    func testWidgetEntryRespectsLock() {
        let app = launchApp(arguments: ["-app.privacy.lockEnabled", "YES"])
        XCTAssertTrue(app.staticTexts["应用已锁定"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.scrollViews["scroll.transactionsHome"].exists)
        XCUIDevice.shared.system.open(URL(string: "numi://templates")!)
        XCTAssertTrue(app.staticTexts["应用已锁定"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.navigationBars["记账模板"].exists)
        XCTAssertFalse(app.buttons["action.undoSave"].exists)
    }

    @MainActor
    func testWidgetQuickEntryPresentsDraftOnly() {
        let app = launchApp(arguments: ["-app.privacy.lockEnabled", "NO"])
        XCTAssertTrue(app.scrollViews["scroll.transactionsHome"].waitForExistence(timeout: 8))
        let url = URL(string: "numi://templates")!
        XCUIDevice.shared.system.open(url)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let prompt = springboard.alerts.firstMatch
        if prompt.waitForExistence(timeout: 2) {
            let allow = prompt.buttons.matching(NSPredicate(format: "label IN %@", ["打开", "Open"])).firstMatch
            if allow.exists { allow.tap() }
        }
        XCTAssertTrue(app.navigationBars["记账模板"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["action.undoSave"].exists)
    }

    func testRoadmapCollectionToggleAndSavings() {
        let app = launchApp()
        addFoodExpense(in: app)
        recordElement("餐饮", in: app).tap()
        let refund = app.buttons["待退款"]
        XCTAssertTrue(refund.waitForExistence(timeout: 5))
        refund.tap()
        XCTAssertTrue(app.staticTexts["待收 ¥12.00"].waitForExistence(timeout: 5))
        app.buttons["action.closeRecordDetail"].tap()
        tabButton("计划", in: app).tap()
        revealSavingsGoal(in: app)
        XCTAssertTrue(app.textFields["目标金额"].waitForExistence(timeout: 5))
    }

    private func revealSavingsGoal(in app: XCUIApplication) {
        let goal = app.buttons["goal.edit"]
        let scroll = app.scrollViews["scroll.plansHome"]
        let safeBottom = app.frame.maxY - 100
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        for _ in 0..<5 {
            if goal.isHittable && goal.frame.maxY < safeBottom { break }
            scroll.swipeUp()
        }
        goal.tap()
    }

    private func openSavingsGoal(in app: XCUIApplication) {
        app.buttons["tab.plans"].tap()
        revealSavingsGoal(in: app)
        XCTAssertTrue(app.textFields["goal.amount"].waitForExistence(timeout: 5))
    }

    private func firstSavingsAccount(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH 'sheet.optionSheet.option.' AND identifier != 'sheet.optionSheet.option.manual'"
        )).firstMatch
    }

    func testSavingsGoalHiddenAmounts() {
        let app = launchApp(arguments: ["-app.privacy.hideAmounts", "YES"])
        app.buttons["tab.plans"].tap()
        revealSavingsGoal(in: app)
        let amount = app.secureTextFields["goal.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        amount.typeText("87000")
        let preview = app.staticTexts["goal.preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertTrue(preview.label.contains("••••"))
        XCTAssertTrue(app.secureTextFields["goal.saved"].exists)
        app.buttons["goal.source"].tap()
        XCTAssertTrue(app.buttons["sheet.optionSheet.option.manual"].waitForExistence(timeout: 5))
        saveScreenshot(named: "savings-hidden-source")
        firstSavingsAccount(in: app).tap()
        let balance = app.staticTexts["goal.balance"]
        XCTAssertTrue(balance.waitForExistence(timeout: 5))
        XCTAssertEqual(balance.label, "••••")
    }

    func testSavingsGoalLargeText() {
        let app = launchApp(arguments: ["-app.privacy.hideAmounts", "NO",
                                        "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"])
        openSavingsGoal(in: app)
        XCTAssertTrue(app.buttons["goal.save"].exists)
        saveScreenshot(named: "savings-large")
    }

    func testSavingsGoalEditing() {
        let app = launchApp(arguments: ["-app.privacy.hideAmounts", "NO"])
        openSavingsGoal(in: app)
        let save = app.buttons["goal.save"]
        XCTAssertFalse(save.isEnabled)
        saveScreenshot(named: "savings-empty")
        let amount = app.textFields["goal.amount"]
        amount.tap()
        amount.typeText("12000")
        let saved = app.textFields["goal.saved"]
        saved.tap()
        saved.typeText("3000")
        XCTAssertTrue(save.isEnabled)
        saveScreenshot(named: "savings-typing")
        app.buttons["goal.date"].tap()
        app.buttons["goal.months.6"].tap()
        saveScreenshot(named: "savings-calendar")
        app.buttons["goal.calendar.confirm"].tap()
        XCTAssertTrue(app.staticTexts["goal.preview"].waitForExistence(timeout: 5))
        saveScreenshot(named: "savings-filled")
        app.buttons["goal.source"].tap()
        let manual = app.buttons["sheet.optionSheet.option.manual"]
        XCTAssertTrue(manual.waitForExistence(timeout: 5))
        let account = firstSavingsAccount(in: app)
        XCTAssertTrue(account.exists)
        saveScreenshot(named: "savings-source")
        account.tap()
        XCTAssertFalse(saved.exists)
        XCTAssertTrue(save.isEnabled)
        saveScreenshot(named: "savings-linked")
        app.buttons["goal.source"].tap()
        manual.tap()
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        XCTAssertEqual(saved.value as? String, "3000")
        save.tap()
        revealSavingsGoal(in: app)
        XCTAssertTrue(app.buttons["goal.requestDelete"].waitForExistence(timeout: 5))
        saveScreenshot(named: "savings-edit")
        app.buttons["goal.requestDelete"].tap()
        app.buttons["prompt.dismiss"].tap()
        XCTAssertTrue(save.exists)
        app.buttons["goal.requestDelete"].tap()
        app.buttons["goal.delete"].tap()
        revealSavingsGoal(in: app)
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertFalse(save.isEnabled)
    }

    func testSavingsGoalDarkEnglish() {
        let app = launchApp(languageCode: "en", theme: "ocean", mode: "dark", arguments: ["-app.privacy.hideAmounts", "NO"])
        openSavingsGoal(in: app)
        XCTAssertTrue(app.buttons["goal.source"].isHittable)
        saveScreenshot(named: "savings-en")
    }

    func testTabsAndAddRecordSheetAreReachable() {
        let app = launchApp()

        tapAddRecord(in: app)
        XCTAssertTrue(categoryButton("餐饮", in: app).waitForExistence(timeout: 5))
    }

    func testPicnicTabSelectionSurvivesNavigation() {
        let app = launchApp(seedProfile: "screenshot_showcase")
        app.buttons["tab.insights"].tap()
        let week = app.buttons["insight.period.week"]
        XCTAssertTrue(week.waitForExistence(timeout: 5))
        week.tap()
        XCTAssertTrue(week.isSelected)
        app.buttons["tab.plans"].tap()
        app.buttons["tab.insights"].tap()
        XCTAssertTrue(week.waitForExistence(timeout: 5))
        XCTAssertTrue(week.isSelected)
        XCTAssertTrue(app.buttons["tab.insights"].isSelected)
    }

    private func openSettlements(_ app: XCUIApplication) {
        app.buttons["tab.plans"].tap()
        let entry = app.buttons["settle.entry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 7))
        if !entry.isHittable { app.scrollViews["scroll.plansHome"].swipeUp() }
        saveScreenshot(named: "settlements-plan")
        entry.tap()
        XCTAssertTrue(app.buttons["loan.new"].waitForExistence(timeout: 6))
    }

    private func loanAmount(_ text: String, in app: XCUIApplication) {
        let amount = app.textFields["loan.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 6))
        amount.tap()
        amount.typeText(text)
        let save = app.buttons["loan.save"]
        XCTAssertTrue(save.isEnabled)
        save.tap()
    }

    func testLoanPartialAndComplete() {
        let app = launchApp(mode: "light", arguments: ["-app.privacy.hideAmounts", "NO"])
        openSettlements(app)
        saveScreenshot(named: "settlements-empty")
        app.buttons["loan.new"].tap()
        let name = app.textFields["loan.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 6))
        app.switches["loan.hasDue"].tap()
        name.tap()
        name.typeText("Jo")
        saveScreenshot(named: "settlements-loan")
        loanAmount("200", in: app)
        let pending = app.staticTexts["settle.amount.pending"]
        XCTAssertTrue(pending.waitForExistence(timeout: 6))
        XCTAssertTrue(pending.label.contains("200.00"), pending.label)
        app.buttons["loan.pay"].tap()
        loanAmount("60", in: app)
        let partial = app.staticTexts["settle.amount.partial"]
        XCTAssertTrue(partial.waitForExistence(timeout: 6))
        XCTAssertTrue(partial.label.contains("140.00"), partial.label)
        saveScreenshot(named: "settlements-partial")
        app.buttons["loan.pay"].tap()
        loanAmount("140", in: app)
        XCTAssertTrue(app.staticTexts["settle.amount.settled"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["loan.pay"].exists)
        saveScreenshot(named: "settlements-done")
        let payment = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'settle.payment.'")).firstMatch
        XCTAssertTrue(payment.waitForExistence(timeout: 6))
        payment.tap()
        XCTAssertTrue(app.buttons["action.closeRecordDetail"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["action.editRecord"].exists)
    }

    func testLoanBorrowingHiddenEnglish() {
        let app = launchApp(languageCode: "en", theme: "ocean", mode: "dark", arguments: ["-app.privacy.hideAmounts", "YES"])
        openSettlements(app)
        app.buttons["loan.new"].tap()
        let name = app.textFields["loan.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 6))
        app.buttons["loan.borrow.true"].tap()
        name.tap()
        name.typeText("Alex")
        loanAmount("375", in: app)
        let pending = app.staticTexts["settle.amount.pending"]
        XCTAssertTrue(pending.waitForExistence(timeout: 6))
        XCTAssertEqual(pending.label, "••••")
        XCTAssertTrue(app.buttons["loan.pay"].label.contains("repayment"))
        saveScreenshot(named: "settlements-hidden")
    }

    func testRefundCenterLinksOriginal() {
        let app = launchApp(mode: "light", arguments: ["-app.privacy.hideAmounts", "NO"])
        addFoodExpense(in: app)
        let food = recordElement("餐饮", in: app)
        XCTAssertTrue(food.waitForExistence(timeout: 6))
        food.tap()
        let start = app.buttons["settle.start.refund"]
        XCTAssertTrue(start.waitForExistence(timeout: 6))
        if !start.isHittable { app.scrollViews["page.recordDetail"].swipeUp() }
        start.tap()
        let receive = app.buttons["split.receive"]
        XCTAssertTrue(receive.waitForExistence(timeout: 6))
        if !receive.isHittable { app.scrollViews["page.recordDetail"].swipeUp() }
        receive.tap()
        let amount = app.textFields["split.receive.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 6))
        amount.tap()
        amount.typeText("5")
        app.buttons["split.receive.confirm"].tap()
        let close = app.buttons["action.closeRecordDetail"]
        XCTAssertTrue(close.waitForExistence(timeout: 6))
        close.tap()
        XCTAssertTrue(app.buttons["tab.plans"].waitForExistence(timeout: 6))
        XCTAssertEqual(app.staticTexts["summary.home.expense.value"].label, "¥7.00")
        openSettlements(app)
        let remaining = app.staticTexts["settle.amount.partial"]
        XCTAssertTrue(remaining.waitForExistence(timeout: 6))
        XCTAssertTrue(remaining.label.contains("7.00"))
        app.buttons["settle.history"].tap()
        saveScreenshot(named: "settlements-refund")
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'settle.original.'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["split.receive"].waitForExistence(timeout: 6))
    }

    func testSplitMultiAccountUndo() {
        let app = launchApp(arguments: ["-app.privacy.hideAmounts", "NO"])
        tapAddRecord(in: app)
        XCTAssertTrue(app.buttons["keypad.0"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["split.open"].exists)
        for key in ["6", "0"] { app.buttons["keypad." + key].tap() }
        let open = app.buttons["split.open"]
        XCTAssertTrue(open.waitForExistence(timeout: 6))
        open.tap()
        let total = app.textFields["split.total"]
        XCTAssertTrue(total.waitForExistence(timeout: 6))
        XCTAssertEqual(Double(total.value as? String ?? ""), 60)
        app.buttons["split.equal"].tap()
        let other = app.buttons["split.1.account"]
        if !other.isHittable { app.scrollViews.firstMatch.swipeUp() }
        other.tap()
        app.buttons["银行卡"].firstMatch.tap()
        app.buttons["split.1.category"].tap()
        app.buttons["交通"].firstMatch.tap()
        XCTAssertEqual(other.value as? String, "银行卡")
        XCTAssertEqual(app.buttons["split.1.category"].value as? String, "交通")
        saveScreenshot(named: "split-accounts")
        app.buttons["split.save"].tap()
        let undo = app.buttons["action.undoSave"]
        XCTAssertTrue(undo.waitForExistence(timeout: 6))
        XCTAssertEqual(app.staticTexts["summary.home.expense.value"].label, "¥60.00")
        undo.tap()
        XCTAssertFalse(recordElement("交通", in: app).waitForExistence(timeout: 2))
        XCTAssertEqual(app.staticTexts["summary.home.expense.value"].label, "¥0.00")
    }

    func testSplitExpenseAndCollect() {
        let app = launchApp(arguments: ["-app.privacy.hideAmounts", "NO"])
        tapAddRecord(in: app)
        XCTAssertTrue(app.buttons["keypad.0"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["split.open"].exists)
        for key in ["9", "9", "decimal", "9", "9"] { app.buttons["keypad." + key].tap() }
        let open = app.buttons["split.open"]
        XCTAssertTrue(open.waitForExistence(timeout: 6))
        saveScreenshot(named: "split-entry")
        open.tap()
        let total = app.textFields["split.total"]
        XCTAssertTrue(total.waitForExistence(timeout: 6))
        XCTAssertEqual(Double(total.value as? String ?? ""), 99.99)
        app.buttons["split.equal"].tap()
        let advance = app.buttons["split.1.true"]
        if !advance.isHittable { app.scrollViews.firstMatch.swipeUp() }
        advance.tap()
        let last = app.staticTexts["split.remainder"]
        XCTAssertTrue(last.waitForExistence(timeout: 6))
        XCTAssertTrue(last.label.contains("49.99"), last.label)
        saveScreenshot(named: "split-form")
        app.buttons["split.save"].tap()
        XCTAssertTrue(app.buttons["action.undoSave"].waitForExistence(timeout: 6))
        XCTAssertEqual(app.staticTexts["summary.home.expense.value"].label, "¥50.00")
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "替人垫付")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let receive = app.buttons["split.receive"]
        XCTAssertTrue(receive.waitForExistence(timeout: 6))
        if !receive.isHittable { app.scrollViews["page.recordDetail"].swipeUp() }
        saveScreenshot(named: "split-detail")
        receive.tap()
        let amount = app.textFields["split.receive.amount"]
        amount.tap()
        amount.typeText("20")
        app.buttons["split.receive.confirm"].tap()
        let balance = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "29.99")).firstMatch
        XCTAssertTrue(balance.waitForExistence(timeout: 6))
        saveScreenshot(named: "split-collected")
        app.buttons["action.closeRecordDetail"].tap()
        XCTAssertEqual(app.staticTexts["summary.home.expense.value"].label, "¥50.00")
    }

    func testRepeatAndUndoQuickExpense() {
        let app = launchApp()
        addFoodExpense(in: app)
        let food = recordElement("餐饮", in: app)
        XCTAssertTrue(food.waitForExistence(timeout: 5))
        food.press(forDuration: 0.8)
        app.buttons["action.context.copy"].tap()
        let submit = app.buttons["action.submitRecord"]
        XCTAssertTrue(submit.waitForExistence(timeout: 5))
        XCTAssertTrue(submit.isEnabled)
        submit.tap()
        let undo = app.buttons["action.undoSave"]
        XCTAssertTrue(undo.waitForExistence(timeout: 4))
        undo.tap()
        XCTAssertEqual(app.staticTexts["summary.home.expense.value"].label, "¥12.00")
        app.buttons["button.addRecord"].press(forDuration: 0.9)
        XCTAssertTrue(submit.waitForExistence(timeout: 5))
        XCTAssertFalse(submit.isEnabled)
        for key in ["1","2","plus","3"] { app.buttons["keypad." + key].tap() }
        submit.tap()
        XCTAssertTrue(undo.waitForExistence(timeout: 4))
        XCTAssertEqual(app.staticTexts["summary.home.expense.value"].label, "¥27.00")
    }

    func testSaveAnotherRetainsYesterday() {
        let app = launchApp()
        tapAddRecord(in: app)
        categoryButton("餐饮", in: app).tap()
        app.buttons["keypad.1"].tap()
        applyDateShortcut("昨天", in: app)
        app.buttons["action.saveAndAddAnother"].tap()
        let category = categoryButton("交通", in: app)
        XCTAssertTrue(category.waitForExistence(timeout: 5))
        category.tap()
        let date = app.buttons["keypad.openDatePicker"]
        XCTAssertTrue(date.waitForExistence(timeout: 5))
        XCTAssertEqual(date.label, "昨天")
        app.buttons["keypad.2"].tap()
        app.buttons["action.submitRecord"].tap()
        XCTAssertTrue(recordElement("交通", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["home.sectionDate.yesterday"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["home.sectionDate.today"].exists)
    }

    func testHiddenAmountsCarryIntoSearchAndTemplates() {
        let app = launchApp(arguments: ["-app.privacy.hideAmounts", "YES"])
        addFoodExpense(in: app)
        XCTAssertTrue(recordElement("餐饮", in: app).waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["summary.home.expense.value"].label, "••••")
        app.buttons["action.openTransactionSearch"].tap()
        let row = searchRecordElement("餐饮", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("••••"))
        XCTAssertFalse(row.label.contains("12.00"))
        app.buttons["action.openTransactionFilters"].tap()
        let apply = app.buttons["action.applyTransactionFilters"]
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        XCTAssertFalse(app.textFields["input.transactionFilterMinimum"].exists)
        XCTAssertFalse(app.textFields["input.transactionFilterMaximum"].exists)
        apply.tap()
        app.buttons["action.closeTransactionSearch"].tap()
        tapAddRecord(in: app)
        openEntryModes(in: app)
        app.buttons["action.recordTemplates"].tap()
        let template = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'action.useTemplate.'")).firstMatch
        XCTAssertTrue(template.waitForExistence(timeout: 5))
        XCTAssertTrue(template.label.contains("••••"))
        XCTAssertFalse(template.label.contains("12.00"))
    }

    func testPinnedTemplateSurvivesRelaunchAndCreatesIndependentExpense() {
        let app = launchApp()
        addFoodExpense(in: app)
        XCTAssertTrue(recordElement("餐饮", in: app).waitForExistence(timeout: 5))
        func templates(in application: XCUIApplication) {
            tapAddRecord(in: application)
            openEntryModes(in: application)
            let open = application.buttons["action.recordTemplates"]
            XCTAssertTrue(open.waitForExistence(timeout: 5))
            open.tap()
        }
        templates(in: app)
        let pin = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'action.pinTemplate.'")).firstMatch
        XCTAssertTrue(pin.waitForExistence(timeout: 5))
        let id = pin.identifier
        pin.tap()
        XCTAssertTrue(app.staticTexts["已置顶"].waitForExistence(timeout: 5))
        app.terminate()
        let restored = launchApp()
        templates(in: restored)
        XCTAssertTrue(restored.staticTexts["已置顶"].waitForExistence(timeout: 5))
        restored.buttons[id.replacingOccurrences(of: "pinTemplate", with: "useTemplate")].tap()
        let save = restored.buttons["action.submitRecord"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertTrue(save.isEnabled)
        save.tap()
        let undo = restored.buttons["action.undoSave"]
        XCTAssertTrue(undo.waitForExistence(timeout: 4))
        XCTAssertEqual(restored.staticTexts["summary.home.expense.value"].label, "¥24.00")
        undo.tap()
        XCTAssertEqual(restored.staticTexts["summary.home.expense.value"].label, "¥12.00")
    }

    func testPicnicCategoryPinStates() {
        let app = launchApp(mode: "light")
        tapAddRecord(in: app)
        let menu = app.buttons["menu.categoryOptions"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        app.buttons["action.editCategoryPins"].tap()
        let done = app.buttons["action.finishCategoryPins"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        let bus = categoryButton("交通", in: app)
        XCTAssertFalse(bus.isSelected)
        bus.tap()
        XCTAssertTrue(bus.isSelected)
        Thread.sleep(forTimeInterval: 0.75)
        saveScreenshot(named: "icon-category-pin")
        bus.tap()
        XCTAssertFalse(bus.isSelected)
        done.tap()
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
    }

    func testFrequentCategoriesAndTemplateAfterHistoryLoads() {
        let app = launchApp(seedProfile: "screenshot_showcase")
        tapAddRecord(in: app)
        let options = app.buttons["menu.categoryOptions"]
        XCTAssertTrue(options.waitForExistence(timeout: 5))
        options.tap()
        let frequent = app.descendants(matching: .any)["常用优先"].firstMatch
        XCTAssertTrue(frequent.waitForExistence(timeout: 5))
        frequent.tap()
        let food = categoryButton("餐饮", in: app)
        XCTAssertTrue(food.waitForExistence(timeout: 5))
        let transport = categoryButton("交通", in: app)
        let shopping = categoryButton("购物", in: app)
        XCTAssertTrue(shopping.waitForExistence(timeout: 5))
        XCTAssertTrue(transport.waitForExistence(timeout: 5))
        XCTAssertLessThan(food.frame.midX, shopping.frame.midX)
        XCTAssertTrue(shopping.frame.midY < transport.frame.midY || shopping.frame.midX < transport.frame.midX)
        openEntryModes(in: app)
        app.buttons["action.recordTemplates"].tap()
        let recent = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'action.useTemplate.'")).firstMatch
        XCTAssertTrue(recent.waitForExistence(timeout: 5))
        XCTAssertTrue(recent.label.contains("餐饮"))
    }

    func testFindCategoryAndRestoreAIEntry() {
        let app = launchApp()
        tapAddRecord(in: app)
        let options = app.buttons["menu.categoryOptions"]
        XCTAssertTrue(options.waitForExistence(timeout: 5))
        openEntryModes(in: app)
        let wasVisible = app.buttons["action.aiQuickRecord"].exists
        app.buttons["entry.manual"].tap()
        for visible in [!wasVisible, wasVisible] {
            XCTAssertTrue(app.buttons["entry.all"].waitForExistence(timeout: 5))
            options.tap()
            app.buttons["action.toggleAIQuickRecord"].tap()
            openEntryModes(in: app)
            XCTAssertEqual(app.buttons["action.aiQuickRecord"].exists, visible)
            app.buttons["entry.manual"].tap()
        }
        XCTAssertTrue(app.buttons["entry.all"].waitForExistence(timeout: 5))
        app.buttons["entry.all"].tap()
        let field = app.textFields["input.categorySearch"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("餐")
        XCTAssertTrue(app.buttons["action.clearCategorySearch"].waitForExistence(timeout: 5))
        XCTAssertTrue(categoryButton("餐饮", in: app).exists)
        XCTAssertFalse(categoryButton("交通", in: app).exists)
    }

    func testPicnicKeypadUndoAndSaveAnother() {
        let app = launchApp()
        tapAddRecord(in: app)
        categoryButton("餐饮", in: app).tap()
        XCTAssertTrue(app.buttons["keypad.0"].waitForExistence(timeout: 5))
        for key in ["2", "delete", "3", "decimal", "5"] {
            app.buttons["keypad." + key].tap()
        }
        XCTAssertTrue(app.buttons["action.saveAndAddAnother"].isEnabled)
        saveScreenshot(named: "picnic-keypad")
        app.buttons["action.saveAndAddAnother"].tap()
        XCTAssertTrue(categoryButton("餐饮", in: app).waitForExistence(timeout: 5))
        app.buttons["action.closeAddRecordSelection"].tap()
        XCTAssertTrue(recordElement("餐饮", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(recordElement("餐饮", in: app).label.contains("3.50"))
    }

    private func enableBatchPro(in app: XCUIApplication, english: Bool = false) {
        openMembershipSettings(in: app)
        let pro = app.buttons["settings.debugProToggle"]
        XCTAssertTrue(pro.waitForExistence(timeout: 5))
        // A full swipe can fling the test switch past the top at accessibility sizes.
        if !pro.isHittable || pro.frame.maxY > app.frame.maxY - 100 {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.70))
            let distance = min(380, max(145, pro.frame.midY - app.frame.midY))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)),
                        withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTAssertTrue(pro.isHittable)
        let enabled = english ? "Disable Test Pro" : "关闭测试 Pro 会员"
        if !pro.label.contains(enabled) { pro.tap() }
        XCTAssertTrue(pro.label.contains(enabled))
        let transactions = app.buttons["tab.transactions"]
        if !transactions.isHittable { app.scrollViews["scroll.settingsHome"].swipeDown() }
        transactions.tap()
        XCTAssertTrue(app.scrollViews["scroll.transactionsHome"].waitForExistence(timeout: 5))
    }

    private func openBatchDemo(hidden: Bool = false, largeEnglish: Bool = false) -> XCUIApplication {
        var arguments = ["-app.privacy.hideAmounts", hidden ? "YES" : "NO"]
        if largeEnglish { arguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"] }
        let app = launchApp(seedProfile: "showcase", languageCode: largeEnglish ? "en" : "zh-Hans",
                            theme: hidden ? "ocean" : "warm", mode: hidden ? "dark" : "light", arguments: arguments)
        enableBatchPro(in: app, english: largeEnglish)
        let food = recordElement(largeEnglish ? "Dining" : "餐饮", in: app)
        XCTAssertTrue(food.waitForExistence(timeout: 6))
        if food.frame.maxY > app.frame.maxY - 96 {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.58))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -160)),
                        withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        food.press(forDuration: 1)
        app.buttons["action.context.batchEdit"].tap()
        XCTAssertTrue(app.buttons["batch.all"].waitForExistence(timeout: 5))
        return app
    }

    func testBatchEnglishLargeTextAndBack() {
        let app = openBatchDemo(largeEnglish: true)
        let cancel = app.buttons["action.finishBatchEdit"]
        let apply = app.buttons["action.applyBatchCategory"]
        XCTAssertTrue(cancel.isHittable)
        XCTAssertTrue(apply.isHittable)
        XCTAssertEqual(app.staticTexts["batch.count"].label, "1 selected")
        saveScreenshot(named: "batch-english")
        apply.tap()
        let back = app.buttons["batch.picker.close"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["action.confirmBatchCategory"].isEnabled)
        categoryButton("Shopping", in: app).tap()
        XCTAssertEqual(app.staticTexts["batch.preview"].label, "Move 1 to “Shopping”")
        saveScreenshot(named: "batch-english-grid")
        back.tap()
        XCTAssertTrue(cancel.isHittable)
        cancel.tap()
        XCTAssertTrue(app.buttons["tab.transactions"].waitForExistence(timeout: 5))
    }

    func testBatchDayAllAndCancel() {
        let app = openBatchDemo()
        let count = app.staticTexts["batch.count"]
        let amount = app.staticTexts["batch.amount"]
        XCTAssertEqual(count.label, "已选 1 笔")
        XCTAssertFalse(app.buttons["tab.plans"].exists)
        let today = app.buttons["batch.day.today"]
        today.tap()
        XCTAssertEqual(count.label, "已选 2 笔")
        XCTAssertTrue(amount.label.contains("50.00"), amount.label)
        let yesterday = app.buttons["batch.day.yesterday"]
        yesterday.tap()
        XCTAssertEqual(count.label, "已选 4 笔")
        let commute = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'batch.edit.record.' AND label CONTAINS '地铁通勤'")).firstMatch
        commute.tap()
        XCTAssertEqual(count.label, "已选 3 笔")
        XCTAssertTrue(amount.label.contains("74.50"))
        saveScreenshot(named: "batch-page")
        commute.tap()
        app.buttons["action.applyBatchCategory"].tap()
        let food = categoryButton("餐饮", in: app)
        XCTAssertTrue(food.waitForExistence(timeout: 5))
        food.tap()
        XCTAssertTrue(app.staticTexts["batch.preview"].label.contains("1 笔"))
        categoryButton("购物", in: app).tap()
        XCTAssertTrue(app.staticTexts["batch.preview"].label.contains("4 笔"))
        saveScreenshot(named: "batch-choose")
        app.buttons["batch.picker.close"].tap()
        XCTAssertEqual(count.label, "已选 4 笔")
        let all = app.buttons["batch.all"]
        all.tap()
        XCTAssertEqual(all.label, "取消全选")
        all.tap()
        XCTAssertFalse(app.buttons["action.applyBatchCategory"].isEnabled)
        XCTAssertEqual(count.label, "已选 0 笔")
        app.buttons["action.finishBatchEdit"].tap()
        XCTAssertTrue(app.buttons["tab.transactions"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["batch.all"].exists)
        XCTAssertFalse(app.buttons["action.undoBatchCategory"].exists)
    }

    func testBatchMultipleRecordsAndUndo() {
        let app = openBatchDemo()
        app.buttons["batch.day.today"].tap()
        app.buttons["action.applyBatchCategory"].tap()
        categoryButton("购物", in: app).tap()
        XCTAssertTrue(app.staticTexts["batch.preview"].label.contains("2 笔"))
        app.buttons["action.confirmBatchCategory"].tap()
        let undo = app.buttons["action.undoBatchCategory"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        func meals(in category: String) -> Int {
            app.descendants(matching: .any).matching(NSPredicate(
                format: "label BEGINSWITH %@ AND (label CONTAINS '豆浆油条' OR label CONTAINS '轻食沙拉')", category
            )).count
        }
        XCTAssertEqual(meals(in: "购物"), 2)
        undo.tap()
        XCTAssertEqual(meals(in: "餐饮"), 2)
    }

    func testBatchPrivateAndPullDown() {
        let app = openBatchDemo(hidden: true)
        app.buttons["batch.all"].tap()
        XCTAssertEqual(app.staticTexts["batch.amount"].label, "••••")
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'batch.edit.record.'")).firstMatch
        XCTAssertTrue(row.label.contains("••••"), row.label)
        saveScreenshot(named: "batch-dark")
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.10))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 175)))
        XCTAssertTrue(app.buttons["tab.transactions"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["batch.all"].exists)
        XCTAssertFalse(app.buttons["action.undoBatchCategory"].exists)
    }

    func testPicnicBatchEditAndUndo() {
        let app = launchApp()
        enableBatchPro(in: app)
        addFoodExpense(in: app)
        let food = recordElement("餐饮", in: app)
        XCTAssertTrue(food.waitForExistence(timeout: 5))
        food.press(forDuration: 1)
        app.buttons["action.context.batchEdit"].tap()
        let apply = app.buttons["action.applyBatchCategory"]
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'batch.edit.record.'")).firstMatch
        XCTAssertTrue(apply.isEnabled)
        XCTAssertTrue(row.isSelected)
        row.tap()
        XCTAssertFalse(apply.isEnabled)
        row.tap()
        XCTAssertTrue(row.isSelected)
        XCTAssertTrue(apply.isEnabled)
        XCTAssertFalse(app.buttons["action.undoSave"].exists)
        XCTAssertFalse(app.buttons["action.openTransactionSearch"].isHittable)
        saveScreenshot(named: "picnic-batch")
        apply.tap()
        let target = categoryButton("交通", in: app)
        XCTAssertTrue(target.waitForExistence(timeout: 5))
        categoryButton("餐饮", in: app).tap()
        XCTAssertFalse(app.buttons["action.confirmBatchCategory"].isEnabled)
        target.tap()
        let confirm = app.buttons["action.confirmBatchCategory"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertTrue(target.isSelected)
        saveScreenshot(named: "picnic-batch-preview")
        confirm.tap()
        XCTAssertTrue(recordElement("交通", in: app).waitForExistence(timeout: 3))
        app.buttons["action.undoBatchCategory"].tap()
        XCTAssertTrue(food.waitForExistence(timeout: 5))
        XCTAssertFalse(apply.exists)
    }

    func testAppearanceModeCanChangeAfterSeedAndRelaunch() {
        let app = launchApp(theme: "default", mode: "light")
        func openTheme() {
            app.buttons["tab.settings"].tap()
            openAppearanceSettings(in: app)
            app.buttons["settings.theme"].tap()
            XCTAssertTrue(app.navigationBars["主题"].waitForExistence(timeout: 5))
        }
        func assertRenderedMode(_ expected: String) {
            let scheme = app.staticTexts["app.theme.active"]
            let match = NSPredicate(format: "value == %@", expected)
            let rendered = XCTNSPredicateExpectation(predicate: match, object: scheme)
            XCTAssertEqual(XCTWaiter.wait(for: [rendered], timeout: 5), .completed)
        }
        openTheme()
        XCTAssertTrue(app.buttons["mode.light"].isSelected)
        assertRenderedMode("light")
        saveScreenshot(named: "appearance-light")
        app.buttons["mode.dark"].tap()
        XCTAssertTrue(app.buttons["mode.dark"].isSelected)
        assertRenderedMode("dark")
        app.terminate()
        app.launch()
        openTheme()
        XCTAssertTrue(app.buttons["mode.dark"].isSelected)
        assertRenderedMode("dark")
        saveScreenshot(named: "appearance-dark")
        app.buttons["mode.light"].tap()
        XCTAssertTrue(app.buttons["mode.light"].isSelected)
        assertRenderedMode("light")
        app.buttons["mode.dark"].tap()
        app.buttons["mode.system"].tap()
        XCTAssertTrue(app.buttons["mode.system"].isSelected)
        XCTAssertTrue(app.buttons["theme.default"].waitForExistence(timeout: 5))
        saveScreenshot(named: "appearance-system")
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        let scroll = app.scrollViews["scroll.settingsHome"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        let bar = app.navigationBars["我的"]
        let expandedHeight = bar.frame.height
        scroll.swipeUp()
        XCTAssertTrue(app.buttons["settings.category.aiLab"].waitForExistence(timeout: 5))
        XCTAssertLessThan(bar.frame.height, expandedHeight)
        saveScreenshot(named: "appearance-collapsed")
    }

    func testPicnicThemeAndDarkModeReturnToSettings() {
        let app = launchApp(seedProfile: "screenshot_showcase")
        app.buttons["tab.settings"].tap()
        app.buttons["settings.debugProToggle"].tap()
        openAppearanceSettings(in: app)
        app.buttons["settings.theme"].tap()
        app.buttons["theme.ocean"].tap()
        app.buttons["mode.dark"].tap()
        XCTAssertTrue(app.buttons["mode.dark"].isSelected)
        XCTAssertEqual(app.staticTexts["app.theme.active"].label, "ocean")
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["settings.membership"].label.contains("Pro 已激活"))
        saveScreenshot(named: "picnic-ocean-dark")
        openAppearanceSettings(in: app)
        app.buttons["settings.theme"].tap()
        app.buttons["theme.default"].tap()
        app.buttons["mode.system"].tap()
        XCTAssertTrue(app.buttons["mode.system"].isSelected)
        XCTAssertEqual(app.staticTexts["app.theme.active"].label, "default")
    }

    func testPicnicPlanPreferencesPersistOnReturn() {
        let app = launchApp()
        app.buttons["tab.settings"].tap()
        app.buttons["settings.category.featureExtensions"].tap()
        app.buttons["settings.planSettings"].tap()
        let toggle = app.switches["settings.planSettings.subscriptionConfirmation"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        let previous = toggle.value as? String
        XCTAssertGreaterThanOrEqual(toggle.frame.height, 44)
        saveScreenshot(named: "switch-before")
        let previousHorizon = [30, 90, 365].first { app.buttons["forecast.\($0)"].isSelected } ?? 30
        let target = app.buttons[previousHorizon == 90 ? "forecast.30" : "forecast.90"]
        target.tap()
        toggle.tap()
        XCTAssertTrue(target.isSelected)
        XCTAssertNotEqual(toggle.value as? String, previous)
        saveScreenshot(named: "picnic-plans-controls")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["settings.planSettings"].tap()
        XCTAssertTrue(target.isSelected)
        XCTAssertNotEqual(toggle.value as? String, previous)
        toggle.tap()
        app.buttons["forecast.\(previousHorizon)"].tap()
        XCTAssertEqual(toggle.value as? String, previous)
    }

    func testPicnicCancelDeleteAndReopen() {
        let app = launchApp(mode: "dark")
        addFoodExpense(in: app)
        let row = recordElement("餐饮", in: app)
        let confirm = app.buttons["action.confirmDeleteRecord"]
        for shouldDelete in [false, true] {
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            row.press(forDuration: 1.1)
            app.buttons["action.context.deleteRecord"].tap()
            XCTAssertTrue(confirm.waitForExistence(timeout: 5))
            if shouldDelete {
                confirm.tap()
                let undo = app.buttons["action.undoDeleteRecord"]
                XCTAssertTrue(undo.waitForExistence(timeout: 4))
                saveScreenshot(named: "picnic-undo-dark")
                undo.tap()
            } else {
                saveScreenshot(named: "picnic-confirm-dark")
                app.buttons["prompt.dismiss"].tap()
                XCTAssertFalse(confirm.waitForExistence(timeout: 1))
                XCTAssertFalse(app.buttons["action.undoDeleteRecord"].exists)
            }
        }
        XCTAssertSavedFoodExpenseExists(in: app)
    }

    func testPaymentForwardingRulesAndPreview() {
        for hidden in [false, true] {
            uiTestStoreID = UUID().uuidString
            let app = launchApp(languageCode: hidden ? "en" : "zh-Hans", theme: "default", mode: hidden ? "dark" : "light",
                                arguments: ["-app.privacy.lockEnabled", "NO", "-app.privacy.hideAmounts", hidden ? "YES" : "NO"])
            app.buttons["tab.settings"].tap()
            app.buttons["settings.category.featureExtensions"].tap()
            app.buttons["settings.quickSetup"].tap()
            app.buttons["quickSetup.tab.messages"].tap()
            let mode = app.buttons["payments.mode"]
            XCTAssertTrue(mode.waitForExistence(timeout: 5))
            XCTAssertEqual(mode.value as? String, hidden ? "Off" : "关闭")
            if !hidden {
                mode.tap()
                app.buttons["仅诊断"].firstMatch.tap()
                XCTAssertTrue(app.staticTexts["payments.received"].waitForExistence(timeout: 5))
                saveScreenshot(named: "forward-diagnostics")
                for enable in [false, true] {
                    mode.tap()
                    app.buttons["智能保存"].firstMatch.tap()
                    app.buttons[enable ? "prompt.confirm" : "prompt.dismiss"].tap()
                    let changed = XCTNSPredicateExpectation(
                        predicate: NSPredicate(format: "value == %@", enable ? "智能保存" : "仅诊断"), object: mode)
                    wait(for: [changed], timeout: 5)
                }
                mode.tap()
                app.buttons["关闭"].firstMatch.tap()
                XCTAssertEqual(mode.value as? String, "关闭")
            } else {
                app.buttons["payments.source"].tap()
                app.buttons["WeChat Pay"].firstMatch.tap()
                if #unavailable(iOS 27) {
                    XCTAssertTrue(app.staticTexts["payments.unsupported"].waitForExistence(timeout: 5))
                    XCTAssertFalse(mode.exists)
                }
                saveScreenshot(named: "forward-wallet")
            }
            let sample = app.buttons["payments.sample"]
            if !sample.isHittable { app.swipeUp() }
            sample.tap()
            let amount = app.staticTexts["payments.amount"]
            XCTAssertTrue(amount.waitForExistence(timeout: 5))
            if hidden {
                XCTAssertEqual(amount.label, "••••")
                XCTAssertFalse(app.debugDescription.contains("北门咖啡"))
                XCTAssertFalse(app.debugDescription.contains("28.00"))
            } else {
                XCTAssertTrue(amount.label.contains("28"))
            }
            let clear = app.buttons["payments.clear"]
            if !clear.isHittable || amount.frame.maxY > app.frame.maxY - 130 { app.swipeUp() }
            saveScreenshot(named: hidden ? "forward-hidden" : "forward-preview")
            clear.tap()
            wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: amount)], timeout: 4)
            XCTAssertFalse(app.buttons["payments.check"].isEnabled)
            app.terminate()
        }
    }

    func testReceiptModeConsentReviewAndUndo() {
        uiTestStoreID = UUID().uuidString
        let app = launchApp(languageCode: "zh-Hans", theme: "default", mode: "light",
                            arguments: ["-app.privacy.lockEnabled", "NO", "-app.privacy.hideAmounts", "NO"],
                            receiptFixture: true)
        app.buttons["tab.settings"].tap()
        app.buttons["settings.category.featureExtensions"].tap()
        app.buttons["settings.quickSetup"].tap()
        let mode = app.buttons["receipt.mode"]
        XCTAssertTrue(mode.waitForExistence(timeout: 6))
        mode.tap()
        app.buttons["智能保存"].firstMatch.tap()
        XCTAssertTrue(app.buttons["prompt.dismiss"].waitForExistence(timeout: 5))
        app.buttons["prompt.dismiss"].tap()
        XCTAssertEqual(mode.value as? String, "每次确认")
        mode.tap()
        app.buttons["智能保存"].firstMatch.tap()
        app.buttons["prompt.confirm"].tap()
        let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "智能保存"), object: mode)
        wait(for: [updated], timeout: 5)
        saveScreenshot(named: "receipt-smart")
        app.buttons["receipt.history"].tap()
        let review = app.buttons["receipt.review"]
        XCTAssertTrue(review.waitForExistence(timeout: 5))
        saveScreenshot(named: "receipt-inbox")
        review.tap()
        XCTAssertTrue(app.buttons["scan.save"].waitForExistence(timeout: 5))
        app.buttons["scan.save"].tap()
        XCTAssertTrue(app.buttons["receipt.edit"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["receipt.review"].exists)
        saveScreenshot(named: "receipt-posted")
        app.buttons["receipt.edit"].tap()
        XCTAssertTrue(app.buttons["action.cancelRecordEdit"].waitForExistence(timeout: 5))
        app.buttons["action.cancelRecordEdit"].tap()
        XCTAssertTrue(app.buttons["receipt.remove"].waitForExistence(timeout: 5))
        app.buttons["receipt.remove"].tap()
        app.buttons["prompt.confirm"].tap()
        XCTAssertTrue(app.staticTexts["暂无记账记录"].waitForExistence(timeout: 5))
    }

    func testReceiptActivityRespectsPrivacyAndDiscard() {
        uiTestStoreID = UUID().uuidString
        let app = launchApp(languageCode: "en", theme: "default", mode: "dark",
                            arguments: ["-app.privacy.lockEnabled", "NO", "-app.privacy.hideAmounts", "YES"],
                            receiptFixture: true)
        app.buttons["tab.settings"].tap()
        app.buttons["settings.category.featureExtensions"].tap()
        app.buttons["settings.quickSetup"].tap()
        app.buttons["receipt.history"].tap()
        XCTAssertTrue(app.buttons["receipt.review"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.debugDescription.contains("18.50"))
        XCTAssertFalse(app.debugDescription.contains("Garden Cafe"))
        saveScreenshot(named: "receipt-hidden")
        app.buttons["receipt.remove"].tap()
        app.buttons["prompt.confirm"].tap()
        XCTAssertTrue(app.staticTexts["No entries yet"].waitForExistence(timeout: 5))
    }

    func testShortcutTemplateModeAndMerchantSettings() {
        let first = launchApp(arguments: ["-app.privacy.hideAmounts", "NO"])
        addFoodExpense(in: first)
        XCTAssertTrue(recordElement("餐饮", in: first).waitForExistence(timeout: 5))
        tapAddRecord(in: first)
        openEntryModes(in: first)
        first.buttons["action.recordTemplates"].tap()
        let pin = first.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'action.pinTemplate.'")).firstMatch
        XCTAssertTrue(pin.waitForExistence(timeout: 5))
        let id = pin.identifier.replacingOccurrences(of: "action.pinTemplate.", with: "quickSetup.template.")
        pin.tap()
        XCTAssertTrue(first.staticTexts["已置顶"].waitForExistence(timeout: 5))
        first.terminate()

        let app = launchApp(arguments: ["-app.privacy.hideAmounts", "YES"])
        app.buttons["tab.settings"].tap()
        app.buttons["settings.category.featureExtensions"].tap()
        app.buttons["settings.quickSetup"].tap()
        app.buttons["quickSetup.tab.templates"].tap()
        let template = app.buttons[id]
        XCTAssertTrue(template.waitForExistence(timeout: 5))
        XCTAssertTrue(template.label.contains("••••"), template.label)
        XCTAssertFalse(template.label.contains("12.00"))
        saveScreenshot(named: "template-shortcut-hidden")
        template.tap()
        let fixed = app.switches["quickSetup.fixed"]
        XCTAssertTrue(fixed.waitForExistence(timeout: 5))
        fixed.tap()
        app.buttons["quickSetup.saveTemplate"].tap()
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "每次询问"), object: template)
        wait(for: [changed], timeout: 6)
        saveScreenshot(named: "template-shortcut-ask")
        app.buttons["quickSetup.tab.phrase"].tap()
        let learn = app.switches["quickSetup.learn"]
        XCTAssertTrue(learn.waitForExistence(timeout: 5))
        if !learn.isHittable { app.swipeUp() }
        let before = learn.value as? String
        learn.tap()
        XCTAssertNotEqual(learn.value as? String, before)
        let rules = app.buttons["quickSetup.merchants"]
        XCTAssertTrue(rules.waitForExistence(timeout: 5))
        if !rules.isHittable || rules.frame.maxY > app.frame.maxY - 60 { app.swipeUp() }
        saveScreenshot(named: "shortcut-learning")
        rules.tap()
        XCTAssertTrue(app.switches["merchant.icons"].waitForExistence(timeout: 5))
    }

    func testShortcutSetupShowsCaptureOrderAndOpensTextPreview() {
        for language in ["zh-Hans", "en", "zh-Hant", "ja"] {
            uiTestStoreID = UUID().uuidString
            let dark = language == "en" || language == "ja"
            let app = launchApp(languageCode: language, theme: "default", mode: dark ? "dark" : "light",
                                arguments: ["-app.privacy.hideAmounts", language == "zh-Hant" ? "YES" : "NO"])
            app.buttons["tab.settings"].tap()
            app.buttons["settings.category.featureExtensions"].tap()
            app.buttons["settings.quickSetup"].tap()
            let first = app.staticTexts["quickSetup.capture"]
            XCTAssertTrue(first.waitForExistence(timeout: 5))
            XCTAssertLessThan(first.frame.minY, app.staticTexts["quickSetup.draft"].frame.minY)
            XCTAssertTrue(app.staticTexts["quickSetup.bind"].exists)
            XCTAssertTrue(app.buttons["quickSetup.create"].exists)
            saveScreenshot(named: "setup-screen-" + language)
            app.buttons["quickSetup.tab.phrase"].tap()
            XCTAssertTrue(app.staticTexts["quickSetup.record"].waitForExistence(timeout: 5))
            saveScreenshot(named: "setup-phrase-" + language)
            app.buttons["quickSetup.try"].tap()
            let preview = app.staticTexts["shortcut.amount"]
            XCTAssertTrue(preview.waitForExistence(timeout: 5))
            if language == "zh-Hant" { XCTAssertEqual(preview.label, "••••") }
            app.terminate()
        }
    }

    func testShortcutGuidePreviewsLocallyAcrossLanguages() {
        for (language, dining, card, mode, hidden) in [
            ("zh-Hans", "餐饮", "银行卡", "light", false), ("en", "Dining", "Bank Card", "dark", false),
            ("zh-Hant", "餐飲", "銀行卡", "light", true), ("ja", "食事", "銀行カード", "dark", false)
        ] {
            uiTestStoreID = UUID().uuidString
            let app = launchApp(languageCode: language, theme: "default", mode: mode,
                                arguments: ["-app.privacy.hideAmounts", hidden ? "YES" : "NO"])
            app.buttons["tab.settings"].tap()
            let lab = app.buttons["settings.category.aiLab"]
            XCTAssertTrue(lab.waitForExistence(timeout: 5))
            revealSettingsEntry(lab, in: app)
            lab.tap()
            app.buttons["settings.siriShortcuts"].tap()
            let amount = app.staticTexts["shortcut.amount"]
            XCTAssertTrue(amount.waitForExistence(timeout: 5))
            waitForLabel(dining, on: app.staticTexts["siri.try.category"])
            if hidden {
                XCTAssertEqual(amount.label, "••••")
                XCTAssertTrue(app.secureTextFields["shortcut.input"].exists)
                XCTAssertFalse(app.debugDescription.contains("午餐 28"))
            } else {
                XCTAssertTrue(amount.label.contains("28"))
            }
            saveScreenshot(named: "shortcut-" + language)
            app.buttons["shortcut.sample.salary"].tap()
            if !hidden { XCTAssertTrue(amount.label.replacingOccurrences(of: ",", with: "").contains("8000")) }
            app.buttons["shortcut.sample.transfer"].tap()
            waitForLabel(card, on: app.staticTexts["siri.try.to"])
            XCTAssertFalse(app.staticTexts["siri.try.category"].exists)
            saveScreenshot(named: "transfer-" + language)
            if language == "en" {
                let input = app.textFields["shortcut.input"]
                input.tap()
                input.typeText(" 3")
                XCTAssertFalse(amount.exists)
                app.buttons["shortcut.preview"].tap()
                XCTAssertTrue(app.staticTexts["shortcut.feedback"].waitForExistence(timeout: 5))
                XCTAssertFalse(amount.exists)
            }
            app.terminate()
        }
    }

    func testPicnicAIConfigurationCancelsProviderChange() {
        let app = launchApp()
        app.buttons["tab.settings"].tap()
        let lab = app.buttons["settings.category.aiLab"]
        XCTAssertTrue(lab.waitForExistence(timeout: 5))
        revealSettingsEntry(lab, in: app)
        lab.tap()
        let configuration = app.buttons["settings.ai"]
        configuration.tap()
        let options = ["claude", "qwen", "deepseek"].map { app.buttons["provider." + $0] }
        XCTAssertTrue(options[0].waitForExistence(timeout: 5))
        guard let original = options.first(where: { $0.isSelected }),
              let other = options.first(where: { !$0.isSelected }) else {
            return XCTFail("Provider selection not exposed")
        }
        other.tap()
        XCTAssertTrue(other.isSelected)
        saveScreenshot(named: "picnic-ai")
        app.buttons["settings.ai.cancel"].tap()
        configuration.tap()
        XCTAssertTrue(original.waitForExistence(timeout: 5))
        XCTAssertTrue(original.isSelected)
        app.buttons["settings.ai.cancel"].tap()
    }

    func testLongNoteAndLargeAmountRemainReadableAndPrivate() {
        let app = launchApp()
        let note = String(repeating: "Weekend trip ", count: 5) + "receipt"
        let digits = "123456789012"
        addExpense(in: app, categoryName: "餐饮", amountDigits: digits.map(String.init), note: note)
        let row = recordElement("餐饮", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 6))
        let expense = app.staticTexts["summary.home.expense.value"]
        XCTAssertEqual(expense.label, "¥123,456,789,012.00")
        XCTAssertTrue(row.label.contains("receipt"))
        XCTAssertTrue(row.label.contains(expense.label))
        XCTAssertTrue(app.frame.contains(expense.frame))
        XCTAssertLessThanOrEqual(row.frame.maxX, app.frame.maxX)
        saveScreenshot(named: "large-amount-note")
        app.buttons["home.hideAmounts"].tap()
        XCTAssertEqual(expense.label, "••••")
        XCTAssertFalse(row.label.contains("123,456"))
        app.buttons["home.hideAmounts"].tap()
    }

    func testAccessibilityTextAndPeriodPanel() {
        let app = launchApp(seedProfile: "screenshot_showcase", mode: "dark",
                            arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let amount = app.staticTexts["summary.home.expense.value"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        XCTAssertTrue(app.frame.contains(amount.frame))
        saveScreenshot(named: "large-text-home")
        app.buttons["home.period.title"].tap()
        let close = app.buttons["sheet.homePeriodPicker.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        XCTAssertTrue(close.isHittable)
        saveScreenshot(named: "large-text-period")
        close.tap()
        XCTAssertTrue(app.buttons["button.addRecord"].isHittable)
    }

    func testInspectExpenseAndOpenDay() {
        let app = launchApp(seedProfile: "screenshot_showcase")
        app.buttons["tab.insights"].tap()
        let expense = app.buttons["insights.trend.expense"]
        XCTAssertTrue(expense.waitForExistence(timeout: 6))
        expense.tap()
        XCTAssertTrue(expense.isSelected)
        let readout = app.buttons["insights.trend.readout"]
        XCTAssertTrue(readout.label.contains("¥"))
        saveScreenshot(named: "trend-expense")
        readout.tap()
        XCTAssertTrue(app.scrollViews["scroll.insightsDayDetail"].waitForExistence(timeout: 5))
        saveScreenshot(named: "trend-day")
    }

    func testInspectCalendar() {
        let app = launchApp(seedProfile: "screenshot_showcase")
        app.buttons["tab.insights"].tap()
        let day = app.buttons["insights.heatmap.day.1"]
        let scroll = app.scrollViews["scroll.insightsHome"]
        for _ in 0..<6 where !day.isHittable { scroll.swipeUp() }
        XCTAssertTrue(day.isHittable)
        saveScreenshot(named: "insights-calendar")
        day.tap()
        XCTAssertTrue(app.scrollViews["scroll.insightsDayDetail"].waitForExistence(timeout: 5))
    }

    func testPaydayCarryAndDailyAllowance() throws {
        let app = launchApp(mode: "light", arguments: ["-app.privacy.hideAmounts", "NO"])
        addFoodExpense(in: app)
        app.buttons["tab.settings"].tap()
        app.buttons["settings.debugProToggle"].tap()
        app.buttons["tab.plans"].tap()
        app.buttons["action.editBudget.month"].tap()
        let payday = app.buttons["budget.payday"]
        XCTAssertTrue(payday.waitForExistence(timeout: 6))
        payday.tap()
        app.buttons["每月 5 日"].firstMatch.tap()
        let toggle = app.switches["toggle.budgetRollover"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 6))
        toggle.tap()
        let deduct = app.switches["cycle.overspend"]
        XCTAssertTrue(deduct.waitForExistence(timeout: 6))
        deduct.tap()
        saveScreenshot(named: "cycle-editor")
        app.buttons["action.saveBudget"].tap()
        let amount = app.staticTexts["budget.allowance"]
        XCTAssertTrue(amount.waitForExistence(timeout: 6))
        saveScreenshot(named: "cycle-plan")
        app.buttons["tab.transactions"].tap()
        let daily = app.staticTexts["home.dailyAllowance"]
        XCTAssertTrue(daily.waitForExistence(timeout: 6))
        let text = daily.label
        XCTAssertTrue(text.contains("¥"))
        saveScreenshot(named: "cycle-home")
        app.terminate()
        app.launch()
        XCTAssertTrue(daily.waitForExistence(timeout: 6))
        XCTAssertEqual(text, daily.label)
        app.buttons["tab.plans"].tap()
        app.buttons["action.editBudget.month"].tap()
        XCTAssertTrue(deduct.waitForExistence(timeout: 6))
        XCTAssertEqual(deduct.value as? String, "1")
        XCTAssertEqual(payday.value as? String, "每月 5 日")
    }

    func testFortnightBudget() {
        let app = launchApp(mode: "dark", arguments: ["-app.privacy.hideAmounts", "NO"])
        app.buttons["tab.plans"].tap()
        let edit = app.buttons["action.editBudget.week"]
        XCTAssertTrue(edit.waitForExistence(timeout: 6))
        if !edit.isHittable || edit.frame.maxY > app.frame.maxY - 110 { app.scrollViews["scroll.plansHome"].swipeUp() }
        edit.tap()
        XCTAssertTrue(app.buttons["cycle.fortnight"].waitForExistence(timeout: 5))
        app.buttons["cycle.fortnight"].tap()
        XCTAssertTrue(app.buttons["cycle.anchor"].waitForExistence(timeout: 6))
        saveScreenshot(named: "cycle-fortnight")
        app.buttons["action.saveBudget"].tap()
        XCTAssertTrue(app.buttons["action.editBudget.fortnight"].waitForExistence(timeout: 6))
        app.scrollViews["scroll.plansHome"].swipeDown()
        app.buttons["tab.transactions"].tap()
        XCTAssertTrue(app.staticTexts["home.dailyAllowance"].waitForExistence(timeout: 6))
    }

    func testTripBudgetCreationAndDeletion() {
        let app = launchApp(mode: "light", arguments: ["-app.privacy.hideAmounts", "NO"])
        app.buttons["tab.settings"].tap()
        app.buttons["settings.debugProToggle"].tap()
        app.buttons["tab.plans"].tap()
        app.buttons["action.addPlan"].tap()
        app.buttons["新增专项预算"].firstMatch.tap()
        XCTAssertTrue(app.buttons["budget.period"].waitForExistence(timeout: 5))
        app.buttons["budget.period"].tap()
        app.buttons["旅行预算"].firstMatch.tap()
        let name = app.textFields["budget.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 6))
        name.tap()
        name.typeText("Kyoto")
        let amount = app.textFields["input.budgetAmount"]
        amount.tap()
        amount.typeText("600")
        let save = app.buttons["action.saveBudget"]
        let tag = app.textFields["budget.tag"]
        if !tag.isHittable { app.swipeUp() }
        tag.tap()
        tag.typeText("#Trip,X")
        XCTAssertTrue(app.staticTexts["cycle.invalidTag"].waitForExistence(timeout: 4))
        XCTAssertFalse(save.isEnabled)
        tag.typeText(XCUIKeyboardKey.delete.rawValue + XCUIKeyboardKey.delete.rawValue)
        XCTAssertTrue(save.isEnabled)
        saveScreenshot(named: "cycle-trip-editor")
        save.tap()
        let edit = app.buttons["action.editBudget.trip"]
        XCTAssertTrue(edit.waitForExistence(timeout: 6))
        if !edit.isHittable || edit.frame.maxY > app.frame.maxY - 110 { app.scrollViews["scroll.plansHome"].swipeUp() }
        saveScreenshot(named: "cycle-trip")
        edit.tap()
        XCTAssertTrue(tag.waitForExistence(timeout: 6))
        XCTAssertEqual(tag.value as? String, "Trip")
        let remove = app.buttons["budget.delete"]
        XCTAssertTrue(remove.waitForExistence(timeout: 6))
        if !remove.isHittable { app.swipeUp() }
        remove.tap()
        app.buttons["prompt.confirm"].tap()
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: edit)], timeout: 6)
    }

    func testBudgetGuidanceAndWeekForecast() {
        let app = launchApp(seedProfile: "screenshot_showcase")
        app.buttons["tab.settings"].tap()
        app.buttons["settings.debugProToggle"].tap()
        app.buttons["tab.plans"].tap()
        let amount = app.staticTexts["budget.allowance"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        XCTAssertTrue(amount.label.contains("¥"))
        saveScreenshot(named: "pace-month")
        let week = app.buttons["forecast.week.true"]
        let scroll = app.scrollViews["scroll.plansHome"]
        for _ in 0..<3 where !week.isHittable { scroll.swipeUp() }
        week.tap()
        XCTAssertTrue(week.isSelected)
        saveScreenshot(named: "pace-week")
    }

    func testPrivateBudgetAndChart() {
        let app = launchApp(seedProfile: "screenshot_showcase", arguments: ["-app.privacy.hideAmounts", "YES"])
        app.buttons["tab.plans"].tap()
        XCTAssertTrue(app.staticTexts["budget.month.remaining"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["budget.allowance"].exists)
        app.buttons["tab.insights"].tap()
        XCTAssertTrue(app.buttons["insight.period.month"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["insights.trend.income"].exists)
    }

    func testPicnicLocalizedNavigationAndPanels() {
        for (language, theme, mode) in [("zh-Hans", "default", "light"), ("en", "ocean", "dark"),
                                        ("zh-Hant", "brandWarm", "light"), ("ja", "iris", "dark")] {
            uiTestStoreID = UUID().uuidString
            let app = launchApp(seedProfile: "screenshot_showcase", languageCode: language,
                                theme: theme, mode: mode,
                                arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXL"])
            let settings = app.buttons["tab.settings"]
            XCTAssertTrue(settings.waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["app.theme.active"].label, theme)
            XCTAssertGreaterThanOrEqual(settings.frame.height, 44)
            saveScreenshot(named: "picnic-home-" + language.lowercased())
            app.buttons["home.period.title"].tap()
            let close = app.buttons["sheet.homePeriodPicker.close"]
            XCTAssertTrue(close.waitForExistence(timeout: 5))
            saveScreenshot(named: "picnic-period-" + language.lowercased())
            close.tap()
            settings.tap()
            XCTAssertTrue(app.buttons["settings.category.featureExtensions"].waitForExistence(timeout: 5))
            saveScreenshot(named: "picnic-settings-" + language.lowercased())
            app.terminate()
        }
    }

    @MainActor
    private func openAIEntry(_ text: String, language: String = "zh-Hans", approved: Bool = true) -> XCUIApplication {
        let app = launchApp(languageCode: language, theme: language == "en" ? "ocean" : "default",
                            mode: language == "en" ? "dark" : "light",
                            arguments: ["-app.privacy.lockEnabled", "NO", "-app.privacy.hideAmounts", "NO",
                                        "-app.currency.autoUpdate", "NO", "-app.ai.provider", "qwen",
                                        "-app.ai.qwenAPIKey", "offline-test",
                                        "-app.ai.privacy.acknowledgedProvider", approved ? "qwen" : "none"])
        enableBatchPro(in: app, english: language == "en")
        var url = URLComponents(string: "numi://record")!
        url.queryItems = [URLQueryItem(name: "text", value: text)]
        XCUIDevice.shared.system.open(url.url!)
        let input = app.textViews["input.aiQuickRecordPrompt"]
        XCTAssertTrue(input.waitForExistence(timeout: 8))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(input.value as? String, text)
        XCTAssertFalse(app.buttons["action.cancelAIRecord"].exists)
        return app
    }

    @MainActor
    func testAIEntryLinkRespectsLock() {
        let app = launchApp(arguments: ["-app.privacy.lockEnabled", "YES"])
        XCTAssertTrue(app.staticTexts["应用已锁定"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.scrollViews["scroll.transactionsHome"].exists)
        XCUIDevice.shared.system.open(URL(string: "numi://record?text=private")!)
        XCTAssertTrue(app.staticTexts["应用已锁定"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.textViews["input.aiQuickRecordPrompt"].exists)
        XCTAssertFalse(app.buttons["prompt.confirm"].exists)
        XCTAssertFalse(app.buttons["action.cancelAIRecord"].exists)
    }

    @MainActor
    func testAIEntryRequiresApprovalAndAccountBeforeSave() {
        let app = openAIEntry("午餐 18.50", approved: false)
        saveScreenshot(named: "ai-entry")
        app.buttons["action.submitAIQuickRecord"].tap()
        let confirm = app.buttons["prompt.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS '通义千问'")).firstMatch.exists)
        saveScreenshot(named: "ai-consent")
        confirm.tap()
        let save = app.buttons["action.submitRecord"]
        XCTAssertTrue(save.waitForExistence(timeout: 8))
        XCTAssertFalse(save.isEnabled)
        saveScreenshot(named: "ai-choice")
        app.buttons["picker.inlineRecordAccount"].tap()
        accountButton("现金", in: app).tap()
        XCTAssertTrue(save.isEnabled)
        saveScreenshot(named: "ai-ready")
        save.tap()
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'record.' AND label CONTAINS '18.50'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 6))
    }

    @MainActor
    func testAIEntryCancelRestoresText() {
        let app = openAIEntry("Slow")
        app.buttons["action.submitAIQuickRecord"].tap()
        let cancel = app.buttons["action.cancelAIRecord"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 7))
        cancel.tap()
        let input = app.textViews["input.aiQuickRecordPrompt"]
        XCTAssertTrue(input.waitForExistence(timeout: 7))
        XCTAssertEqual(input.value as? String, "Slow")
        XCTAssertFalse(app.buttons["action.submitRecord"].exists)
        XCTAssertFalse(app.buttons["prompt.confirm"].exists)
    }

    @MainActor
    func testAIEntryOfflineRetryAndEditInEnglish() {
        let app = openAIEntry("Offline", language: "en")
        app.buttons["action.submitAIQuickRecord"].tap()
        let retry = app.buttons["prompt.confirm"]
        XCTAssertTrue(retry.waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'connection'")).firstMatch.exists)
        saveScreenshot(named: "ai-offline")
        retry.tap()
        let edit = app.buttons["Edit Input"]
        XCTAssertTrue(edit.waitForExistence(timeout: 7))
        edit.tap()
        let input = app.textViews["input.aiQuickRecordPrompt"]
        XCTAssertTrue(input.waitForExistence(timeout: 7))
        XCTAssertEqual(input.value as? String, "Offline")
        input.tap()
        input.typeText(" lunch")
        app.buttons["action.submitAIQuickRecord"].tap()
        let save = app.buttons["action.submitRecord"]
        XCTAssertTrue(save.waitForExistence(timeout: 7))
        let account = app.buttons["picker.inlineRecordAccount"]
        XCTAssertEqual(account.value as? String, "Choose account")
        XCTAssertFalse(save.isEnabled)
        XCTAssertTrue(save.isHittable)
        let keypad = app.buttons["keypad.0"]
        let visible = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: keypad)
        wait(for: [visible], timeout: 5)
        saveScreenshot(named: "ai-english")
    }

    func testPicnicQuickRecordRoutesToConfigurationWithoutKey() {
        let app = launchApp(arguments: ["-record.showAI", "YES", "-app.ai.claudeAPIKey", "", "-app.ai.qwenAPIKey", "", "-app.ai.deepseekAPIKey", ""])
        enableBatchPro(in: app)
        tapAddRecord(in: app)
        openEntryModes(in: app)
        let quickRecord = app.buttons["action.aiQuickRecord"]
        XCTAssertTrue(quickRecord.waitForExistence(timeout: 5))
        quickRecord.tap()
        let input = app.textViews["input.aiQuickRecordPrompt"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        input.typeText("Lunch 18")
        app.buttons["action.submitAIQuickRecord"].tap()
        let configure = app.buttons["prompt.confirm"]
        XCTAssertTrue(configure.waitForExistence(timeout: 7))
        saveScreenshot(named: "picnic-missing-key")
        configure.tap()
        let cancel = app.buttons["settings.ai.cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.tap()
        XCTAssertTrue(app.buttons["settings.category.aiLab"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testWidgetUpcomingOpensTheSubscriptionWithoutRecordingIt() {
        let app = launchApp(arguments: ["-app.privacy.lockEnabled", "NO", "-app.subscription.requiresConfirmation", "YES"])
        createMusicSubscription(in: app)
        XCUIDevice.shared.system.open(URL(string: "numi://upcoming")!)
        XCTAssertTrue(app.scrollViews["scroll.subscriptionDetail"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Music"].exists)
        XCTAssertFalse(app.buttons["action.undoSave"].exists)
    }

    private func waitForGrowthButton(_ button: XCUIElement) {
        let ready = NSPredicate(format: "exists == true AND hittable == true")
        wait(for: [XCTNSPredicateExpectation(predicate: ready, object: button)], timeout: 6)
    }

    private func openGrowth(_ app: XCUIApplication) {
        let entry = app.buttons["growth.home"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10))
        entry.tap()
        XCTAssertTrue(app.buttons["growth.calendar"].waitForExistence(timeout: 6))
    }

    func testGrowthHomeHeaderOpensInboxAndDiary() {
        let app = companionApp(seeded: true)
        let inbox = app.buttons["growth.inbox"]
        XCTAssertTrue(inbox.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["growth.home"].label.contains("我的糯米"))
        XCTAssertTrue(app.buttons["growth.home"].label.contains("本周已记录"))
        XCTAssertLessThan(inbox.frame.midY, app.buttons["home.period.title"].frame.minY)
        saveScreenshot(named: "home-b")
        inbox.tap()
        let welcome = app.buttons["mail.welcome0"]
        XCTAssertTrue(welcome.waitForExistence(timeout: 6))
        welcome.tap()
        XCTAssertTrue(app.buttons["mail.close"].waitForExistence(timeout: 6))
        app.buttons["mail.close"].tap()
        waitForGrowthButton(app.buttons["growth.close"])
        app.buttons["growth.close"].tap()
        waitForGrowthButton(app.buttons["growth.home"])
        openGrowth(app)
    }

    func testGrowthUnreadFilterAndReadNext() {
        let app = companionApp(seeded: true)
        let inbox = app.buttons["growth.inbox"]
        waitForGrowthButton(inbox)
        XCTAssertFalse((inbox.value as? String ?? "").isEmpty)
        inbox.tap()
        let unread = app.buttons["mail.filter.unread"]
        waitForGrowthButton(unread)
        unread.tap()
        let welcome = app.buttons["mail.welcome0"]
        waitForGrowthButton(welcome)
        saveScreenshot(named: "mail-unread")
        welcome.tap()
        let next = app.buttons["mail.next"]
        waitForGrowthButton(next)
        saveScreenshot(named: "mail-open")
        next.tap()
        waitForGrowthButton(app.buttons["mail.close"])
        app.buttons["mail.close"].tap()
        waitForGrowthButton(unread)
        XCTAssertFalse(welcome.exists)
        XCTAssertTrue(app.staticTexts["信都读完啦"].waitForExistence(timeout: 5))
        app.buttons["mail.filter.all"].tap()
        waitForGrowthButton(welcome)
        XCTAssertFalse(welcome.label.contains("未读"))
        app.buttons["growth.close"].tap()
        waitForGrowthButton(inbox)
        XCTAssertTrue((inbox.value as? String ?? "").isEmpty)
    }

    func testGrowthReplaceFullBadgeSelection() {
        let app = companionApp(seeded: true)
        openGrowth(app)
        app.buttons["growth.badges"].tap()
        let earned = app.buttons["badge.filter.earned"]
        waitForGrowthButton(earned)
        app.buttons["badge.filter.inProgress"].tap()
        XCTAssertTrue(app.buttons["badge.month"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["badge.hello"].exists)
        earned.tap()
        for id in ["hello", "three", "seven", "pages"] {
            let item = app.buttons["badge." + id]
            waitForGrowthButton(item)
            item.tap()
            let pin = app.buttons["growth.pin"]
            waitForGrowthButton(pin)
            pin.tap()
            if id == "pages" {
                let slot = app.buttons["growth.replace.three"]
                waitForGrowthButton(slot)
                saveScreenshot(named: "badge-replace")
                slot.tap()
            }
            waitForLabel("从主页取下", on: pin)
            app.buttons["badge.close"].tap()
            waitForGrowthButton(item)
        }
        XCTAssertTrue(app.buttons["badge.pages"].label.contains("展示中"))
        XCTAssertFalse(app.buttons["badge.three"].label.contains("展示中"))
        saveScreenshot(named: "badge-earned")
    }

    func testGrowthQuietDayAndExpense() {
        let app = companionApp()
        let quiet = app.buttons["growth.quiet"]
        XCTAssertTrue(quiet.waitForExistence(timeout: 10))
        quiet.tap()
        app.buttons["growth.confirm"].tap()
        XCTAssertTrue(app.buttons["撤销无消费"].waitForExistence(timeout: 6))
        saveScreenshot(named: "growth-home")
        quiet.tap()
        XCTAssertTrue(app.buttons["今日无消费"].waitForExistence(timeout: 6))
        quiet.tap()
        app.buttons["growth.confirm"].tap()
        XCTAssertTrue(app.buttons["撤销无消费"].waitForExistence(timeout: 6))
        addFoodExpense(in: app)
        XCTAssertTrue(app.buttons["action.undoSave"].waitForExistence(timeout: 8))
        XCTAssertFalse(quiet.exists)
        app.buttons["action.undoSave"].tap()
        XCTAssertTrue(app.buttons["今日无消费"].waitForExistence(timeout: 8))
    }

    func testGrowthFootprintsAndGoal() {
        let app = companionApp(seeded: true)
        openGrowth(app)
        saveScreenshot(named: "growth-center")
        app.buttons["growth.room"].tap()
        app.buttons["growth.calendar"].tap()
        let goal = app.buttons["growth.goal.5"]
        waitForGrowthButton(goal)
        goal.tap()
        let selected = NSPredicate(format: "isSelected == true")
        wait(for: [XCTNSPredicateExpectation(predicate: selected, object: goal)], timeout: 4)
        saveScreenshot(named: "growth-footprints")
        app.buttons["growth.annual"].tap()
        XCTAssertTrue(app.buttons["growth.annual"].waitForExistence(timeout: 6))
        saveScreenshot(named: "growth-annual")
        app.buttons["growth.back"].tap()
        app.buttons["growth.close"].tap()
        app.buttons["tab.settings"].tap()
        let entry = app.buttons["growth.profile"]
        XCTAssertTrue(entry.waitForExistence(timeout: 8))
        entry.tap()
        app.buttons["growth.calendar"].tap()
        waitForGrowthButton(goal)
        XCTAssertTrue(goal.isSelected)
    }

    func testGrowthBadgePinPreviewAndMail() {
        let app = companionApp(seeded: true)
        openGrowth(app)
        app.buttons["growth.badges"].tap()
        XCTAssertTrue(app.buttons["badge.hello"].waitForExistence(timeout: 6))
        saveScreenshot(named: "growth-badges")
        app.buttons["badge.hello"].tap()
        XCTAssertTrue(app.buttons["growth.pin"].waitForExistence(timeout: 6))
        saveScreenshot(named: "badge-detail")
        app.buttons["growth.pin"].tap()
        XCTAssertTrue(app.buttons["从主页取下"].waitForExistence(timeout: 6))
        app.buttons["growth.preview"].tap()
        XCTAssertTrue(app.buttons["badge.share"].waitForExistence(timeout: 6))
        saveScreenshot(named: "growth-card")
        app.buttons["preview.close"].tap()
        app.buttons["badge.close"].tap()
        app.buttons["growth.back"].tap()
        app.buttons["growth.mail"].tap()
        let letter = app.buttons["mail.welcome0"]
        XCTAssertTrue(letter.waitForExistence(timeout: 6))
        letter.tap()
        XCTAssertTrue(app.buttons["mail.close"].waitForExistence(timeout: 6))
        saveScreenshot(named: "growth-letter")
        app.buttons["mail.close"].tap()
        XCTAssertFalse(letter.label.contains("未读"))
    }

    @MainActor
    func testGrowthWidgetRouteAndHero() {
        let app = companionApp()
        XCTAssertTrue(app.buttons["growth.hero"].waitForExistence(timeout: 8))
        app.buttons["growth.hero"].tap()
        XCTAssertTrue(app.buttons["growth.close"].waitForExistence(timeout: 6))
        app.buttons["growth.close"].tap()
        app.buttons["tab.settings"].tap()
        XCUIDevice.shared.system.open(URL(string: "numi://growth")!)
        XCTAssertTrue(app.buttons["growth.calendar"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["action.submitRecord"].exists)
    }

    func testGrowthBrowsePostcardsAndDecorateSeason() {
        let app = launchApp(seedProfile: "growth_postcards", theme: "warm", mode: "light",
                            arguments: ["-app.privacy.lockEnabled", "NO", "-app.privacy.hideAmounts", "NO",
                                        "-companion.enabled", "YES"])
        openGrowth(app)
        app.buttons["growth.memories"].tap()
        waitForGrowthButton(app.buttons["memory.next"])
        XCTAssertTrue(app.staticTexts["第一笔旅行支出"].exists)
        XCTAssertFalse(app.staticTexts["Private trip"].exists)
        saveScreenshot(named: "companion-travel")
        app.buttons["memory.next"].tap()
        XCTAssertTrue(app.staticTexts["故事的第一页"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["memory.next"].isEnabled)
        app.buttons["memory.previous"].tap()
        XCTAssertTrue(app.staticTexts["第一笔旅行支出"].waitForExistence(timeout: 5))
        app.buttons["memory.close"].tap()
        waitForGrowthButton(app.buttons["growth.decorate"])
        app.buttons["growth.decorate"].tap()
        let season = app.buttons["growth.decor.season"]
        waitForGrowthButton(season)
        season.tap()
        XCTAssertTrue(season.isSelected)
        XCTAssertTrue(app.buttons["growth.decor.medals"].isSelected)
        app.buttons["growth.back"].tap()
        waitForGrowthButton(app.buttons["growth.decorate"])
        saveScreenshot(named: "companion-season")
        let room = app.buttons["growth.room"]
        let message = app.staticTexts["growth.room.message"]
        let lamp = app.buttons["growth.room.lamp"]
        let initialLight = lamp.isSelected
        let greeting = message.label
        room.tap()
        XCTAssertTrue(message.label.contains("听见啦"))
        room.tap()
        XCTAssertTrue(message.label.contains("听见啦"))
        app.buttons["growth.room.chime"].tap()
        XCTAssertTrue(message.label.contains("风也来串门"))
        app.buttons["growth.room.plant"].tap()
        XCTAssertTrue(message.label.contains("小花"))
        lamp.tap()
        XCTAssertNotEqual(lamp.isSelected, initialLight)
        saveScreenshot(named: "companion-light")
        lamp.tap()
        XCTAssertEqual(lamp.isSelected, initialLight)
        let returned = NSPredicate(format: "label == %@", greeting)
        wait(for: [XCTNSPredicateExpectation(predicate: returned, object: message)], timeout: 6)
    }

    func testGrowthRoomDecorationsAndPostcards() {
        let app = companionApp(seeded: true)
        openGrowth(app)
        waitForGrowthButton(app.buttons["growth.decorate"])
        saveScreenshot(named: "companion-room")
        app.buttons["growth.memories"].tap()
        waitForGrowthButton(app.buttons["memory.close"])
        saveScreenshot(named: "companion-postcard")
        app.buttons["memory.close"].tap()
        waitForGrowthButton(app.buttons["growth.decorate"])
        app.buttons["growth.decorate"].tap()
        let cushion = app.buttons["growth.decor.cushion"]
        waitForGrowthButton(cushion)
        XCTAssertFalse(cushion.isSelected)
        cushion.tap()
        XCTAssertTrue(cushion.isSelected)
        app.buttons["growth.decor.oranges"].tap()
        XCTAssertTrue(app.buttons["growth.decor.oranges"].isSelected)
        saveScreenshot(named: "companion-shelf")
        app.buttons["growth.shelf.charm"].tap()
        app.buttons["growth.shelf.stamp"].tap()
        app.buttons["growth.shelf.room"].tap()
        waitForGrowthButton(cushion)
        app.buttons["growth.back"].tap()
        waitForGrowthButton(app.buttons["growth.challenges"])
        app.buttons["growth.challenges"].tap()
        waitForGrowthButton(app.buttons["challenge.open"])
        saveScreenshot(named: "companion-tasks")
        app.buttons["challenge.open"].tap()
        waitForGrowthButton(app.buttons["growth.annual"])
        app.buttons["growth.annual"].tap()
        app.buttons["growth.back"].tap()
        waitForGrowthButton(app.buttons["growth.challenges"])
        app.buttons["growth.challenges"].tap()
        waitForGrowthButton(app.buttons["challenges.close"])
        XCTAssertFalse(app.buttons["challenge.open"].exists)
        saveScreenshot(named: "companion-reviewed")
        app.buttons["challenges.close"].tap()
        waitForGrowthButton(app.buttons["growth.decorate"])
        app.buttons["growth.decorate"].tap()
        waitForGrowthButton(cushion)
        XCTAssertTrue(cushion.isSelected)
    }

    func testGrowthRoomInEnglishDarkMode() {
        let app = companionApp(language: "en", hidden: true, seeded: true)
        XCTAssertTrue(app.buttons["growth.inbox"].waitForExistence(timeout: 8))
        saveScreenshot(named: "home-b-dark")
        openGrowth(app)
        XCTAssertFalse(app.buttons["growth.memories"].exists)
        XCTAssertFalse(app.buttons["growth.challenges"].exists)
        saveScreenshot(named: "growth-dark")
        app.buttons["growth.garden"].tap()
        XCTAssertTrue(app.staticTexts["Show amounts to manage wishes"].waitForExistence(timeout: 5))
        app.buttons["growth.back"].tap()
        app.scrollViews["growth.scroll"].swipeUp()
        app.buttons["growth.collection"].tap()
        XCTAssertTrue(app.buttons["growth.room"].waitForExistence(timeout: 6))
        saveScreenshot(named: "growth-collection")
    }

    private func companionApp(language: String = "zh-Hans", hidden: Bool = false, seeded: Bool = false) -> XCUIApplication {
        launchApp(seedProfile: seeded ? "screenshot_showcase" : nil,
                  languageCode: language, theme: language == "en" ? "ocean" : "warm",
                  mode: language == "en" ? "dark" : "light",
                  arguments: ["-app.privacy.lockEnabled", "NO", "-app.privacy.hideAmounts", hidden ? "YES" : "NO",
                              "-companion.enabled", "YES"])
    }

    func testMomentSettingAndDisabledFeedback() {
        let app = launchApp()
        app.buttons["tab.settings"].tap()
        openAppearanceSettings(in: app)
        let toggle = app.switches["moment.enabled"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 6))
        if toggle.value as? String == "1" { toggle.tap() }
        XCTAssertEqual(toggle.value as? String, "0")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["tab.transactions"].tap()
        addFoodExpense(in: app)
        let saved = app.staticTexts["moment.saved"]
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        XCTAssertFalse(saved.label.contains("第一笔"))
        app.buttons["action.undoSave"].tap()
        app.buttons["tab.settings"].tap()
        openAppearanceSettings(in: app)
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "1")
    }

    func testMomentStampUndo() {
        let app = companionApp()
        addFoodExpense(in: app)
        let saved = app.staticTexts["moment.saved"]
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        XCTAssertTrue(saved.label.contains("第一笔"))
        saveScreenshot(named: "moment-stamp")
        app.buttons["action.undoSave"].tap()
        XCTAssertFalse(saved.exists)
        app.buttons["tab.insights"].tap()
        app.buttons["year.open"].tap()
        XCTAssertTrue(app.staticTexts["year.empty"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["year.share"].exists)
    }

    private func openLedgerOverview(language: String = "zh-Hans", hidden: Bool = false) -> XCUIApplication {
        let app = launchApp(seedProfile: "ledger_overview", languageCode: language, mode: language == "en" ? "dark" : "light",
                            arguments: ["-app.privacy.hideAmounts", hidden ? "YES" : "NO"])
        app.buttons["tab.insights"].tap()
        let link = app.buttons["overview.open"]
        XCTAssertTrue(link.waitForExistence(timeout: 8))
        link.tap()
        return app
    }

    func testLedgerOverviewSelectionAndCurrency() {
        let app = openLedgerOverview()
        let balance = app.staticTexts["overview.balance"]
        let assets = app.staticTexts["overview.assets"]
        XCTAssertTrue(balance.waitForExistence(timeout: 8))
        XCTAssertTrue(balance.label.contains("7,393.50"), balance.label)
        let initial = balance.label
        let shared = assets.label
        XCTAssertTrue(shared.contains("10,893.50"), shared)
        saveScreenshot(named: "books-default")
        let toggle = app.buttons.matching(identifier: "overview.select")
        toggle.element(boundBy: 1).tap()
        XCTAssertTrue(balance.label.contains("7,873.50"), balance.label)
        XCTAssertEqual(assets.label, shared)
        XCTAssertFalse(toggle.firstMatch.isEnabled)
        app.buttons["overview.reset"].tap()
        XCTAssertEqual(balance.label, initial)
        toggle.element(boundBy: 2).tap()
        XCTAssertTrue(app.staticTexts["overview.unavailable"].waitForExistence(timeout: 5))
        XCTAssertEqual(balance.label, "—")
        app.buttons.matching(identifier: "overview.book").element(boundBy: 2).tap()
        XCTAssertTrue(app.scrollViews["overview.records"].waitForExistence(timeout: 5))
        saveScreenshot(named: "books-missing")
        app.buttons["overview.currency"].tap()
        app.buttons["USD"].tap()
        let usd = NSPredicate(format: "label CONTAINS '12.00'")
        wait(for: [XCTNSPredicateExpectation(predicate: usd, object: balance)], timeout: 6)
        app.buttons["overview.back"].tap()
        toggle.firstMatch.tap()
        toggle.element(boundBy: 1).tap()
        wait(for: [XCTNSPredicateExpectation(predicate: usd, object: balance)], timeout: 6)
        XCTAssertFalse(app.staticTexts["overview.unavailable"].exists)
        saveScreenshot(named: "books-usd")
        app.buttons["overview.close"].tap()
        XCTAssertTrue(app.buttons["overview.open"].waitForExistence(timeout: 6))
        app.buttons["tab.transactions"].tap()
        XCTAssertTrue(app.staticTexts["summary.home.expense.value"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["summary.home.expense.value"].label.contains("126.50"))
    }

    func testLedgerOverviewDarkAndPrivate() {
        let app = openLedgerOverview(language: "en")
        XCTAssertTrue(app.staticTexts["overview.balance"].waitForExistence(timeout: 8))
        saveScreenshot(named: "books-dark")
        app.buttons.matching(identifier: "overview.book").firstMatch.tap()
        XCTAssertTrue(app.scrollViews["overview.records"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["overview.income"].label.contains("8,000.00"))
        saveScreenshot(named: "books-entries")
        app.terminate()
        uiTestStoreID = UUID().uuidString
        let hidden = openLedgerOverview(hidden: true)
        XCTAssertTrue(hidden.staticTexts["overview.private"].waitForExistence(timeout: 6))
        XCTAssertFalse(hidden.staticTexts["overview.balance"].exists)
        XCTAssertFalse(hidden.buttons.matching(identifier: "overview.book").firstMatch.exists)
        XCTAssertFalse(hidden.staticTexts["overview.assets"].exists)
    }

    private func openReview(language: String = "zh-Hans", hidden: Bool = false, seed: String = "financial_review") -> XCUIApplication {
        let app = launchApp(seedProfile: seed, languageCode: language, mode: language == "en" ? "dark" : "light",
                            arguments: ["-app.privacy.hideAmounts", hidden ? "YES" : "NO"])
        app.buttons["tab.settings"].tap()
        app.buttons["settings.debugProToggle"].tap()
        app.buttons["tab.insights"].tap()
        XCTAssertTrue(app.buttons["review.open"].waitForExistence(timeout: 6))
        saveScreenshot(named: "review-entry")
        app.buttons["review.open"].tap()
        return app
    }

    func testReviewDrillDown() {
        let app = openReview()
        let category = app.buttons["review.category"].firstMatch
        XCTAssertTrue(category.waitForExistence(timeout: 7))
        saveScreenshot(named: "review-changes")
        category.tap()
        XCTAssertTrue(app.scrollViews["review.records"].waitForExistence(timeout: 5))
        saveScreenshot(named: "review-receipts")
        app.buttons["review.back"].tap()
        let scroll = app.scrollViews["review.scroll"]
        let overlap = app.buttons["review.overlaps"]
        XCTAssertTrue(overlap.waitForExistence(timeout: 6))
        if !overlap.isHittable { scroll.swipeUp() }
        overlap.tap()
        scroll.swipeUp()
        XCTAssertTrue(app.staticTexts["Music"].firstMatch.waitForExistence(timeout: 5))
        saveScreenshot(named: "review-overlap")
        app.buttons["review.fixed"].tap()
        XCTAssertTrue(app.scrollViews["review.records"].waitForExistence(timeout: 5))
        app.buttons["review.back"].tap()
        app.buttons["review.close"].tap()
    }

    func testReviewHealthAndAssets() {
        for language in ["zh-Hans", "en"] {
            uiTestStoreID = UUID().uuidString
            let app = openReview(language: language)
            let metrics = app.buttons["review.tab.metrics"]
            XCTAssertTrue(metrics.waitForExistence(timeout: 6))
            metrics.tap()
            XCTAssertTrue(app.staticTexts["review.savings"].waitForExistence(timeout: 5))
            XCTAssertNotEqual(app.staticTexts["review.savings"].label, "—")
            XCTAssertNotEqual(app.staticTexts["review.value.coverage"].label, "—")
            saveScreenshot(named: "review-metrics-" + language)
            app.buttons["review.tab.assets"].tap()
            XCTAssertTrue(app.staticTexts["worth.value"].waitForExistence(timeout: 5))
            let original = app.staticTexts["worth.value"].label
            XCTAssertNotEqual(original, "—")
            saveScreenshot(named: "review-daily-" + language)
            app.buttons["worth.monthly"].tap()
            let plot = app.descendants(matching: .any)["worth.plot"]
            XCTAssertTrue(plot.waitForExistence(timeout: 5))
            plot.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5)).tap()
            XCTAssertNotEqual(app.staticTexts["worth.value"].label, original)
            saveScreenshot(named: "review-monthly-" + language)
            app.terminate()
        }
    }

    func testReviewFreeAccessKeepsYearbookAvailable() {
        let app = launchApp(seedProfile: "financial_review", arguments: ["-app.privacy.hideAmounts", "NO"])
        app.buttons["tab.insights"].tap()
        app.buttons["review.open"].tap()
        XCTAssertTrue(app.staticTexts["membership.details.title"].waitForExistence(timeout: 7))
        XCTAssertFalse(app.buttons["review.tab.metrics"].exists)
        app.buttons["membership.close"].tap()
        XCTAssertTrue(app.buttons["year.open"].waitForExistence(timeout: 6))
        app.buttons["year.open"].tap()
        XCTAssertTrue(app.staticTexts["year.net"].waitForExistence(timeout: 8))
    }

    func testReviewPrivacy() {
        let app = openReview(hidden: true)
        XCTAssertTrue(app.staticTexts["review.private"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["review.category"].firstMatch.exists)
        XCTAssertFalse(app.buttons["review.tab.assets"].exists)
        XCTAssertFalse(app.staticTexts["Music"].firstMatch.exists)
        saveScreenshot(named: "review-private")
    }

    func testReviewEmpty() {
        let app = openReview(seed: "empty")
        XCTAssertTrue(app.staticTexts["review.insufficient"].waitForExistence(timeout: 6))
        app.buttons["review.tab.metrics"].tap()
        XCTAssertTrue(app.staticTexts["review.savings"].waitForExistence(timeout: 6))
        XCTAssertEqual(app.staticTexts["review.savings"].label, "—")
        XCTAssertEqual(app.staticTexts["review.value.coverage"].label, "—")
    }

    func testMomentYearbook() {
        let app = companionApp(seeded: true)
        app.buttons["tab.insights"].tap()
        XCTAssertTrue(app.buttons["year.open"].waitForExistence(timeout: 8))
        app.buttons["year.open"].tap()
        let net = app.staticTexts["year.net"]
        XCTAssertTrue(net.waitForExistence(timeout: 10))
        XCTAssertEqual(net.label, "••••")
        let hide = app.descendants(matching: .any)["year.hide"]
        hide.tap()
        XCTAssertNotEqual(net.label, "••••")
        saveScreenshot(named: "moment-year")
        let share = app.buttons["year.share"]
        XCTAssertTrue(share.waitForExistence(timeout: 8))
        app.scrollViews["year.scroll"].swipeUp()
        XCTAssertTrue(share.isHittable)
        saveScreenshot(named: "moment-share")
    }

    func testMomentPrivateYearbook() {
        let app = companionApp(language: "en", hidden: true, seeded: true)
        app.buttons["tab.insights"].tap()
        app.buttons["year.open"].tap()
        let net = app.staticTexts["year.net"]
        XCTAssertTrue(net.waitForExistence(timeout: 10))
        XCTAssertEqual(net.label, "••••")
        XCTAssertFalse(app.descendants(matching: .any)["year.hide"].isEnabled)
        saveScreenshot(named: "moment-private")
    }

    func testInstallmentKeepsDisplayedAccountAndRejectsInvalidFees() {
        let app = launchApp(arguments: ["-app.privacy.hideAmounts", "NO", "-app.subscription.requiresConfirmation", "YES"])
        app.buttons["tab.settings"].tap()
        openDataManagement(in: app)
        app.buttons["settings.accounts"].tap()
        app.staticTexts["现金"].firstMatch.press(forDuration: 0.8)
        app.buttons["action.visibilityAccount"].tap()
        XCTAssertTrue(app.staticTexts["已隐藏"].waitForExistence(timeout: 5))
        saveScreenshot(named: "hidden-cash")
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["tab.plans"].tap()
        let button = app.buttons["action.addInstallment.empty"]
        let scroll = app.scrollViews["scroll.plansHome"]
        for _ in 0..<4 {
            if button.isHittable && button.frame.maxY < app.frame.maxY - 100 { break }
            scroll.swipeUp()
        }
        button.tap()
        let name = app.textFields["input.installmentName"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["picker.installmentAccount"].value as? String, "银行卡")
        saveScreenshot(named: "installment-form")
        name.tap()
        name.typeText("Travel")
        let total = app.textFields["input.installmentTotal"]
        total.tap()
        total.typeText("1200")
        let fee = app.textFields["input.installmentFee"]
        if !fee.isHittable { app.swipeUp() }
        fee.tap()
        fee.clearText()
        fee.typeText("3.456")
        let save = app.buttons["action.saveInstallment"]
        XCTAssertFalse(save.isEnabled)
        XCTAssertTrue(app.staticTexts["payment.error"].exists)
        saveScreenshot(named: "invalid-fee")
        fee.typeText(XCUIKeyboardKey.delete.rawValue)
        XCTAssertTrue(save.isEnabled)
        XCTAssertTrue(app.staticTexts["payment.repayment"].label.contains("1,241.40"))
        save.tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'plans.installment.'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        if !row.isHittable || row.frame.maxY > app.frame.maxY - 100 { scroll.swipeUp() }
        XCTAssertTrue(row.label.contains("银行卡"))
        saveScreenshot(named: "hidden-after")
        row.tap()
        let more = app.buttons["installment.period.0.more"]
        XCTAssertTrue(more.waitForExistence(timeout: 6))
        saveScreenshot(named: "installment-detail")
        if !more.isHittable { app.scrollViews["scroll.installmentDetail"].swipeUp() }
        let record = app.buttons["installment.period.0.record"]
        record.tap()
        XCTAssertTrue(app.buttons["payment.confirm"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '银行卡' AND label CONTAINS '103.45'")).firstMatch.exists)
        saveScreenshot(named: "payment")
        app.buttons["payment.close"].tap()
        more.tap()
        app.buttons["调整到期日"].firstMatch.tap()
        XCTAssertTrue(app.buttons["adjust.confirm"].waitForExistence(timeout: 5))
        saveScreenshot(named: "adjust")
        app.buttons["adjust.close"].tap()
        app.buttons["编辑"].firstMatch.tap()
        XCTAssertTrue(fee.waitForExistence(timeout: 5))
        XCTAssertEqual(fee.value as? String, "3.45")
        saveScreenshot(named: "saved-fee")
        app.buttons["取消"].firstMatch.tap()
        let add = app.buttons["action.addSubscription.empty"]
        for _ in 0..<3 where !add.isHittable { scroll.swipeDown() }
        add.tap()
        let subscriptionName = app.textFields["input.subscriptionName"]
        XCTAssertTrue(subscriptionName.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["picker.subscriptionAccount"].value as? String, "银行卡")
        subscriptionName.tap()
        subscriptionName.typeText("Music")
        let amount = app.textFields["input.subscriptionAmount"]
        amount.tap()
        amount.typeText("0")
        let addSubscription = app.buttons["action.saveSubscription"]
        XCTAssertFalse(addSubscription.isEnabled)
        amount.clearText()
        amount.typeText("38")
        XCTAssertTrue(addSubscription.isEnabled)
        addSubscription.tap()
        let music = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'plans.subscription.'")).firstMatch
        XCTAssertTrue(music.waitForExistence(timeout: 5))
        XCTAssertTrue(music.label.contains("银行卡"))
    }

    func testCSVMappingPreservesSourceHeaders() {
        let app = statementApp(csv: "when,what,value,remark\n2026-12-15,expense,18.50,test")
        let type = app.buttons["csv.map.what"]
        XCTAssertTrue(type.waitForExistence(timeout: 5))
        XCTAssertEqual(type.label, "what")
        XCTAssertFalse(app.staticTexts["Invalid type"].exists)
        saveScreenshot(named: "csv")
        type.tap()
        app.buttons["类型"].firstMatch.tap()
        XCTAssertEqual(type.value as? String, "类型")
        let amount = app.buttons["csv.map.value"]
        amount.tap()
        app.buttons["金额"].firstMatch.tap()
        XCTAssertEqual(amount.label, "value")
        XCTAssertEqual(amount.value as? String, "金额")
        saveScreenshot(named: "csv-mapped")
    }

    func testMomentWish() {
        let app = companionApp()
        func openPlans() {
            app.buttons["tab.plans"].tap()
            let scroll = app.scrollViews["scroll.plansHome"]
            XCTAssertTrue(scroll.waitForExistence(timeout: 10))
            for _ in 0..<5 where !app.buttons["wish.add"].isHittable { scroll.swipeUp() }
        }
        openPlans()
        app.buttons["wish.add"].tap()
        app.buttons["logo.open"].tap()
        app.buttons["logo.brand.tencent-video"].tap()
        app.buttons["logo.apply"].tap()
        let name = app.textFields["wish.name"]
        name.tap()
        name.typeText("VIP")
        let price = app.textFields["wish.price"]
        price.tap()
        price.typeText("120")
        saveScreenshot(named: "wish-price")
        app.buttons["wish.save"].tap()
        let field = app.textFields["wish.change"]
        func change(_ value: String, _ button: String) {
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.tap()
            field.typeText(value)
            app.buttons[button].tap()
        }
        change("90", "wish.in")
        change("20", "wish.out")
        saveScreenshot(named: "moment-saving")
        change("50", "wish.in")
        XCTAssertTrue(app.buttons["wish.buy"].waitForExistence(timeout: 6))
        saveScreenshot(named: "moment-funded")
        app.buttons["wish.buy"].tap()
        app.buttons["wish.confirm"].tap()
        XCTAssertTrue(app.staticTexts["已记为支出"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["wish.buy"].exists)
        app.terminate()
        app.launch()
        openPlans()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'wish.row.'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.staticTexts["已记为支出"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["wish.buy"].exists)
    }

    private func newLogoPlan(installment: Bool = false) -> XCUIApplication {
        let app = launchApp(languageCode: installment ? "en" : "zh-Hans",
                            theme: installment ? "ocean" : "warm", mode: installment ? "dark" : "light",
                            arguments: ["-app.subscription.requiresConfirmation", "YES", "-app.privacy.lockEnabled", "NO",
                                        "-app.privacy.hideAmounts", "NO"])
        app.buttons["tab.plans"].tap()
        let scroll = app.scrollViews["scroll.plansHome"]
        let add = app.buttons[installment ? "action.addInstallment.empty" : "action.addSubscription.empty"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 12))
        for _ in 0..<3 where !add.isHittable { scroll.swipeUp() }
        add.tap()
        let field = app.buttons["logo.open"]
        XCTAssertTrue(field.waitForExistence(timeout: 12))
        field.tap()
        XCTAssertTrue(app.textFields["logo.search"].waitForExistence(timeout: 12))
        return app
    }

    func testFinancialCalendarSubscriptionDarkEnglish() {
        let app = launchApp(languageCode: "en", theme: "ocean", mode: "dark",
                            arguments: ["-app.subscription.requiresConfirmation", "YES", "-app.privacy.hideAmounts", "YES"])
        _ = createMusicSubscription(in: app)
        let open = app.buttons["flow.open"]
        for _ in 0..<4 where !open.isHittable { app.scrollViews["scroll.plansHome"].swipeDown() }
        open.tap()
        let row = app.buttons["flow.entry.flow.wait"]
        XCTAssertTrue(row.waitForExistence(timeout: 7))
        XCTAssertTrue(row.label.contains("Music"), row.label)
        XCTAssertFalse(row.label.contains("38.00"))
        saveScreenshot(named: "flow-dark")
        row.tap()
        XCTAssertTrue(app.scrollViews["scroll.subscriptionDetail"].waitForExistence(timeout: 7))
        XCTAssertTrue(app.buttons["plan.confirmDue"].exists)
    }

    func testMerchantRuleFromExpense() {
        let app = launchApp(arguments: ["-app.privacy.hideAmounts", "NO"])
        addExpense(in: app, categoryName: "餐饮", amountDigits: ["1","2"], note: "Starbucks")
        let saved = recordElement("餐饮", in: app)
        XCTAssertTrue(saved.waitForExistence(timeout: 6))
        saved.tap()
        let entry = app.buttons["merchant.open"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        if !entry.isHittable { app.scrollViews["page.recordDetail"].swipeUp() }
        entry.tap()
        let edit = app.buttons["merchant.edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 6))
        edit.tap()
        let alias = app.textFields["merchant.alias"]
        XCTAssertTrue(alias.waitForExistence(timeout: 6))
        alias.tap()
        alias.typeText("Coffee Shop")
        app.buttons["merchant.mapping"].tap()
        app.buttons["餐饮"].firstMatch.tap()
        saveScreenshot(named: "merchant-edit")
        app.buttons["merchant.save"].tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 6))
        let total = app.buttons["merchant.total"].firstMatch
        XCTAssertTrue(total.waitForExistence(timeout: 6))
        XCTAssertTrue(total.label.contains("12.00"), total.label)
        saveScreenshot(named: "merchant-rank")
        total.tap()
        XCTAssertTrue(app.staticTexts["累计净消费"].waitForExistence(timeout: 6))
        saveScreenshot(named: "merchant-detail")
    }

    func testFinancialCalendarManualPayday() {
        let app = launchApp(arguments: ["-app.privacy.lockEnabled", "NO", "-app.privacy.hideAmounts", "NO"])
        app.buttons["tab.plans"].tap()
        let open = app.buttons["flow.open"]
        XCTAssertTrue(open.waitForExistence(timeout: 7))
        open.tap()
        let add = app.buttons["flow.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 6))
        add.tap()
        let name = app.textFields["flow.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 6))
        name.tap()
        name.typeText("Payday")
        let amount = app.textFields["flow.price"]
        amount.tap()
        amount.typeText("1200")
        saveScreenshot(named: "flow-add")
        app.buttons["flow.save"].tap()
        let list = app.buttons["flow.list.true"]
        XCTAssertTrue(list.waitForExistence(timeout: 6))
        let wait = app.buttons["flow.entry.flow.wait"]
        XCTAssertTrue(wait.waitForExistence(timeout: 6))
        saveScreenshot(named: "flow-month")
        list.tap()
        app.buttons["flow.balance"].tap()
        saveScreenshot(named: "flow-list")
        if !wait.isHittable { app.scrollViews["flow.scroll"].swipeUp() }
        wait.tap()
        XCTAssertTrue(app.buttons["flow.confirm"].waitForExistence(timeout: 5))
        app.buttons["flow.confirm"].tap()
        let paid = app.buttons["flow.entry.flow.done"]
        XCTAssertTrue(paid.waitForExistence(timeout: 6))
        XCTAssertTrue(paid.label.contains("Payday"), paid.label)
        XCTAssertFalse(wait.exists)
        saveScreenshot(named: "flow-paid")
        paid.tap()
        XCTAssertTrue(app.buttons["action.closeRecordDetail"].waitForExistence(timeout: 6))
    }

    func testRenewalCenterAndOneTimePrice() {
        let app = newLogoPlan()
        app.buttons["logo.brand.tencent-video"].tap()
        app.buttons["logo.apply"].tap()
        let name = app.textFields["input.subscriptionName"]
        XCTAssertTrue(name.waitForExistence(timeout: 6))
        name.tap()
        name.typeText("Video")
        let price = app.textFields["input.subscriptionAmount"]
        price.tap()
        price.typeText("30")
        let expand = app.buttons["renew.expand"]
        for _ in 0..<3 where !expand.isHittable { app.swipeUp() }
        expand.tap()
        let once = app.textFields["renew.once"]
        for _ in 0..<3 where !once.isHittable { app.swipeUp() }
        once.tap()
        once.typeText("8")
        app.buttons["renew.mode"].tap()
        app.buttons["手动续费"].firstMatch.tap()
        saveScreenshot(named: "renew-form")
        app.buttons["action.saveSubscription"].tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'plans.subscription.'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 6))
        XCTAssertTrue(row.label.contains("8.00"), row.label)
        let scroll = app.scrollViews["scroll.plansHome"]
        let center = app.buttons["renew.center"]
        for _ in 0..<4 where !center.isHittable { scroll.swipeUp() }
        center.tap()
        let year = app.descendants(matching: .any)["renew.year"].firstMatch
        XCTAssertTrue(year.waitForExistence(timeout: 6))
        XCTAssertTrue(year.label.contains("338.00"), year.label)
        saveScreenshot(named: "renew-summary")
        app.buttons["renew.filter"].tap()
        app.buttons["已暂停"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["没有符合此状态的订阅"].waitForExistence(timeout: 5))
        XCTAssertFalse(row.exists)
    }

    func testPlanBillingOverrideAndLinkedHistory() {
        let app = newLogoPlan()
        app.buttons["logo.brand.tencent-video"].tap()
        app.buttons["logo.apply"].tap()
        let category = app.buttons["picker.subscriptionCategory"]
        XCTAssertTrue(category.waitForExistence(timeout: 8))
        XCTAssertEqual(category.value as? String, "推荐 · 娱乐")
        category.tap()
        app.buttons["餐饮"].firstMatch.tap()
        let mode = app.buttons["picker.billingMode"]
        XCTAssertEqual(mode.value as? String, "跟随设置 · 逐次确认")
        mode.tap()
        app.buttons["自动记账"].firstMatch.tap()
        XCTAssertEqual(mode.value as? String, "自动记账")
        saveScreenshot(named: "billing-form")
        let name = app.textFields["input.subscriptionName"]
        name.tap()
        name.typeText("Video")
        let amount = app.textFields["input.subscriptionAmount"]
        amount.tap()
        amount.typeText("38")
        app.buttons["action.saveSubscription"].tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'plans.subscription.'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 8))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.scrollViews["scroll.transactionsHome"].waitForExistence(timeout: 8))
        app.buttons["tab.plans"].tap()
        let scroll = app.scrollViews["scroll.plansHome"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 8))
        for _ in 0..<3 where !row.isHittable { scroll.swipeUp() }
        row.tap()
        let charges = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'plan.charge.'"))
        let charge = charges.firstMatch
        XCTAssertTrue(charge.waitForExistence(timeout: 8))
        XCTAssertEqual(charges.count, 1)
        XCTAssertTrue(charge.label.contains("38.00"), charge.label)
        XCTAssertTrue(app.staticTexts["餐饮"].exists)
        saveScreenshot(named: "billing-detail")
        charge.tap()
        let link = app.buttons["record.plan"]
        XCTAssertTrue(link.waitForExistence(timeout: 6))
        XCTAssertTrue(link.label.contains("Video"))
        saveScreenshot(named: "billing-entry")
        link.tap()
        XCTAssertTrue(app.staticTexts["扣费记录"].waitForExistence(timeout: 6))
        saveScreenshot(named: "billing-linked")
    }

    func testPlanManualBillingOnlyAdvancesOnce() {
        let app = launchApp(arguments: ["-app.subscription.requiresConfirmation", "YES"])
        let row = createMusicSubscription(in: app)
        row.tap()
        let confirm = app.buttons["plan.confirmDue"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        let charges = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'plan.charge.'"))
        XCTAssertTrue(charges.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(charges.count, 1)
        XCTAssertFalse(confirm.exists)
    }

    func testPlanLogoSubscription() {
        let app = newLogoPlan()
        app.buttons["logo.brand.tencent-video"].tap()
        XCTAssertEqual(app.staticTexts["logo.preview"].label, "腾讯视频")
        saveScreenshot(named: "logo-video")
        app.buttons["logo.category.music"].tap()
        app.buttons["logo.brand.qq-music"].tap()
        XCTAssertEqual(app.staticTexts["logo.preview"].label, "QQ音乐")
        saveScreenshot(named: "logo-library")
        app.buttons["logo.apply"].tap()
        let field = app.buttons["logo.open"]
        XCTAssertEqual(field.value as? String, "QQ音乐")
        let name = app.textFields["input.subscriptionName"]
        name.tap()
        name.typeText("QQ Music")
        let amount = app.textFields["input.subscriptionAmount"]
        amount.tap()
        amount.typeText("38")
        app.buttons["action.saveSubscription"].tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'plans.subscription.'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 12))
        app.terminate()
        app.launch()
        app.buttons["tab.plans"].tap()
        let scroll = app.scrollViews["scroll.plansHome"]
        XCTAssertTrue(row.waitForExistence(timeout: 6))
        for _ in 0..<3 where !row.isHittable { scroll.swipeUp() }
        saveScreenshot(named: "logo-list")
        row.tap()
        XCTAssertTrue(app.buttons["action.editSubscription"].waitForExistence(timeout: 12))
        app.buttons["action.editSubscription"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 12))
        XCTAssertEqual(field.value as? String, "QQ音乐")
        field.tap()
        XCTAssertTrue(app.buttons["logo.brand.qq-music"].isSelected)
        app.buttons["logo.remove"].tap()
        app.buttons["logo.cancel"].tap()
        XCTAssertEqual(field.value as? String, "QQ音乐")
        field.tap()
        app.buttons["logo.remove"].tap()
        app.buttons["logo.apply"].tap()
        XCTAssertEqual(field.value as? String, "默认图标")
        app.buttons["action.saveSubscription"].tap()
    }

    func testPlanLogoInstallment() {
        let app = newLogoPlan(installment: true)
        let apple = app.buttons["logo.brand.apple-light"]
        XCTAssertTrue(apple.waitForExistence(timeout: 12))
        apple.tap()
        saveScreenshot(named: "logo-dark")
        let search = app.textFields["logo.search"]
        search.tap()
        search.typeText("Tap Tap")
        app.buttons["logo.brand.taptap"].tap()
        XCTAssertEqual(app.staticTexts["logo.preview"].label, "TapTap")
        app.buttons["logo.apply"].tap()
        XCTAssertEqual(app.buttons["logo.open"].value as? String, "TapTap")
        let name = app.textFields["input.installmentName"]
        name.tap()
        name.typeText("TapTap")
        let amount = app.textFields["input.installmentTotal"]
        amount.tap()
        amount.typeText("180")
        app.buttons["action.saveInstallment"].tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'plans.installment.'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 6))
        let scroll = app.scrollViews["scroll.plansHome"]
        for _ in 0..<3 where !row.isHittable { scroll.swipeUp() }
        row.tap()
        XCTAssertTrue(app.scrollViews["scroll.installmentDetail"].waitForExistence(timeout: 12))
        app.buttons["Edit"].firstMatch.tap()
        XCTAssertTrue(app.buttons["logo.open"].waitForExistence(timeout: 12))
        XCTAssertEqual(app.buttons["logo.open"].value as? String, "TapTap")
    }

    func testPlanLogoInvalidLink() {
        let app = newLogoPlan()
        app.buttons["logo.brand.iqiyi"].tap()
        app.buttons["logo.link"].tap()
        let url = app.textFields["logo.url"]
        XCTAssertTrue(url.waitForExistence(timeout: 12))
        url.tap()
        url.typeText("http://example.com")
        app.buttons["logo.extract"].tap()
        XCTAssertTrue(app.staticTexts["logo.error"].waitForExistence(timeout: 12))
        XCTAssertEqual(app.staticTexts["logo.preview"].label, "爱奇艺")
        saveScreenshot(named: "logo-link")
        app.buttons["logo.cancel"].tap()
        XCTAssertEqual(app.buttons["logo.open"].value as? String, "默认图标")
    }

    func testPlanLogoGamesAndStreaming() {
        let app = newLogoPlan()
        app.buttons["logo.category.games"].tap()
        let game = app.buttons["logo.brand.taptap"]
        XCTAssertTrue(game.waitForExistence(timeout: 5))
        game.tap()
        XCTAssertEqual(app.staticTexts["logo.preview"].label, "TapTap")
        saveScreenshot(named: "logo-games")
        app.buttons["logo.category.live"].tap()
        app.buttons["logo.brand.huya"].tap()
        XCTAssertEqual(app.staticTexts["logo.preview"].label, "虎牙直播")
        saveScreenshot(named: "logo-stream")
        app.buttons["logo.apply"].tap()
        XCTAssertEqual(app.buttons["logo.open"].value as? String, "虎牙直播")
    }

    func testPlanLogoSystemFile() throws {
        guard let folder = ProcessInfo.processInfo.environment["NUMI_PICKER_FIXTURES"],
              folder.hasPrefix("NumiQA-") else { throw XCTSkip("Requires a simulator Files fixture") }
        let app = newLogoPlan()
        app.buttons["logo.files"].tap()
        let tabs = app.tabBars["DOC.browsingModeTabBar"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 15))
        let browse = tabs.buttons.element(boundBy: 2)
        if !browse.isSelected { browse.tap() }
        func item(_ name: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        }
        let local = app.cells.matching(NSPredicate(format: "identifier BEGINSWITH 'DOC.sidebar.item.' AND label CONTAINS 'iPhone'")).firstMatch
        let directory = item(folder)
        if !directory.exists && !local.exists { browse.tap() }
        if local.waitForExistence(timeout: 1) { local.tap() }
        XCTAssertTrue(directory.waitForExistence(timeout: 12))
        directory.tap()
        let target = item("NumiLogo")
        XCTAssertTrue(target.waitForExistence(timeout: 12))
        target.tap()
        XCTAssertTrue(app.buttons["logo.remove"].waitForExistence(timeout: 8))
        app.buttons["logo.apply"].tap()
        XCTAssertEqual(app.buttons["logo.open"].value as? String, "自定义图片")
        XCTAssertFalse(app.buttons["logo.apply"].exists)
        saveScreenshot(named: "logo-form")
    }

    func testPlanLogoWebsite() throws {
        guard ProcessInfo.processInfo.environment["NUMI_LOGO_LIVE"] == "1" else {
            throw XCTSkip("Requires a live HTTPS connection")
        }
        let app = newLogoPlan()
        app.buttons["logo.link"].tap()
        let url = app.textFields["logo.url"]
        url.tap()
        url.typeText("www.apple.com")
        app.buttons["logo.extract"].tap()
        XCTAssertTrue(app.buttons["logo.remove"].waitForExistence(timeout: 30))
        XCTAssertEqual(app.staticTexts["logo.preview"].label, "自定义图片")
        saveScreenshot(named: "logo-web")
    }

    func testReceiptShareExtension() throws {
        guard ProcessInfo.processInfo.environment["NUMI_RECEIPT_PHOTOS"] == "1" else {
            throw XCTSkip("Requires dedicated simulator Photos with the Garden Cafe receipt last")
        }
        let app = launchApp(arguments: ["-app.privacy.lockEnabled", "NO"])
        XCTAssertTrue(app.scrollViews["scroll.transactionsHome"].waitForExistence(timeout: 8))
        let photos = XCUIApplication(bundleIdentifier: "com.apple.mobileslideshow")
        photos.launch()
        if photos.buttons["Select"].waitForExistence(timeout: 4) {
            photos.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        }
        let share = photos.buttons.matching(NSPredicate(format: "label IN %@", ["分享", "共享", "Share"])).firstMatch
        guard share.waitForExistence(timeout: 5) else { saveScreenshot(named: "photos-library"); XCTFail("Share unavailable"); return }
        share.tap()
        let numi = photos.descendants(matching: .any).matching(NSPredicate(format: "label == '糯米 · Numi' OR label == 'Numi'")).firstMatch
        if !numi.waitForExistence(timeout: 4) {
            photos.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.54))
                .press(forDuration: 0.15, thenDragTo: photos.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.54)))
        }
        XCTAssertTrue(numi.waitForExistence(timeout: 3))
        saveScreenshot(named: "photos-share")
        guard numi.exists else { return }
        numi.tap()
        let finish = photos.buttons.matching(NSPredicate(format: "label IN %@", ["完成", "Done"])).firstMatch
        XCTAssertTrue(finish.waitForExistence(timeout: 20))
        saveScreenshot(named: "photos-finish")
        finish.tap()
        app.activate()
        XCTAssertTrue(app.textFields["scan.amount"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.textFields["scan.amount"].value as? String, "18.50")
        saveScreenshot(named: "photos-review")
        app.buttons["scan.cancel"].tap()
        XCTAssertTrue(app.scrollViews["scroll.transactionsHome"].waitForExistence(timeout: 6))
    }

    func testReceiptFromSystemPhotos() throws {
        guard ProcessInfo.processInfo.environment["NUMI_RECEIPT_PHOTOS"] == "1" else {
            throw XCTSkip("Requires the Garden Cafe receipt as the most recent simulator photo")
        }
        let app = launchApp(arguments: ["-app.privacy.lockEnabled", "NO", "-app.privacy.hideAmounts", "NO"])
        func scan() {
            tapAddRecord(in: app)
            openEntryModes(in: app)
            XCTAssertTrue(app.buttons["scan.photo"].waitForExistence(timeout: 6))
            app.buttons["scan.photo"].tap()
            let grid = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", ["Albums", "相簿", "アルバム"])).firstMatch
            XCTAssertTrue(grid.waitForExistence(timeout: 30))
            saveScreenshot(named: "receipt-photos")
            let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo,' OR label BEGINSWITH '照片' OR label BEGINSWITH '写真'")).firstMatch
            if photo.waitForExistence(timeout: 3) { photo.tap() }
            else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.16, dy: 0.39)).tap() }
            let price = app.textFields["scan.amount"]
            XCTAssertTrue(price.waitForExistence(timeout: 25))
            XCTAssertEqual(price.value as? String, "18.50")
            XCTAssertEqual(app.textFields["scan.merchant"].value as? String, "Garden Cafe")
        }
        scan()
        XCTAssertFalse(app.staticTexts["scan.warning"].exists)
        saveScreenshot(named: "receipt-draft")
        app.buttons["scan.cloud"].tap()
        XCTAssertTrue(app.buttons["prompt.confirm"].waitForExistence(timeout: 4))
        app.buttons["取消"].firstMatch.tap()
        app.buttons["scan.save"].tap()
        XCTAssertTrue(app.scrollViews["scroll.transactionsHome"].waitForExistence(timeout: 7))
        saveScreenshot(named: "receipt-saved")
        let saved = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Garden Cafe'")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 6))
        scan()
        XCTAssertTrue(app.staticTexts["scan.warning"].waitForExistence(timeout: 5))
        app.buttons["scan.save"].tap()
        XCTAssertTrue(app.buttons["prompt.confirm"].waitForExistence(timeout: 4))
        saveScreenshot(named: "receipt-duplicate")
    }

    func testPlanLogoSystemPhoto() throws {
        guard ProcessInfo.processInfo.environment["NUMI_LOGO_SAMPLE_PHOTOS"] == "1" else {
            throw XCTSkip("Requires a simulator with the default sample library")
        }
        let app = newLogoPlan()
        app.buttons["logo.photos"].tap()
        // The form under the system picker is also a collection view.
        let grid = app.descendants(matching: .any).matching(NSPredicate(
            format: "label IN %@", ["Albums", "相簿", "アルバム"]
        )).firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout: 45))
        let sample = app.images.matching(NSPredicate(
            format: "label BEGINSWITH 'Photo,' OR label BEGINSWITH '照片' OR label BEGINSWITH '写真'"
        )).firstMatch
        if sample.waitForExistence(timeout: 4) {
            sample.tap()
        } else {
            // Some iOS 17 simulators expose the sample grid without individual labels.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.16, dy: 0.39)).tap()
        }
        XCTAssertTrue(app.buttons["logo.remove"].waitForExistence(timeout: 12))
        XCTAssertEqual(app.staticTexts["logo.preview"].label, "自定义图片")
        saveScreenshot(named: "logo-photo")
    }

    private func createMusicSubscription(in app: XCUIApplication) -> XCUIElement {
        app.buttons["tab.plans"].tap()
        let scroll = app.scrollViews["scroll.plansHome"]
        let add = app.buttons["action.addSubscription.empty"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        for _ in 0..<3 where !add.isHittable { scroll.swipeUp() }
        add.tap()
        let name = app.textFields["input.subscriptionName"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Music")
        let amount = app.textFields["input.subscriptionAmount"]
        amount.tap()
        amount.typeText("38")
        app.buttons["action.saveSubscription"].tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'plans.subscription.'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        if !row.isHittable { scroll.swipeUp() }
        return row
    }

    private func reminderApp(_ target: Int? = nil, locked: Bool = false, english: Bool = false,
                             onResume: Bool = false, backup: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["NUMI_UI_TEST_STORE_ID"] = uiTestStoreID
        app.launchEnvironment["NUMI_UI_TEST_APP_LANGUAGE"] = english ? "en" : "zh-Hans"
        app.launchEnvironment["NUMI_UI_TEST_MODE"] = english ? "dark" : "light"
        app.launchEnvironment["NUMI_UI_TEST_THEME"] = english ? "ocean" : "warm"
        app.launchEnvironment["NUMI_UI_TEST_PLAN_FIXTURE"] = "1"
        let key = onResume ? "NUMI_UI_TEST_RESUME_PLAN_TAP" : "NUMI_UI_TEST_PLAN_TAP"
        if backup {
            app.launchEnvironment[key] = "backup-reminder"
        } else if let target {
            let prefix = target == 4 ? "installment" : "subscription"
            app.launchEnvironment[key] = "\(prefix)-reminder-17000000-0000-4000-8000-00000000000\(target)"
        }
        app.launchArguments = ["-app.subscription.requiresConfirmation", "YES", "-app.privacy.hideAmounts", "NO",
                               "-app.privacy.lockEnabled", locked ? "YES" : "NO", "-app.privacy.autoBlur", "NO",
                               "-app.privacy.lockMethod", "passcode", "-app.privacy.passcode", "456123"]
        app.launch()
        return app
    }

    func testBackupTapColdLaunchWaitsForUnlockAndReturnsHome() {
        let app = reminderApp(locked: true, backup: true)
        let page = app.scrollViews["scroll.backupManagement"]
        XCTAssertTrue(app.staticTexts["应用已锁定"].waitForExistence(timeout: 6))
        XCTAssertFalse(page.exists)
        app.buttons["密码解锁"].tap()
        for digit in "456123" { app.buttons[String(digit)].tap() }
        XCTAssertTrue(page.waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["backup.manual.create"].isEnabled)
        XCTAssertFalse(app.buttons["reminder.resume"].exists)
        saveScreenshot(named: "backup-route-unlocked")
        app.buttons["backup.route.close"].tap()
        XCTAssertTrue(app.scrollViews["scroll.transactionsHome"].waitForExistence(timeout: 5))
        XCTAssertFalse(page.exists)
        XCTAssertFalse(app.scrollViews["scroll.plansHome"].exists)
    }

    func testBackupTapWhileEditingKeepsDraftUntilExplicitResume() {
        let app = reminderApp(onResume: true, backup: true)
        app.buttons["tab.plans"].tap()
        let row = app.buttons["plans.subscription.17000000-0000-4000-8000-000000000001"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        if !row.isHittable { app.scrollViews["scroll.plansHome"].swipeUp() }
        row.tap()
        app.buttons["action.editSubscription"].tap()
        let note = app.textFields["input.subscriptionNote"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        note.tap()
        note.typeText("Draft")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertEqual(note.value as? String, "Draft")
        let page = app.scrollViews["scroll.backupManagement"]
        XCTAssertFalse(page.exists)
        app.buttons["action.cancelSubscription"].tap()
        let resume = app.buttons["reminder.resume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        XCTAssertTrue(resume.label.contains("备份"))
        let plans = app.scrollViews["scroll.plansHome"]
        XCTAssertTrue(plans.exists)
        saveScreenshot(named: "backup-route-resume")
        resume.tap()
        XCTAssertTrue(page.waitForExistence(timeout: 5))
        app.buttons["backup.route.close"].tap()
        XCTAssertTrue(plans.waitForExistence(timeout: 5))
        XCTAssertTrue(row.isHittable)
        XCTAssertFalse(resume.exists)
    }

    func testPlanTapColdLaunchOpensExactSubscriptionAfterUnlock() {
        let app = reminderApp(2, locked: true)
        XCTAssertTrue(app.staticTexts["应用已锁定"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.staticTexts["Studio"].exists)
        XCTAssertFalse(app.scrollViews["scroll.subscriptionDetail"].exists)
        app.buttons["密码解锁"].tap()
        for digit in "456123" { app.buttons[String(digit)].tap() }
        XCTAssertTrue(app.scrollViews["scroll.subscriptionDetail"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["Studio"].exists)
        XCTAssertFalse(app.staticTexts["Music"].exists)
        XCTAssertFalse(app.buttons["action.undoSave"].exists)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.scrollViews["scroll.plansHome"].waitForExistence(timeout: 5))
    }

    func testInstallmentOpensPaymentAndShowsSourcePeriod() {
        let app = reminderApp(4)
        let detail = app.scrollViews["scroll.installmentDetail"]
        XCTAssertTrue(detail.waitForExistence(timeout: 8))
        let record = app.buttons["installment.period.0.record"]
        if !record.isHittable { detail.swipeUp() }
        record.tap()
        let confirm = app.buttons["payment.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        let open = app.buttons["installment.period.0.entry"]
        XCTAssertTrue(open.waitForExistence(timeout: 6))
        if !open.isHittable { detail.swipeUp() }
        open.tap()
        let link = app.buttons["record.plan"]
        XCTAssertTrue(link.waitForExistence(timeout: 6))
        XCTAssertTrue(link.label.contains("第 1 期"), link.label)
        saveScreenshot(named: "installment-linked")
    }

    func testInstallmentCannotRemoveAnAlreadyPaidPeriod() {
        let app = reminderApp(4)
        let detail = app.scrollViews["scroll.installmentDetail"]
        XCTAssertTrue(detail.waitForExistence(timeout: 6))
        let more = app.buttons["installment.period.1.more"]
        for _ in 0..<3 where !more.isHittable || more.frame.maxY > app.frame.height - 80 { detail.swipeUp() }
        more.tap()
        app.buttons["仅标为已还，不记账"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["1/3 期"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["installment.period.1.record"].exists)
        app.buttons["编辑"].firstMatch.tap()
        let periods = app.textFields["input.installmentPeriods"]
        XCTAssertTrue(periods.waitForExistence(timeout: 5))
        periods.tap()
        periods.clearText()
        periods.typeText("1")
        XCTAssertTrue(app.staticTexts["第 2 期已有记录，期数不能再减"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["action.saveInstallment"].isEnabled)
        XCTAssertFalse(app.staticTexts["payment.repayment"].exists)
        periods.clearText()
        periods.typeText("3")
        XCTAssertTrue(app.staticTexts["payment.repayment"].waitForExistence(timeout: 5))
    }

    func testPlanTapInstallmentAndMissingPlan() {
        let app = reminderApp(4, english: true)
        XCTAssertTrue(app.scrollViews["scroll.installmentDetail"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["Camera"].exists)
        XCTAssertFalse(app.buttons["action.undoSave"].exists)
        app.terminate()
        let stale = reminderApp(9)
        XCTAssertTrue(stale.staticTexts["暂时无法打开计划"].waitForExistence(timeout: 5))
        stale.buttons["prompt.dismiss"].tap()
        XCTAssertTrue(stale.scrollViews["scroll.transactionsHome"].waitForExistence(timeout: 5))
        XCTAssertFalse(stale.scrollViews["scroll.subscriptionDetail"].exists)
    }

    func testPlanTapCrossLedgerCancelAndConfirm() {
        let app = reminderApp(3)
        let confirm = app.buttons["reminder.confirmLedger"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 6))
        saveScreenshot(named: "reminder-confirm")
        app.buttons["prompt.dismiss"].tap()
        XCTAssertTrue(app.scrollViews["scroll.transactionsHome"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        XCTAssertTrue(confirm.waitForExistence(timeout: 6))
        confirm.tap()
        XCTAssertTrue(app.scrollViews["scroll.subscriptionDetail"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["Transit"].exists)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["plans.subscription.17000000-0000-4000-8000-000000000003"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["plans.subscription.17000000-0000-4000-8000-000000000001"].exists)
    }

    func testPlanTapWhileEditingKeepsDraftUntilDismissed() {
        let app = reminderApp(4, onResume: true)
        app.buttons["tab.plans"].tap()
        let row = app.buttons["plans.subscription.17000000-0000-4000-8000-000000000001"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        if !row.isHittable { app.scrollViews["scroll.plansHome"].swipeUp() }
        row.tap()
        let edit = app.buttons["action.editSubscription"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()
        let note = app.textFields["input.subscriptionNote"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        note.tap()
        note.typeText("Draft")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertEqual(note.value as? String, "Draft")
        app.buttons["action.cancelSubscription"].tap()
        let resume = app.buttons["reminder.resume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        resume.tap()
        XCTAssertTrue(app.scrollViews["scroll.installmentDetail"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Camera"].exists)
    }

    private func openPlanNotifications(in app: XCUIApplication) {
        app.buttons["tab.settings"].tap()
        let entry = app.buttons["settings.category.notifications"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        revealSettingsEntry(entry, in: app)
        entry.tap()
        XCTAssertTrue(app.scrollViews["scroll.settingsCategory.notifications"].waitForExistence(timeout: 5))
    }

    func testReminderListShowsConfirmedOrderAndTurnsOffOnlySelectedPlan() {
        for target in [4, 1] {
            let app = reminderApp(target)
            let toggle = app.switches["reminder.toggle"]
            XCTAssertTrue(toggle.waitForExistence(timeout: 5))
            toggle.tap()
            XCTAssertEqual(toggle.value as? String, "1")
            app.terminate()
        }
        let app = reminderApp()
        openPlanNotifications(in: app)
        XCTAssertTrue(app.staticTexts["reminder.summary"].label.contains("已安排 2 个提醒"))
        let music = "subscription-reminder-17000000-0000-4000-8000-000000000001"
        let camera = "installment-reminder-17000000-0000-4000-8000-000000000004"
        let first = app.buttons["reminder.item." + music]
        let second = app.buttons["reminder.item." + camera]
        let scroll = app.scrollViews["scroll.settingsCategory.notifications"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        scroll.swipeUp()
        XCTAssertTrue(first.label.contains("Music"))
        XCTAssertTrue(second.label.contains("Camera"))
        XCTAssertLessThan(first.frame.minY, second.frame.minY)
        XCTAssertFalse(first.label.contains("18.99"))
        saveScreenshot(named: "reminder-list")
        app.buttons["reminder.options." + music].tap()
        app.buttons["关闭到期提醒"].tap()
        let removed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: first)
        wait(for: [removed], timeout: 5)
        XCTAssertTrue(app.staticTexts["reminder.summary"].label.contains("已安排 1 个提醒"))
        second.tap()
        XCTAssertTrue(app.scrollViews["scroll.installmentDetail"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Camera"].exists)
        XCTAssertEqual(app.switches["reminder.toggle"].value as? String, "1")
    }

    func testReminderListPermissionRevokedInEnglish() {
        let app = reminderApp(2, english: true)
        let toggle = app.switches["reminder.toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "1")
        app.terminate()
        app.launchEnvironment.removeValue(forKey: "NUMI_UI_TEST_PLAN_TAP")
        app.launchArguments += ["-numi.test.notifications", "denied"]
        app.launch()
        openPlanNotifications(in: app)
        let row = app.buttons["reminder.item.subscription-reminder-17000000-0000-4000-8000-000000000002"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        app.scrollViews["scroll.settingsCategory.notifications"].swipeUp()
        XCTAssertTrue(row.label.contains("Notifications off"))
        saveScreenshot(named: "reminder-list-en")
        row.tap()
        XCTAssertTrue(app.scrollViews["scroll.subscriptionDetail"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Studio"].exists)
        XCTAssertTrue(app.buttons["reminder.openSettings"].exists)
    }

    func testReminderSubscriptionWaitsForNextCycleAndPersistsChoice() {
        let app = launchApp(arguments: ["-app.subscription.requiresConfirmation", "YES", "-app.privacy.lockEnabled", "NO"])
        let row = createMusicSubscription(in: app)
        row.tap()
        let toggle = app.switches["reminder.toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "0")
        let status = app.staticTexts["reminder.status"]
        XCTAssertTrue(status.label.contains("本期提醒时间已过"))
        toggle.tap()
        XCTAssertTrue(status.label.contains("本期暂无可用时间"))
        app.terminate()
        app.launch()
        app.buttons["tab.plans"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        if !row.isHittable { app.scrollViews["scroll.plansHome"].swipeUp() }
        row.tap()
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "1")
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "0")
    }

    func testReminderInstallmentMenuAndTime() {
        let app = launchApp(arguments: ["-app.privacy.lockEnabled", "NO", "-app.privacy.hideAmounts", "NO"])
        app.buttons["tab.plans"].tap()
        let scroll = app.scrollViews["scroll.plansHome"]
        let add = app.buttons["action.addInstallment.empty"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        for _ in 0..<3 where !add.isHittable { scroll.swipeUp() }
        add.tap()
        let name = app.textFields["input.installmentName"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Camera")
        let amount = app.textFields["input.installmentTotal"]
        amount.tap()
        amount.typeText("3600")
        app.buttons["action.saveInstallment"].tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'plans.installment.'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        if !row.isHittable { scroll.swipeUp() }
        row.press(forDuration: 1)
        let enable = app.buttons["开启到期提醒"]
        XCTAssertTrue(enable.waitForExistence(timeout: 5))
        enable.tap()
        row.tap()
        XCTAssertTrue(app.scrollViews["scroll.installmentDetail"].waitForExistence(timeout: 5))
        let status = app.staticTexts["reminder.status"]
        XCTAssertTrue(status.label.contains("下次提醒"))
        XCTAssertEqual(app.switches["reminder.toggle"].value as? String, "1")
        saveScreenshot(named: "reminder-detail")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        openPlanNotifications(in: app)
        let summary = app.staticTexts["reminder.summary"]
        XCTAssertTrue(summary.label.contains("已安排 1 个提醒"))
        let before = summary.label
        let days = app.buttons["settings.installmentReminderDays"]
        days.tap()
        app.buttons["提前 3 天"].tap()
        XCTAssertNotEqual(summary.label, before)
        XCTAssertTrue(app.buttons["settings.subscriptionReminderDays"].exists)
        let time = app.buttons["reminder.time"]
        let original = time.value as? String
        time.tap()
        XCTAssertTrue(app.buttons["reminder.timeCancel"].waitForExistence(timeout: 5))
        app.pickerWheels.firstMatch.swipeUp()
        app.buttons["reminder.timeCancel"].tap()
        XCTAssertEqual(time.value as? String, original)
        time.tap()
        XCTAssertTrue(app.buttons["reminder.timeSave"].waitForExistence(timeout: 5))
        app.pickerWheels.firstMatch.swipeUp()
        app.buttons["reminder.timeSave"].tap()
        XCTAssertNotEqual(time.value as? String, original)
        let details = app.switches["reminder.details"]
        XCTAssertEqual(details.value as? String, "0")
        details.tap()
        XCTAssertEqual(details.value as? String, "1")
        saveScreenshot(named: "reminder-settings")
    }

    func testReminderPermissionAndProtectedPreviewInEnglish() {
        let app = launchApp(languageCode: "en", theme: "ocean", mode: "dark", arguments: [
            "-numi.test.notifications", "denied", "-app.privacy.hideAmounts", "YES", "-app.privacy.lockEnabled", "NO"
        ])
        openPlanNotifications(in: app)
        XCTAssertTrue(app.buttons["reminder.openSettings"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["reminder.permission"].label, "Notifications off")
        XCTAssertTrue(app.staticTexts["reminder.previewHint"].label.contains("due date"))
        XCTAssertFalse(app.switches["reminder.details"].isEnabled)
        saveScreenshot(named: "reminder-protected-en")
    }

    func testReminderRequestWithoutSubscribing() {
        let app = launchApp(arguments: ["-numi.test.notifications", "undecided", "-app.privacy.lockEnabled", "NO"])
        openPlanNotifications(in: app)
        let allow = app.buttons["reminder.allow"]
        XCTAssertTrue(allow.waitForExistence(timeout: 5))
        allow.tap()
        XCTAssertEqual(app.staticTexts["reminder.permission"].label, "系统通知已开启")
        XCTAssertTrue(app.staticTexts["reminder.summary"].label.contains("单独开启"))
    }

    func testBillingPreviewUsesSavedCycleAndNoteAcrossRelaunch() {
        let app = launchApp(arguments: ["-app.subscription.requiresConfirmation", "YES", "-app.privacy.lockEnabled", "NO"])
        let row = createMusicSubscription(in: app)
        row.tap()
        let first = app.descendants(matching: .any)["billing.date.0"]
        let second = app.descendants(matching: .any)["billing.date.1"]
        let last = app.descendants(matching: .any)["billing.date.2"]
        XCTAssertTrue(last.waitForExistence(timeout: 5))
        XCTAssertEqual(Set([first.label, second.label, last.label]).count, 3)
        app.buttons["action.editSubscription"].tap()
        let cycle = app.descendants(matching: .any)["picker.subscriptionCycle"].firstMatch
        XCTAssertTrue(cycle.waitForExistence(timeout: 5))
        cycle.tap()
        app.buttons["每月首个工作日"].tap()
        XCTAssertTrue(app.staticTexts["billing.hint"].waitForExistence(timeout: 5))
        let preview = [first.label, second.label, last.label]
        XCTAssertEqual(Set(preview).count, 3)
        saveScreenshot(named: "billing-start")
        let note = app.textFields["input.subscriptionNote"]
        note.tap()
        note.typeText("Family")
        app.buttons["action.saveSubscription"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.staticTexts["Family"].waitForExistence(timeout: 5))
        XCTAssertEqual([first.label, second.label, last.label], preview)
        saveScreenshot(named: "billing-dates")
        app.buttons["action.editSubscription"].tap()
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertEqual(note.value as? String, "Family")
        cycle.tap()
        app.buttons["每月末"].tap()
        XCTAssertNotEqual(first.label, preview[0])
        app.buttons["action.cancelSubscription"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        app.buttons["tab.plans"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        if !row.isHittable { app.scrollViews["scroll.plansHome"].swipeUp() }
        row.tap()
        XCTAssertTrue(last.waitForExistence(timeout: 5))
        XCTAssertEqual([first.label, second.label, last.label], preview)
        XCTAssertTrue(app.staticTexts["Family"].exists)
    }

    func testBillingPreviewCustomIntervalInEnglishDarkMode() {
        let app = launchApp(languageCode: "en", theme: "ocean", mode: "dark", arguments: [
            "-app.privacy.lockEnabled", "NO", "-app.subscription.requiresConfirmation", "YES"
        ])
        let row = createMusicSubscription(in: app)
        row.tap()
        let edit = app.buttons["action.editSubscription"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()
        let cycle = app.descendants(matching: .any)["picker.subscriptionCycle"].firstMatch
        XCTAssertTrue(cycle.waitForExistence(timeout: 5))
        cycle.tap()
        app.buttons["Custom interval"].tap()
        let value = app.textFields["input.subscriptionCustomIntervalValue"]
        XCTAssertTrue(value.waitForExistence(timeout: 5))
        value.tap()
        value.typeText(XCUIKeyboardKey.delete.rawValue)
        let save = app.buttons["action.saveSubscription"]
        XCTAssertFalse(save.isEnabled)
        value.typeText("2")
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.staticTexts["Every 2 months"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["billing.date.2"].waitForExistence(timeout: 5))
        saveScreenshot(named: "billing-english")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.scrollViews["scroll.plansHome"].waitForExistence(timeout: 5))
    }

    func testPicnicSubscriptionDetailToEdit() {
        let app = launchApp()
        let row = createMusicSubscription(in: app)
        let name = app.textFields["input.subscriptionName"]
        row.tap()
        let detail = app.scrollViews["scroll.subscriptionDetail"]
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        saveScreenshot(named: "picnic-subscription")
        app.buttons["action.editSubscription"].tap()
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.value as? String, "Music")
        saveScreenshot(named: "picnic-subscription-edit")
        app.buttons["action.cancelSubscription"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
    }

    func testPicnicSecondarySettingsInDarkMode() {
        let app = launchApp(theme: "iris", mode: "dark")
        app.buttons["tab.settings"].tap()
        openDataManagement(in: app)
        saveScreenshot(named: "picnic-data")
        for (entry, page) in [("currency", "currencyManagement"), ("sync", "syncSettings"), ("categories", "categoryManagement")] {
            let link = app.buttons["settings." + entry]
            XCTAssertTrue(link.waitForExistence(timeout: 5))
            if !link.isHittable { app.scrollViews["scroll.settingsCategory.dataManagement"].swipeUp() }
            link.tap()
            XCTAssertTrue(app.scrollViews["scroll." + page].waitForExistence(timeout: 5))
            saveScreenshot(named: "picnic-" + entry)
            if entry == "categories" {
                app.buttons["button.addCategory"].tap()
                let name = app.textFields["input.categoryName"]
                XCTAssertTrue(name.waitForExistence(timeout: 5))
                saveScreenshot(named: "picnic-category-add")
                app.buttons["取消"].tap()
            }
            app.navigationBars.buttons.firstMatch.tap()
            // Wait for the destination before tapping back again during a navigation transition.
            XCTAssertTrue(app.scrollViews["scroll.settingsCategory.dataManagement"].waitForExistence(timeout: 5))
        }
        let backToProfile = app.navigationBars.buttons["我的"]
        XCTAssertTrue(backToProfile.waitForExistence(timeout: 5))
        backToProfile.tap()
        let notifications = app.buttons["settings.category.notifications"]
        XCTAssertTrue(notifications.waitForExistence(timeout: 5))
        revealSettingsEntry(notifications, in: app)
        notifications.tap()
        XCTAssertTrue(app.scrollViews["scroll.settingsCategory.notifications"].waitForExistence(timeout: 5))
        saveScreenshot(named: "picnic-notifications")
    }

    func testPicnicSearchClearAndDismissKeyboard() {
        let app = launchApp(seedProfile: "screenshot_showcase")
        app.buttons["action.openTransactionSearch"].tap()
        let field = transactionSearchField(in: app)
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("餐饮")
        let clear = app.buttons["action.clearSearch"]
        XCTAssertTrue(clear.waitForExistence(timeout: 5))
        XCTAssertTrue(searchRecordElement("餐饮", in: app).waitForExistence(timeout: 5))
        saveScreenshot(named: "picnic-search")
        clear.tap()
        XCTAssertFalse(clear.waitForExistence(timeout: 1))
        app.buttons["action.cancelSearch"].tap()
        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 1))
        XCTAssertTrue(searchRecordElement("交通", in: app).waitForExistence(timeout: 5))
        saveScreenshot(named: "picnic-search-reset")
        // The housing entry is below the first screen of the lazy results list.
        let housing = searchRecordElement("住房", in: app)
        if !housing.exists { app.swipeUp() }
        XCTAssertTrue(housing.waitForExistence(timeout: 5))
    }

    func testPicnicAccountSwipeBackAndCancel() {
        let app = launchApp(seedProfile: "screenshot_showcase")
        app.buttons["tab.settings"].tap()
        openDataManagement(in: app)
        app.buttons["settings.accounts"].tap()
        let account = app.staticTexts["招商银行卡"]
        XCTAssertTrue(account.waitForExistence(timeout: 5))
        account.tap()
        let detail = app.scrollViews["scroll.accountDetail"]
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        let left = app.coordinate(withNormalizedOffset: CGVector(dx: 0.005, dy: 0.45))
        let partial = app.coordinate(withNormalizedOffset: CGVector(dx: 0.22, dy: 0.45))
        left.press(forDuration: 0.1, thenDragTo: partial, withVelocity: .slow, thenHoldForDuration: 0.5)
        XCTAssertTrue(detail.isHittable)
        XCTAssertFalse(app.buttons["button.addRecord"].isHittable)
        left.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.45)))
        XCTAssertTrue(app.scrollViews["scroll.accountManagement"].waitForExistence(timeout: 5))
        XCTAssertFalse(detail.exists)
    }

    func testPrimaryTabsCanBeSelected() {
        let app = launchApp()

        for tab in ["洞悉", "计划", "我的", "明细"] {
            let button = tabButton(tab, in: app)
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            button.tap()
        }
    }

    func testCanSwitchAppLanguageAtRuntimeFromSettings() {
        let app = launchApp()

        waitForLabel("明细", on: app.buttons["tab.transactions"])
        waitForLabel("洞悉", on: app.buttons["tab.insights"])
        waitForLabel("计划", on: app.buttons["tab.plans"])
        waitForLabel("我的", on: app.buttons["tab.settings"])

        app.buttons["tab.settings"].tap()
        let settingsScroll = app.scrollViews["scroll.settingsHome"]
        XCTAssertTrue(settingsScroll.waitForExistence(timeout: 5))

        openAppearanceSettings(in: app)
        let languageRow = app.buttons["settings.language"]
        XCTAssertTrue(languageRow.waitForExistence(timeout: 5), "settings.language button should exist")
        languageRow.tap()

        let englishOption = app.buttons["language.en"]
        XCTAssertTrue(englishOption.waitForExistence(timeout: 5))
        englishOption.tap()

        // 语言切换后根视图 .id(languageCode) 重建，导航回到首页，重新进入设置页
        waitForLabel("Transactions", on: app.buttons["tab.transactions"])
        waitForLabel("Insights", on: app.buttons["tab.insights"])
        waitForLabel("Plans", on: app.buttons["tab.plans"])
        waitForLabel("Settings", on: app.buttons["tab.settings"])

        app.buttons["tab.settings"].tap()
        XCTAssertTrue(settingsScroll.waitForExistence(timeout: 5))

        XCTAssertTrue(app.buttons["settings.category.featureExtensions"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["settings.category.dataManagement"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["settings.category.appearance"].waitForExistence(timeout: 5))
        openAppearanceSettings(in: app)
        waitForLabel("Theme", on: app.buttons["settings.theme"])

        app.navigationBars.buttons.firstMatch.tap()
        openAppearanceSettings(in: app)
        XCTAssertTrue(languageRow.waitForExistence(timeout: 5))
        languageRow.tap()

        let chineseOption = app.buttons["language.zh-Hans"]
        XCTAssertTrue(chineseOption.waitForExistence(timeout: 5))
        chineseOption.tap()

        // 语言切换后根视图 .id(languageCode) 重建，导航回到首页，重新进入设置页
        waitForLabel("明细", on: app.buttons["tab.transactions"])
        waitForLabel("洞悉", on: app.buttons["tab.insights"])
        waitForLabel("计划", on: app.buttons["tab.plans"])
        waitForLabel("我的", on: app.buttons["tab.settings"])

        app.buttons["tab.settings"].tap()
        XCTAssertTrue(settingsScroll.waitForExistence(timeout: 5))

        XCTAssertTrue(app.buttons["settings.category.featureExtensions"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["settings.category.dataManagement"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["settings.category.appearance"].waitForExistence(timeout: 5))
        openAppearanceSettings(in: app)
        waitForLabel("主题", on: app.buttons["settings.theme"])
    }

    func testBottomBarCentersAddButtonBetweenFourTabs() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        let addButton = app.buttons["button.addRecord"]
        let settingsTab = tabButton("我的", in: app)
        let transactionsTab = tabButton("明细", in: app)
        let plansTab = tabButton("计划", in: app)

        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 5))
        XCTAssertTrue(transactionsTab.waitForExistence(timeout: 5))
        XCTAssertTrue(plansTab.waitForExistence(timeout: 5))

        let rail = app.otherElements["tab.rail"]
        XCTAssertTrue(rail.waitForExistence(timeout: 5))

        XCTAssertFalse(app.tabBars.firstMatch.exists)
        XCTAssertGreaterThan(addButton.frame.minX, tabButton("洞悉", in: app).frame.maxX)
        XCTAssertLessThan(addButton.frame.maxX, plansTab.frame.minX)
        XCTAssertLessThan(abs(addButton.frame.midX - rail.frame.midX), 3)
        XCTAssertLessThan(abs(addButton.frame.midY - rail.frame.midY), 10)
        XCTAssertTrue(addButton.isHittable)
    }

    func testSecondaryPageHidesBottomBarAndReturningRestoresIt() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        assertBottomBarVisible(in: app)
        let baselineAddButtonFrame = app.buttons["button.addRecord"].frame

        tabButton("我的", in: app).tap()
        openDataManagement(in: app)
        let categoriesEntry = app.buttons["settings.categories"]
        XCTAssertTrue(categoriesEntry.waitForExistence(timeout: 5))
        categoriesEntry.tap()

        XCTAssertTrue(app.scrollViews["scroll.categoryManagement"].waitForExistence(timeout: 5))
        assertBottomBarHiddenAfterScroll(in: app, baselineAddButtonFrame: baselineAddButtonFrame)

        app.navigationBars.buttons.firstMatch.tap()

        XCTAssertTrue(categoriesEntry.waitForExistence(timeout: 5))
        assertBottomBarHiddenAfterScroll(in: app, baselineAddButtonFrame: baselineAddButtonFrame)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.scrollViews["scroll.settingsHome"].waitForExistence(timeout: 5))
        assertBottomBarVisible(in: app, baselineAddButtonFrame: baselineAddButtonFrame)
    }

    func testTransactionsHomeScrollHidesAndRevealsBottomBar() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        let addButton = app.buttons["button.addRecord"]
        let homeScrollView = app.scrollViews["scroll.transactionsHome"]

        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        XCTAssertTrue(homeScrollView.waitForExistence(timeout: 5))
        let baselineAddButtonFrame = addButton.frame

        homeScrollView.swipeUp()

        assertBottomBarHiddenAfterScroll(in: app, baselineAddButtonFrame: baselineAddButtonFrame)

        homeScrollView.swipeDown()

        assertBottomBarVisible(in: app, baselineAddButtonFrame: baselineAddButtonFrame)
    }

    func testTransactionsHomeScrollMovesBottomBarOffscreenAndBack() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        let homeScrollView = app.scrollViews["scroll.transactionsHome"]
        XCTAssertTrue(homeScrollView.waitForExistence(timeout: 5))

        assertBottomBarVisible(in: app)
        let baselineAddButtonFrame = app.buttons["button.addRecord"].frame

        homeScrollView.swipeUp()
        assertBottomBarHiddenAfterScroll(in: app, baselineAddButtonFrame: baselineAddButtonFrame)

        homeScrollView.swipeDown()
        assertBottomBarVisible(in: app, baselineAddButtonFrame: baselineAddButtonFrame)
    }

    func testCategoryManagementPageHidesBottomBarImmediately() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        assertBottomBarVisible(in: app)
        let baselineAddButtonFrame = app.buttons["button.addRecord"].frame
        tabButton("我的", in: app).tap()
        openDataManagement(in: app)
        let categoriesEntry = app.buttons["settings.categories"]
        XCTAssertTrue(categoriesEntry.waitForExistence(timeout: 5))
        categoriesEntry.tap()

        XCTAssertTrue(app.scrollViews["scroll.categoryManagement"].waitForExistence(timeout: 5))
        assertBottomBarHiddenAfterScroll(in: app, baselineAddButtonFrame: baselineAddButtonFrame)
    }

    func testAccountManagementPageHidesBottomBarImmediately() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        assertBottomBarVisible(in: app)
        let baselineAddButtonFrame = app.buttons["button.addRecord"].frame
        tabButton("我的", in: app).tap()
        openDataManagement(in: app)
        let accountsEntry = app.buttons["settings.accounts"]
        XCTAssertTrue(accountsEntry.waitForExistence(timeout: 5))
        accountsEntry.tap()

        XCTAssertTrue(app.scrollViews["scroll.accountManagement"].waitForExistence(timeout: 5))
        assertBottomBarHiddenAfterScroll(in: app, baselineAddButtonFrame: baselineAddButtonFrame)
    }

    func testThirdLevelPageAlsoKeepsBottomBarHidden() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        assertBottomBarVisible(in: app)
        let baselineAddButtonFrame = app.buttons["button.addRecord"].frame

        tabButton("我的", in: app).tap()
        openDataManagement(in: app)
        let accountsEntry = app.buttons["settings.accounts"]
        XCTAssertTrue(accountsEntry.waitForExistence(timeout: 5))
        accountsEntry.tap()

        XCTAssertTrue(app.scrollViews["scroll.accountManagement"].waitForExistence(timeout: 5))
        assertBottomBarHiddenAfterScroll(in: app, baselineAddButtonFrame: baselineAddButtonFrame)

        saveScreenshot(named: "picnic-accounts")
        let accountDetailEntry = app.staticTexts["招商银行卡"]
        XCTAssertTrue(accountDetailEntry.waitForExistence(timeout: 5))
        accountDetailEntry.tap()

        XCTAssertTrue(app.scrollViews["scroll.accountDetail"].waitForExistence(timeout: 5))
        saveScreenshot(named: "picnic-account-detail")
        assertBottomBarHiddenAfterScroll(in: app, baselineAddButtonFrame: baselineAddButtonFrame)
    }

    func testSettingsSecuritySectionKeepsComfortableGapAboveBottomBar() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        tabButton("我的", in: app).tap()
        openSecuritySettings(in: app)

        let securityHeader = app.navigationBars["安全中心"]
        let settingsTab = tabButton("我的", in: app)

        XCTAssertTrue(securityHeader.waitForExistence(timeout: 5))
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 5))

        XCTAssertGreaterThan(settingsTab.frame.minY - securityHeader.frame.maxY, 10)
    }

    func testAddingExpenseAppearsInTransactionsList() {
        let app = launchApp()

        addFoodExpense(in: app)

        XCTAssertSavedFoodExpenseExists(in: app)
    }

    func testAddedExpensePersistsAfterRelaunch() {
        let app = launchApp()

        addFoodExpense(in: app)
        app.terminate()
        app.launch()

        XCTAssertSavedFoodExpenseExists(in: app)
    }

    func testDeletingExpenseCanBeUndone() {
        let app = launchApp()

        addFoodExpense(in: app)
        let savedRecord = recordElement("餐饮", in: app)
        XCTAssertTrue(savedRecord.waitForExistence(timeout: 5))

        savedRecord.press(forDuration: 1.1)
        XCTAssertTrue(app.buttons["action.context.deleteRecord"].waitForExistence(timeout: 5))
        app.buttons["action.context.deleteRecord"].tap()
        XCTAssertTrue(app.buttons["action.confirmDeleteRecord"].waitForExistence(timeout: 5))
        saveScreenshot(named: "picnic-confirm")
        app.buttons["action.confirmDeleteRecord"].tap()

        XCTAssertFalse(savedRecord.waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["action.undoDeleteRecord"].waitForExistence(timeout: 5))
        saveScreenshot(named: "picnic-undo")
        app.buttons["action.undoDeleteRecord"].tap()

        XCTAssertSavedFoodExpenseExists(in: app)
    }

    func testEditingExpenseUpdatesList() {
        let app = launchApp()

        addFoodExpense(in: app)
        let savedRecord = recordElement("餐饮", in: app)
        XCTAssertTrue(savedRecord.waitForExistence(timeout: 5))

        savedRecord.tap()
        XCTAssertTrue(app.scrollViews["page.recordDetail"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["detail.amount"].waitForExistence(timeout: 5))
        app.buttons["action.editRecord"].tap()

        XCTAssertTrue(app.buttons["picker.editRecordCategory"].waitForExistence(timeout: 5))
        saveScreenshot(named: "picnic-edit")
        app.buttons["picker.editRecordCategory"].tap()
        XCTAssertTrue(categoryButton("交通", in: app).waitForExistence(timeout: 5))
        categoryButton("交通", in: app).tap()
        app.buttons["keypad.delete"].tap()
        app.buttons["keypad.delete"].tap()
        app.buttons["keypad.3"].tap()
        app.buttons["keypad.4"].tap()
        app.buttons["action.submitRecord"].tap()

        XCTAssertTrue(recordElement("交通", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(recordAmountElement("交通", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(recordElement("餐饮", in: app).waitForExistence(timeout: 2))
    }

    func testSearchingTransactionsFiltersAndClearsResults() {
        let app = launchApp()

        addExpense(in: app, categoryName: "餐饮", amountDigits: ["1", "2"])
        addExpense(in: app, categoryName: "交通", amountDigits: ["3", "4"])

        XCTAssertTrue(recordElement("餐饮", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(recordElement("交通", in: app).waitForExistence(timeout: 5))

        app.buttons["action.openTransactionSearch"].tap()
        let searchField = transactionSearchField(in: app)
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText("交通")

        XCTAssertTrue(searchRecordElement("交通", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(searchRecordElement("餐饮", in: app).waitForExistence(timeout: 2))
        let expense = app.staticTexts["search.total.expense"]
        XCTAssertEqual(expense.label, "¥34.00")

        searchField.clearText()
        XCTAssertFalse(expense.exists)
        XCTAssertTrue(searchRecordElement("餐饮", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(searchRecordElement("交通", in: app).waitForExistence(timeout: 5))
    }

    func testSearchPresentedFromFullScreenPageHidesHomeAddButton() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        let baselineAddButtonFrame = app.buttons["button.addRecord"].frame
        assertBottomBarVisible(in: app)
        app.buttons["action.openTransactionSearch"].tap()

        let searchField = transactionSearchField(in: app)
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        assertBottomBarHiddenAfterScroll(in: app, baselineAddButtonFrame: baselineAddButtonFrame)
    }

    func testSearchKeyboardDoesNotShiftSearchField() {
        let app = launchApp()

        let searchButton = app.buttons["action.openTransactionSearch"]
        XCTAssertTrue(searchButton.waitForExistence(timeout: 5))

        searchButton.tap()
        let searchField = transactionSearchField(in: app)
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        let beforeMinY = searchField.frame.minY
        searchField.tap()

        XCTAssertTrue(app.keyboards.element.waitForExistence(timeout: 5))
        XCTAssertLessThan(abs(searchField.frame.minY - beforeMinY), 24)
    }

    func testTopLevelPagesShowNativeNavigationTitles() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        XCTAssertTrue(tabButton("洞悉", in: app).waitForExistence(timeout: 5))
        tabButton("洞悉", in: app).tap()
        XCTAssertTrue(app.navigationBars["洞悉"].waitForExistence(timeout: 5))

        tabButton("计划", in: app).tap()
        XCTAssertTrue(app.navigationBars["计划"].waitForExistence(timeout: 5))

        tabButton("我的", in: app).tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 5))
    }

    func testThemeSelectionPageAllowsSwitchingThemes() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        tabButton("我的", in: app).tap()
        let testPro = app.buttons["settings.debugProToggle"]
        XCTAssertTrue(testPro.waitForExistence(timeout: 5))
        testPro.tap()
        XCTAssertTrue(testPro.label.contains("关闭测试 Pro 会员"))
        openAppearanceSettings(in: app)
        let themeEntry = app.descendants(matching: .any)["settings.theme"]
        XCTAssertTrue(themeEntry.waitForExistence(timeout: 5))
        themeEntry.tap()

        XCTAssertTrue(app.scrollViews["scroll.themeSelection"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["theme.brandWarm"].waitForExistence(timeout: 5))
        app.buttons["theme.brandWarm"].tap()
        XCTAssertTrue(app.buttons["theme.brandWarm"].isSelected)
    }

    func testThemeSelectionImmediatelyAppliesThemeAcrossApp() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        tabButton("我的", in: app).tap()
        let testPro = app.buttons["settings.debugProToggle"]
        XCTAssertTrue(testPro.waitForExistence(timeout: 5))
        testPro.tap()
        XCTAssertTrue(testPro.label.contains("关闭测试 Pro 会员"))
        openAppearanceSettings(in: app)
        let themeEntry = app.descendants(matching: .any)["settings.theme"]
        XCTAssertTrue(themeEntry.waitForExistence(timeout: 5))
        themeEntry.tap()

        XCTAssertTrue(app.buttons["theme.brandWarm"].waitForExistence(timeout: 5))
        app.buttons["theme.brandWarm"].tap()

        let appliedTheme = app.staticTexts["app.theme.active"]
        XCTAssertTrue(appliedTheme.waitForExistence(timeout: 5))
        XCTAssertEqual(appliedTheme.label, "brandWarm")
    }

    func testThemeChangeStaysAppliedWhenOpeningCategorySheet() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        tabButton("我的", in: app).tap()
        let testPro = app.buttons["settings.debugProToggle"]
        XCTAssertTrue(testPro.waitForExistence(timeout: 5))
        testPro.tap()
        XCTAssertTrue(testPro.label.contains("关闭测试 Pro 会员"))
        openAppearanceSettings(in: app)
        let themeEntry = app.descendants(matching: .any)["settings.theme"]
        XCTAssertTrue(themeEntry.waitForExistence(timeout: 5))
        themeEntry.tap()
        XCTAssertTrue(app.buttons["theme.brandWarm"].waitForExistence(timeout: 5))
        app.buttons["theme.brandWarm"].tap()

        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        assertBottomBarVisible(in: app)
        tabButton("明细", in: app).tap()
        tapAddRecord(in: app)

        XCTAssertTrue(app.descendants(matching: .any)["sheet.addRecord"].waitForExistence(timeout: 5))
        let appliedTheme = app.staticTexts["app.theme.active"]
        XCTAssertTrue(appliedTheme.waitForExistence(timeout: 5))
        XCTAssertEqual(appliedTheme.label, "brandWarm")
        XCTAssertTrue(app.buttons["action.closeAddRecordSelection"].waitForExistence(timeout: 5))
    }

    func testSearchOpensDedicatedPageWithAccessibleSearchField() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        XCTAssertTrue(app.buttons["action.openTransactionSearch"].waitForExistence(timeout: 5))
        app.buttons["action.openTransactionSearch"].tap()

        XCTAssertTrue(app.otherElements["page.transactionSearch"].waitForExistence(timeout: 5))
        XCTAssertTrue(transactionSearchField(in: app).waitForExistence(timeout: 5))
    }

    func testSearchRemovesDateWithoutClearingQuery() {
        let app = launchApp(seedProfile: "screenshot_showcase", theme: "iris", mode: "dark")
        app.buttons["action.openTransactionSearch"].tap()
        let field = app.textFields["input.transactionSearch"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("餐饮")
        XCTAssertTrue(searchRecordElement("餐饮", in: app).waitForExistence(timeout: 5))
        app.buttons["action.openTransactionFilters"].tap()
        let week = app.buttons["search.period.week"]
        XCTAssertTrue(week.waitForExistence(timeout: 5))
        week.tap()
        XCTAssertTrue(week.isSelected)
        Thread.sleep(forTimeInterval: 0.5)
        saveScreenshot(named: "flow-range")
        app.buttons["action.applyTransactionFilters"].tap()
        let tag = app.buttons["search.remove.date"]
        XCTAssertTrue(tag.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["search.resultCount"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.5)
        saveScreenshot(named: "flow-results")
        tag.tap()
        let removed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: tag)
        wait(for: [removed], timeout: 3)
        XCTAssertEqual(field.value as? String, "餐饮")
        app.buttons["action.clearTransactionFilters"].tap()
        XCTAssertTrue(searchRecordElement("交通", in: app).waitForExistence(timeout: 5))
    }

    func testSearchAccountNameAndRecoverFromNoResults() {
        let app = launchApp(seedProfile: "screenshot_showcase")
        app.buttons["action.openTransactionSearch"].tap()
        let field = app.textFields["input.transactionSearch"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("微信钱包")
        let result = searchRecordElement("交通", in: app)
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertTrue(result.label.contains("微信钱包"))
        field.typeText("zzzz")
        XCTAssertTrue(app.descendants(matching: .any)["search.empty"].waitForExistence(timeout: 5))
        app.buttons["action.clearSearch"].tap()
        XCTAssertTrue(searchRecordElement("餐饮", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.element.exists)
    }

    func testSearchFiltersByTransferDestination() {
        let app = launchApp(seedProfile: "screenshot_showcase")
        app.buttons["action.openTransactionSearch"].tap()
        app.buttons["action.openTransactionFilters"].tap()
        let account = app.descendants(matching: .any)["picker.transactionFilterAccount"]
        XCTAssertTrue(account.waitForExistence(timeout: 5))
        account.tap()
        let destination = app.buttons["应急金"]
        XCTAssertTrue(destination.waitForExistence(timeout: 5))
        destination.tap()
        app.buttons["action.applyTransactionFilters"].tap()
        let record = searchRecordElement("转账", in: app)
        XCTAssertTrue(record.waitForExistence(timeout: 5))
        XCTAssertTrue(record.label.contains("应急金"))
        XCTAssertFalse(searchRecordElement("餐饮", in: app).exists)
        app.buttons["search.remove.account"].tap()
        XCTAssertTrue(searchRecordElement("餐饮", in: app).waitForExistence(timeout: 5))
    }

    func testDirectRecordEditCancelReturnsHome() {
        let app = launchApp(seedProfile: "screenshot_showcase")
        let food = recordElement("餐饮", in: app)
        XCTAssertTrue(food.waitForExistence(timeout: 5))
        food.press(forDuration: 1)
        app.buttons["action.context.editRecord"].tap()
        let cancel = app.buttons["action.cancelRecordEdit"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.tap()
        XCTAssertTrue(app.buttons["action.openTransactionSearch"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.scrollViews["page.recordDetail"].exists)
        XCTAssertFalse(app.scrollViews["page.editRecord"].exists)
    }

    func testSearchDetailPreservesScrollPosition() {
        let app = launchApp(seedProfile: "screenshot_showcase")
        app.buttons["action.openTransactionSearch"].tap()
        let cancel = app.buttons["action.cancelSearch"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.tap()
        let list = app.descendants(matching: .any)["list.transactionSearchResults"].firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        list.swipeUp()
        let salary = searchRecordElement("工资", in: app)
        XCTAssertTrue(salary.waitForExistence(timeout: 5))
        let before = salary.frame.midY
        salary.tap()
        let close = app.buttons["action.closeRecordDetail"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        saveScreenshot(named: "detail-income")
        close.tap()
        XCTAssertTrue(salary.waitForExistence(timeout: 5))
        XCTAssertLessThan(abs(salary.frame.midY - before), 8)
    }

    func testDetailLargeTextStaysWithinSheet() {
        let app = launchApp(seedProfile: "screenshot_showcase", mode: "light",
                            arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let food = recordElement("餐饮", in: app)
        XCTAssertTrue(food.waitForExistence(timeout: 5))
        saveScreenshot(named: "home-large")
        if food.frame.maxY > app.frame.maxY - 100 {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.38))
            start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.25)
        }
        food.tap()
        let amount = app.staticTexts["detail.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        XCTAssertTrue(app.frame.contains(amount.frame))
        XCTAssertTrue(app.buttons["action.closeRecordDetail"].isHittable)
        saveScreenshot(named: "detail-large")
    }

    func testForeignConversionCorrectionAndPrivacy() {
        let options = ["-app.currency.autoUpdate", "NO", "-app.privacy.hideAmounts", "NO"]
        let app = launchApp(seedProfile: "foreign_expense", theme: "default", mode: "light", arguments: options)
        let row = recordElement("餐饮", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 6))
        row.tap()
        let adjust = app.buttons["detail.adjustConversion"]
        XCTAssertTrue(adjust.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["detail.amount"].label.contains("12.50"))
        waitForLabel("缺少历史汇率", on: app.staticTexts["detail.conversionSource"])
        XCTAssertFalse(app.staticTexts["detail.convertedAmount"].exists)
        saveScreenshot(named: "fx-before")
        adjust.tap()
        let save = app.buttons["conversion.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertFalse(save.isEnabled)
        saveScreenshot(named: "fx-editor")
        app.buttons["conversion.cancel"].tap()
        XCTAssertTrue(adjust.waitForExistence(timeout: 5))
        adjust.tap()
        let input = app.textFields["conversion.input"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        input.typeText("89.25")
        XCTAssertTrue(save.isEnabled)
        save.tap()
        let converted = app.staticTexts["detail.convertedAmount"]
        XCTAssertTrue(converted.waitForExistence(timeout: 5))
        XCTAssertTrue(converted.label.contains("89.25"))
        XCTAssertTrue(app.staticTexts["detail.amount"].label.contains("12.50"))
        saveScreenshot(named: "fx-after")
        app.buttons["action.closeRecordDetail"].tap()
        XCTAssertTrue(app.staticTexts["summary.home.expense.value"].label.contains("89.25"))
        app.terminate()

        let darkMode = ["-app.colorSchemeMode", "dark", "-app.theme.id", "ocean"]
        let hidden = launchApp(languageCode: "en",
                               arguments: darkMode + ["-app.currency.autoUpdate", "NO", "-app.privacy.hideAmounts", "YES"])
        XCTAssertEqual(hidden.staticTexts["app.theme.active"].value as? String, "dark")
        recordElement("Dining", in: hidden).tap()
        let masked = hidden.staticTexts["detail.convertedAmount"]
        XCTAssertTrue(masked.waitForExistence(timeout: 5))
        XCTAssertEqual(masked.label, "••••")
        XCTAssertFalse(hidden.buttons["detail.adjustConversion"].exists)
        XCTAssertFalse(hidden.debugDescription.contains("89.25"))
        saveScreenshot(named: "fx-hidden")
        hidden.terminate()

        let reopened = launchApp(languageCode: "en", arguments: darkMode + options)
        XCTAssertEqual(reopened.staticTexts["app.theme.active"].value as? String, "dark")
        reopened.buttons["action.openTransactionSearch"].tap()
        let result = searchRecordElement("Dining", in: reopened)
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        result.tap()
        let button = reopened.buttons["detail.adjustConversion"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        saveScreenshot(named: "fx-en")
        button.tap()
        let revert = reopened.buttons["conversion.revert"]
        XCTAssertTrue(revert.waitForExistence(timeout: 5))
        revert.tap()
        reopened.buttons["conversion.confirmRevert"].tap()
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        waitForLabel("No historical rate", on: reopened.staticTexts["detail.conversionSource"])
        XCTAssertFalse(reopened.staticTexts["detail.convertedAmount"].exists)
    }

    func testSearchDetailRoundTripAndEditRefresh() {
        let app = launchApp(seedProfile: "screenshot_showcase", mode: "light")
        app.buttons["action.openTransactionSearch"].tap()
        let field = app.textFields["input.transactionSearch"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("三明治")
        app.buttons["action.openTransactionFilters"].tap()
        app.buttons["search.period.week"].tap()
        app.buttons["action.applyTransactionFilters"].tap()
        let result = searchRecordElement("餐饮", in: app)
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        result.tap()
        let date = app.staticTexts["detail.dateTime"]
        XCTAssertTrue(date.waitForExistence(timeout: 5))
        XCTAssertTrue(date.label.contains(":"))
        XCTAssertTrue(app.staticTexts["现金"].exists)
        saveScreenshot(named: "detail-expense")
        app.buttons["action.closeRecordDetail"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "三明治")
        XCTAssertTrue(app.buttons["search.remove.date"].exists)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        result.tap()
        app.buttons["action.editRecord"].tap()
        let note = app.textFields["input.editRecordNote"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        note.tap()
        clearEditingNote(in: app)
        note.typeText("新早餐")
        XCTAssertEqual(note.value as? String, "新早餐")
        let save = app.buttons["action.keyboardSubmitRecord"]
        XCTAssertTrue(save.isEnabled)
        save.tap()
        let empty = app.descendants(matching: .any)["search.empty"]
        let refreshed = empty.waitForExistence(timeout: 6)
        saveScreenshot(named: "detail-refresh")
        XCTAssertTrue(refreshed, app.debugDescription)
        XCTAssertEqual(field.value as? String, "三明治")
        XCTAssertTrue(app.buttons["search.remove.date"].exists)
        app.buttons["action.clearSearch"].tap()
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertTrue(result.label.contains("新早餐"))
    }

    func testDetailDiscardKeepsOriginalNote() {
        let app = launchApp(seedProfile: "screenshot_showcase", mode: "dark")
        let food = recordElement("餐饮", in: app)
        XCTAssertTrue(food.waitForExistence(timeout: 5))
        food.tap()
        app.buttons["action.editRecord"].tap()
        let note = app.textFields["input.editRecordNote"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["action.submitRecord"].isEnabled)
        saveScreenshot(named: "detail-editor")
        note.tap()
        clearEditingNote(in: app)
        note.typeText("临时修改")
        let cancel = app.buttons["action.cancelRecordEdit"]
        cancel.tap()
        let keep = app.buttons["prompt.dismiss"]
        XCTAssertTrue(keep.waitForExistence(timeout: 5))
        XCTAssertEqual(keep.label, "继续编辑")
        XCTAssertTrue(keep.isHittable)
        saveScreenshot(named: "detail-discard")
        keep.tap()
        XCTAssertEqual(note.value as? String, "临时修改")
        cancel.tap()
        let discard = app.buttons["action.discardRecordEdit"]
        XCTAssertTrue(discard.waitForExistence(timeout: 5))
        XCTAssertEqual(discard.label, "放弃修改")
        discard.tap()
        XCTAssertTrue(app.staticTexts["早餐 三明治和美式"].waitForExistence(timeout: 5))
        app.buttons["action.closeRecordDetail"].tap()
        XCTAssertTrue(food.waitForExistence(timeout: 5))
        XCTAssertTrue(food.label.contains("三明治"))
    }

    func testTransferDetailShowsBothAccountsAndMasksAmount() {
        let app = launchApp(seedProfile: "screenshot_showcase", theme: "iris", mode: "dark",
                            arguments: ["-app.privacy.hideAmounts", "YES"])
        app.buttons["action.openTransactionSearch"].tap()
        let field = app.textFields["input.transactionSearch"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("应急金")
        let transfer = searchRecordElement("转账", in: app)
        XCTAssertTrue(transfer.waitForExistence(timeout: 5))
        transfer.tap()
        let amount = app.staticTexts["detail.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        XCTAssertEqual(amount.label, "••••")
        XCTAssertTrue(app.staticTexts["招商银行卡"].exists)
        XCTAssertTrue(app.staticTexts["应急金"].exists)
        saveScreenshot(named: "detail-transfer")
        app.buttons["action.closeRecordDetail"].tap()
        XCTAssertTrue(transfer.waitForExistence(timeout: 5))
        XCTAssertTrue(transfer.label.contains("••••"))
    }

    func testSearchAmountValidationAndReset() {
        let app = launchApp(seedProfile: "screenshot_showcase", mode: "light")
        app.buttons["action.openTransactionSearch"].tap()
        app.buttons["action.openTransactionFilters"].tap()
        let minimum = app.textFields["input.transactionFilterMinimum"]
        let maximum = app.textFields["input.transactionFilterMaximum"]
        XCTAssertTrue(minimum.waitForExistence(timeout: 5))
        let reset = app.buttons["action.resetTransactionFilters"]
        if !minimum.isHittable || minimum.frame.maxY >= reset.frame.minY {
            app.swipeUp()
        }
        XCTAssertLessThan(minimum.frame.maxY, reset.frame.minY)
        minimum.tap()
        minimum.typeText("88")
        maximum.tap()
        maximum.typeText("10")
        let apply = app.buttons["action.applyTransactionFilters"]
        XCTAssertFalse(apply.isEnabled)
        let warning = app.staticTexts["search.amount.error"]
        XCTAssertTrue(warning.waitForExistence(timeout: 3))
        saveScreenshot(named: "flow-bounds")
        XCTAssertGreaterThan(warning.frame.minY, apply.frame.maxY)
        XCTAssertLessThan(warning.frame.maxY, reset.frame.minY)
        XCTAssertLessThan(maximum.frame.maxY, reset.frame.minY)
        app.buttons["action.resetTransactionFilters"].tap()
        XCTAssertTrue(apply.isEnabled)
        apply.tap()
        XCTAssertTrue(app.staticTexts["search.resultCount"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["search.remove.amount"].exists)
    }

    func testPicnicSearchCategoryMenuAndSelection() {
        let app = launchApp(seedProfile: "screenshot_showcase", theme: "ocean", mode: "dark")
        app.buttons["action.openTransactionSearch"].tap()
        app.buttons["action.openTransactionFilters"].tap()
        let category = app.buttons["picker.transactionFilterCategory"]
        XCTAssertTrue(category.waitForExistence(timeout: 5))
        category.tap()
        let food = app.buttons["餐饮"].firstMatch
        XCTAssertTrue(food.waitForExistence(timeout: 5))
        saveScreenshot(named: "picnic-category-menu")
        food.tap()
        XCTAssertEqual(category.value as? String, "餐饮")
        saveScreenshot(named: "picnic-category-selected")
        app.buttons["action.applyTransactionFilters"].tap()
        XCTAssertTrue(searchRecordElement("餐饮", in: app).waitForExistence(timeout: 5))
    }

    func testTagsAndSavedSearch() {
        let app = launchApp(mode: "dark", arguments: ["-app.privacy.hideAmounts", "NO"])
        addFoodExpense(in: app)
        let food = recordElement("餐饮", in: app)
        XCTAssertTrue(food.waitForExistence(timeout: 6))
        food.tap()
        app.buttons["detail.extras"].tap()
        let field = app.textFields["extras.input"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
        field.typeText("Work,Paris")
        app.buttons["extras.save"].tap()
        XCTAssertTrue(app.buttons["detail.extras"].waitForExistence(timeout: 6))
        app.buttons["action.closeRecordDetail"].tap()
        app.buttons["action.openTransactionSearch"].tap()
        app.buttons["action.openTransactionFilters"].tap()
        let tag = app.buttons["extras.tag.Work"]
        XCTAssertTrue(tag.waitForExistence(timeout: 6))
        tag.tap()
        saveScreenshot(named: "tags-filter")
        app.buttons["action.applyTransactionFilters"].tap()
        let total = app.staticTexts["search.total.expense"]
        XCTAssertTrue(total.waitForExistence(timeout: 6))
        app.buttons["search.saved"].tap()
        let name = app.textFields["saved.input"]
        XCTAssertTrue(name.waitForExistence(timeout: 6))
        name.tap()
        name.typeText("Trip")
        app.buttons["saved.add"].tap()
        XCTAssertTrue(app.buttons["saved.apply"].waitForExistence(timeout: 6))
        app.buttons["saved.close"].tap()
        app.buttons["action.clearTransactionFilters"].tap()
        app.buttons["search.saved"].tap()
        saveScreenshot(named: "tags-saved")
        app.buttons["saved.apply"].tap()
        XCTAssertTrue(total.waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["search.remove.tag.Work"].exists)
        saveScreenshot(named: "tags-results")
        app.buttons["search.saved"].tap()
        app.buttons["saved.delete"].tap()
        app.buttons["prompt.confirm"].tap()
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons["saved.apply"])], timeout: 5)
    }

    func testProofPhotoPrivacyAndRemoval() throws {
        guard ProcessInfo.processInfo.environment["NUMI_RECEIPT_PHOTOS"] == "1" else {
            throw XCTSkip("Requires a test image in the simulator photo library")
        }
        let app = launchApp(mode: "light", arguments: ["-app.privacy.hideAmounts", "NO"])
        addFoodExpense(in: app)
        let food = recordElement("餐饮", in: app)
        XCTAssertTrue(food.waitForExistence(timeout: 6))
        food.tap()
        let open = app.buttons["detail.extras"]
        open.tap()
        app.buttons["extras.photo"].tap()
        let grid = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", ["Albums", "相簿", "アルバム"])).firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout: 30))
        let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo,' OR label BEGINSWITH '照片' OR label BEGINSWITH '写真'")).firstMatch
        if photo.waitForExistence(timeout: 3) { photo.tap() }
        else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.16, dy: 0.39)).tap() }
        let page = app.buttons["extras.preview.0"]
        XCTAssertTrue(page.waitForExistence(timeout: 15))
        app.buttons["extras.save"].tap()
        XCTAssertTrue(open.waitForExistence(timeout: 6))
        saveScreenshot(named: "proof-detail")
        app.terminate()
        let hidden = launchApp(languageCode: "en", mode: "dark", arguments: ["-app.privacy.hideAmounts", "YES"])
        let row = recordElement("Dining", in: hidden)
        XCTAssertTrue(row.waitForExistence(timeout: 6))
        row.tap()
        hidden.buttons["detail.extras"].tap()
        XCTAssertTrue(hidden.descendants(matching: .any)["extras.hidden"].waitForExistence(timeout: 5))
        XCTAssertFalse(hidden.buttons["extras.photo"].exists)
        XCTAssertFalse(hidden.buttons["extras.preview.0"].exists)
        XCTAssertFalse(hidden.buttons["extras.remove.0"].exists)
        saveScreenshot(named: "proof-private")
        hidden.terminate()
        app.launch()
        XCTAssertTrue(food.waitForExistence(timeout: 6))
        food.tap()
        open.tap()
        XCTAssertTrue(page.waitForExistence(timeout: 5))
        saveScreenshot(named: "proof-edit")
        page.tap()
        XCTAssertTrue(app.buttons["extras.close"].waitForExistence(timeout: 6))
        saveScreenshot(named: "proof-preview")
        app.buttons["extras.close"].tap()
        app.buttons["extras.cancel"].tap()
        app.buttons["action.closeRecordDetail"].tap()
        app.buttons["action.openTransactionSearch"].tap()
        app.buttons["action.openTransactionFilters"].tap()
        app.switches["extras.only"].tap()
        app.buttons["action.applyTransactionFilters"].tap()
        let result = searchRecordElement("餐饮", in: app)
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        result.tap()
        open.tap()
        app.buttons["extras.remove.0"].tap()
        app.buttons["extras.save"].tap()
        XCTAssertTrue(open.waitForExistence(timeout: 6))
        open.tap()
        XCTAssertTrue(app.buttons["extras.photo"].waitForExistence(timeout: 6))
        XCTAssertFalse(page.exists)
        app.buttons["extras.cancel"].tap()
        app.buttons["action.closeRecordDetail"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["search.empty"].waitForExistence(timeout: 6))
    }

    func testTransactionFiltersCanOpenApplyAndReset() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        app.buttons["action.openTransactionSearch"].tap()
        XCTAssertTrue(app.buttons["action.openTransactionFilters"].waitForExistence(timeout: 5))
        app.buttons["action.openTransactionFilters"].tap()

        XCTAssertTrue(app.descendants(matching: .any)["picker.transactionFilterType"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["picker.transactionFilterCategory"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["picker.transactionFilterAccount"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.switches["toggle.transactionFilterDate"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields["input.transactionFilterMinimum"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields["input.transactionFilterMaximum"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["action.resetTransactionFilters"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["action.applyTransactionFilters"].waitForExistence(timeout: 5))

        let dateToggle = app.switches["toggle.transactionFilterDate"]
        dateToggle.tap()
        saveScreenshot(named: "picnic-filter")
        XCTAssertEqual(dateToggle.value as? String, "1")
        app.buttons["action.resetTransactionFilters"].tap()
        XCTAssertEqual(dateToggle.value as? String, "0")
        app.buttons["action.applyTransactionFilters"].tap()
        XCTAssertTrue(app.buttons["action.openTransactionFilters"].waitForExistence(timeout: 5))
    }

    func testManualEntryStartsWithCategoriesAndKeypad() {
        let app = launchApp(mode: "light", arguments: ["-record.showAI", "YES"])
        tapAddRecord(in: app)
        let menu = app.buttons["entry.modes"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        XCTAssertTrue(categoryButton("餐饮", in: app).isSelected)
        XCTAssertTrue(app.buttons["keypad.0"].isHittable)
        XCTAssertTrue(app.buttons["action.submitRecord"].isHittable)
        XCTAssertFalse(app.buttons["action.submitRecord"].isEnabled)
        XCTAssertFalse(app.buttons["action.recordTemplates"].exists)
        XCTAssertFalse(app.buttons["action.aiQuickRecord"].exists)
        XCTAssertFalse(app.buttons["scan.photo"].exists)
        XCTAssertFalse(app.buttons["split.open"].exists)
        XCTAssertTrue(app.buttons["picker.inlineRecordAccount"].exists)
        XCTAssertTrue(app.buttons["picker.inlineRecordCurrency"].exists)
        XCTAssertTrue(app.buttons["keypad.openDatePicker"].exists)
        app.buttons["keypad.3"].tap()
        app.buttons["keypad.6"].tap()
        XCTAssertTrue(app.buttons["split.open"].waitForExistence(timeout: 4))
        saveScreenshot(named: "entry-main")
        menu.tap()
        XCTAssertTrue(app.buttons["scan.photo"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["action.recordTemplates"].exists)
        XCTAssertTrue(app.buttons["action.aiQuickRecord"].exists)
        saveScreenshot(named: "entry-modes")
        app.buttons["entry.manual"].tap()
        XCTAssertTrue(app.buttons["action.submitRecord"].isEnabled)
    }

    func testAddRecordUsesKeyboardDatePickerAndNoteShowsSystemKeyboard() {
        let app = launchApp()

        tapAddRecord(in: app)
        XCTAssertTrue(categoryButton("餐饮", in: app).waitForExistence(timeout: 5))
        categoryButton("餐饮", in: app).tap()

        XCTAssertTrue(app.descendants(matching: .any)["sheet.addRecordEditor"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["display.inlineRecordDate"].exists)
        XCTAssertTrue(app.buttons["keypad.openDatePicker"].waitForExistence(timeout: 5))

        let noteField = app.textFields["input.inlineRecordNote"]
        XCTAssertTrue(noteField.waitForExistence(timeout: 5))
        noteField.tap()

        XCTAssertTrue(app.keyboards.element.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["action.keyboardSubmitRecord"].waitForExistence(timeout: 5))
    }

    func testAddRecordDatePickerUsesCompactThemedSheetToolbar() {
        let app = launchApp()

        tapAddRecord(in: app)
        XCTAssertTrue(categoryButton("餐饮", in: app).waitForExistence(timeout: 5))
        categoryButton("餐饮", in: app).tap()

        XCTAssertTrue(app.descendants(matching: .any)["sheet.addRecordEditor"].waitForExistence(timeout: 5))
        let openDatePickerButton = app.buttons["keypad.openDatePicker"]
        XCTAssertTrue(openDatePickerButton.waitForExistence(timeout: 5))
        openDatePickerButton.tap()

        XCTAssertTrue(app.buttons["sheet.datePicker.cancel"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["sheet.datePicker.confirm"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["sheet.datePicker.title"].waitForExistence(timeout: 5))
    }

    func testManualEntryKeepsDraftAcrossSearchAndSplit() {
        let app = launchApp(arguments: ["-app.privacy.hideAmounts", "NO"])
        tapAddRecord(in: app)
        XCTAssertTrue(app.buttons["entry.all"].waitForExistence(timeout: 6))
        app.buttons["keypad.3"].tap()
        app.buttons["keypad.00"].tap()
        app.buttons["entry.all"].tap()
        let search = app.textFields["input.categorySearch"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        saveScreenshot(named: "entry-all")
        search.tap()
        search.typeText("旅行")
        categoryButton("旅行", in: app).tap()
        XCTAssertTrue(app.buttons["entry.all"].waitForExistence(timeout: 5))
        XCTAssertTrue(categoryButton("旅行", in: app).isSelected)
        app.buttons["transactionType.income"].tap()
        XCTAssertFalse(app.buttons["split.open"].exists)
        app.buttons["transactionType.expense"].tap()
        XCTAssertTrue(categoryButton("旅行", in: app).isSelected)
        app.buttons["split.open"].tap()
        let total = app.textFields["split.total"]
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        XCTAssertEqual(Double(total.value as? String ?? ""), 300)
        XCTAssertEqual(app.buttons["split.0.category"].value as? String, "旅行")
        app.navigationBars.buttons["取消"].firstMatch.tap()
        XCTAssertTrue(app.buttons["action.submitRecord"].waitForExistence(timeout: 5))
        app.buttons["action.submitRecord"].tap()
        let record = recordElement("旅行", in: app)
        XCTAssertTrue(record.waitForExistence(timeout: 6))
        XCTAssertTrue(record.label.contains("300.00"))
    }

    func testManualEntryProtectsDraftWhenSwitchingModesOrClosing() {
        let app = launchApp(arguments: ["-record.showAI", "YES"])
        addFoodExpense(in: app)
        XCTAssertTrue(recordElement("餐饮", in: app).waitForExistence(timeout: 5))
        tapAddRecord(in: app)
        XCTAssertTrue(app.buttons["keypad.5"].waitForExistence(timeout: 5))
        categoryButton("交通", in: app).tap()
        app.buttons["keypad.5"].tap()
        openEntryModes(in: app)
        app.buttons["action.aiQuickRecord"].tap()
        let keep = app.buttons["prompt.dismiss"]
        XCTAssertTrue(keep.waitForExistence(timeout: 5))
        keep.tap()
        openEntryModes(in: app)
        app.buttons["action.recordTemplates"].tap()
        let use = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'action.useTemplate.'")).firstMatch
        XCTAssertTrue(use.waitForExistence(timeout: 5))
        use.tap()
        XCTAssertTrue(keep.waitForExistence(timeout: 5))
        keep.tap()
        XCTAssertTrue(app.buttons["action.submitRecord"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["action.submitRecord"].isEnabled)
        XCTAssertTrue(categoryButton("交通", in: app).isSelected)
        app.buttons["action.closeAddRecordSelection"].tap()
        let discard = app.buttons["prompt.confirm"]
        XCTAssertTrue(discard.waitForExistence(timeout: 5))
        discard.tap()
        XCTAssertTrue(app.buttons["button.addRecord"].waitForExistence(timeout: 5))
        XCTAssertFalse(recordElement("交通", in: app).exists)
    }

    func testManualEntryDarkEnglish() {
        let app = launchApp(languageCode: "en", theme: "ocean", mode: "dark")
        tapAddRecord(in: app)
        XCTAssertTrue(app.buttons["keypad.8"].waitForExistence(timeout: 6))
        app.buttons["keypad.8"].tap()
        XCTAssertTrue(app.buttons["action.submitRecord"].isHittable)
        saveScreenshot(named: "entry-dark")
        openEntryModes(in: app)
        XCTAssertTrue(app.buttons["action.recordTemplates"].waitForExistence(timeout: 5))
        saveScreenshot(named: "entry-dark-modes")
    }

    func testEmptyHomeStateStillShowsFloatingAddButton() {
        let app = launchApp()

        XCTAssertTrue(app.staticTexts["home.empty.title"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["button.addRecord"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["home.empty.primaryAction"].exists)
    }

    func testLongPressTransactionShowsContextMenuActions() {
        let app = launchApp()

        addExpense(in: app, categoryName: "餐饮", amountDigits: ["1", "2"])

        let record = recordElement("餐饮", in: app)
        XCTAssertTrue(record.waitForExistence(timeout: 5))
        record.press(forDuration: 1.1)

        XCTAssertTrue(app.buttons["action.context.editRecord"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["action.context.deleteRecord"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["action.context.shareRecord"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["action.context.batchEdit"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["action.openBatchEdit"].exists)
        saveScreenshot(named: "icon-context-menu")
    }

    func testEmptyHomeStateOffersPrimaryAddAction() {
        let app = launchApp()

        XCTAssertTrue(app.staticTexts["home.empty.title"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["button.addRecord"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["home.empty.primaryAction"].exists)
    }

    func testEmptyHomeStateUsesFloatingAddButtonAndBorderlessPrompt() {
        let app = launchApp()

        XCTAssertTrue(app.staticTexts["home.empty.title"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["home.empty.subtitle"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["home.empty.primaryAction"].exists)
        XCTAssertTrue(app.buttons["button.addRecord"].waitForExistence(timeout: 5))
    }

    private func openAdvancedInsights(in app: XCUIApplication, option: String) {
        app.buttons["action.insightsAdvancedOptions"].tap()
        let button = app.buttons[option]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
    }

    func testInsightsDateAndModuleDrafts() {
        let app = launchApp(seedProfile: "screenshot_showcase")
        app.buttons["tab.settings"].tap()
        let pro = app.buttons["settings.debugProToggle"]
        if !pro.label.contains("关闭") { pro.tap() }
        app.buttons["tab.insights"].tap()
        openAdvancedInsights(in: app, option: "action.insightsCustomRange")
        let start = app.buttons["range.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertTrue(start.label.contains("开始日期"))
        XCTAssertTrue(app.buttons["range.end"].label.contains("结束日期"))
        let initial = start.label
        saveScreenshot(named: "range")
        start.tap()
        XCTAssertTrue(app.buttons["calendar.close"].waitForExistence(timeout: 5))
        app.buttons["calendar.close"].tap()
        XCTAssertEqual(start.label, initial)
        app.buttons["insight.range.close"].tap()

        let modules = "action.insightsCustomizeModules"
        openAdvancedInsights(in: app, option: modules)
        XCTAssertTrue(app.buttons["insight.modules.confirm"].waitForExistence(timeout: 5))
        let first = app.buttons["module.move.expenseDistribution.1"].exists ? "expenseDistribution" : "incomeDistribution"
        let down = app.buttons["module.move.\(first).1"]
        let up = app.buttons["module.move.\(first).-1"]
        XCTAssertTrue(down.waitForExistence(timeout: 5))
        XCTAssertFalse(up.exists)
        XCTAssertGreaterThanOrEqual(down.frame.height, 44)
        saveScreenshot(named: "modules")
        down.tap()
        XCTAssertTrue(up.waitForExistence(timeout: 5))
        app.buttons["insight.modules.close"].tap()
        openAdvancedInsights(in: app, option: modules)
        XCTAssertTrue(down.waitForExistence(timeout: 5))
        down.tap()
        XCTAssertTrue(up.waitForExistence(timeout: 5))
        app.buttons["insight.modules.confirm"].tap()
        let expense = app.staticTexts["insights.distribution.expense"]
        let income = app.staticTexts["insights.distribution.income"]
        XCTAssertTrue(expense.waitForExistence(timeout: 5))
        XCTAssertTrue(income.waitForExistence(timeout: 5))
        XCTAssertEqual(expense.frame.minY > income.frame.minY, first == "expenseDistribution")
        openAdvancedInsights(in: app, option: modules)
        XCTAssertTrue(up.waitForExistence(timeout: 5))
        let top = first == "expenseDistribution" ? "incomeDistribution" : "expenseDistribution"
        let source = app.staticTexts["module.drag." + first]
        let destination = app.staticTexts["module.drag." + top]
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        source.press(forDuration: 0.8, thenDragTo: destination)
        XCTAssertTrue(down.waitForExistence(timeout: 5))
        app.buttons["insight.modules.confirm"].tap()
    }

    func testInsightsDistributionShowsCategoryNameAndIcon() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        tabButton("洞悉", in: app).tap()

        XCTAssertTrue(app.staticTexts["insights.distribution.expense"].waitForExistence(timeout: 5))
        let housingRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "住房")).firstMatch
        XCTAssertTrue(housingRow.waitForExistence(timeout: 5))
        XCTAssertTrue(housingRow.images.firstMatch.exists)
    }

    func testAddingEditingAndSearchingTransactionNote() {
        let app = launchApp()

        addExpense(in: app, categoryName: "餐饮", amountDigits: ["1", "2"], note: "早餐小票")
        let savedRecord = recordElement("餐饮", in: app)
        XCTAssertTrue(savedRecord.waitForExistence(timeout: 5))

        savedRecord.tap()
        XCTAssertTrue(app.scrollViews["page.recordDetail"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["早餐小票"].waitForExistence(timeout: 5))
        app.buttons["action.editRecord"].tap()

        let editNoteField = app.textFields["input.editRecordNote"]
        XCTAssertTrue(editNoteField.waitForExistence(timeout: 5))
        editNoteField.tap()
        clearEditingNote(in: app)
        editNoteField.typeText("地铁通勤")
        app.buttons["action.submitRecord"].tap()

        XCTAssertTrue(recordElement("餐饮", in: app).waitForExistence(timeout: 5))
        app.buttons["action.openTransactionSearch"].tap()
        let searchField = transactionSearchField(in: app)
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText("地铁通勤")

        XCTAssertTrue(recordElement("餐饮", in: app).waitForExistence(timeout: 5))
    }

    func testEditRecordUsesInlineKeyboardStyleControls() {
        let app = launchApp()

        addExpense(in: app, categoryName: "餐饮", amountDigits: ["8", "9"], note: "超市")
        let savedRecord = recordElement("餐饮", in: app)
        XCTAssertTrue(savedRecord.waitForExistence(timeout: 5))

        savedRecord.tap()
        XCTAssertTrue(app.scrollViews["page.recordDetail"].waitForExistence(timeout: 5))
        app.buttons["action.editRecord"].tap()

        XCTAssertTrue(app.scrollViews["page.editRecord"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["picker.recordCurrency"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["picker.editRecordAccount"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["keypad.openDatePicker"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields["input.editRecordNote"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["picker.editRecordDate"].exists)
    }

    func testHomePeriodPickerShowsWeekMonthQuarterYearOptions() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        let titleButton = app.buttons["home.period.title"]
        XCTAssertTrue(titleButton.waitForExistence(timeout: 5))
        titleButton.tap()

        XCTAssertTrue(app.descendants(matching: .any)["sheet.homePeriodPicker"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["home.period.option.week"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["home.period.option.month"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["home.period.option.quarter"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["home.period.option.year"].waitForExistence(timeout: 5))
    }

    func testHomePeriodPickerUsesCustomBottomSheetChrome() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        let titleButton = app.buttons["home.period.title"]
        XCTAssertTrue(titleButton.waitForExistence(timeout: 5))
        titleButton.tap()

        XCTAssertTrue(app.descendants(matching: .any)["sheet.homePeriodPicker"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["sheet.homePeriodPicker.close"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["sheet.homePeriodPicker.title"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.otherElements["sheet.homePeriodPicker.systemDragIndicator"].exists)
        XCTAssertFalse(app.navigationBars["时间范围"].exists)
    }

    func testPasscodeSheetUsesCustomBottomSheetChromeAndShowsFullKeypad() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        tabButton("我的", in: app).tap()
        openSecuritySettings(in: app)

        let privacyLockSwitch = app.switches["toggle.privacyLock"]
        XCTAssertTrue(privacyLockSwitch.waitForExistence(timeout: 5))
        if (privacyLockSwitch.value as? String) == "0" {
            privacyLockSwitch.tap()
        } else {
            let lockMethodRow = app.buttons["settings.lockMethod"]
            XCTAssertTrue(lockMethodRow.waitForExistence(timeout: 5))
            lockMethodRow.tap()
        }

        let passcodeOption = app.buttons["sheet.optionSheet.option.passcode"]
        XCTAssertTrue(passcodeOption.waitForExistence(timeout: 5))
        passcodeOption.tap()

        XCTAssertTrue(app.descendants(matching: .any)["sheet.passcode"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["sheet.passcode.close"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["sheet.passcode.title"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["sheet.passcode.key.0"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["sheet.passcode.key.9"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["sheet.passcode.delete"].waitForExistence(timeout: 5))
        app.buttons["sheet.passcode.close"].tap()
        XCTAssertEqual(privacyLockSwitch.value as? String, "0")
        XCTAssertFalse(app.buttons["settings.lockMethod"].exists)
    }

    func testSettingsUsesCardSectionsWithReadableHeaders() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        tabButton("我的", in: app).tap()

        for identifier in ["featureExtensions", "dataManagement", "appearance", "security", "notifications", "aiLab"] {
            XCTAssertTrue(app.buttons["settings.category.\(identifier)"].waitForExistence(timeout: 5))
        }
    }

    func testSettingsCategoriesUseSingleColumnListLayout() {
        let app = launchApp(seedProfile: "screenshot_showcase")
        tabButton("我的", in: app).tap()

        let identifiers = ["featureExtensions", "dataManagement", "appearance", "security", "notifications", "aiLab"]
        var frames: [CGRect] = []
        for identifier in identifiers {
            let card = app.buttons["settings.category.\(identifier)"]
            XCTAssertTrue(card.waitForExistence(timeout: 5))
            frames.append(card.frame)
        }

        for pair in zip(frames, frames.dropFirst()) {
            XCTAssertGreaterThan(pair.1.minY, pair.0.maxY - 1, "Settings categories should be stacked in one column")
        }
    }

    func testSettingsCategoriesDescribeTheirFunctionsInsteadOfCurrentStatus() {
        let app = launchApp(seedProfile: "screenshot_showcase")
        tabButton("我的", in: app).tap()

        let dataManagement = app.buttons["settings.category.dataManagement"]
        XCTAssertTrue(dataManagement.waitForExistence(timeout: 5))
        XCTAssertTrue(dataManagement.label.contains("账户、账本、导入与备份"))
        XCTAssertFalse(dataManagement.label.contains("2 个账户"))

        let appearance = app.buttons["settings.category.appearance"]
        XCTAssertTrue(appearance.waitForExistence(timeout: 5))
        XCTAssertTrue(appearance.label.contains("主题、语言与显示"))
        XCTAssertFalse(appearance.label.contains("简体中文"))
    }

    func testHiddenAmountModeMasksHomeAndDetailAmounts() {
        let app = launchApp()
        addFoodExpense(in: app)

        tabButton("我的", in: app).tap()
        let settingsScroll = app.scrollViews["scroll.settingsHome"]
        XCTAssertTrue(settingsScroll.waitForExistence(timeout: 5))
        openSecuritySettings(in: app)
        let hideAmountsToggle = app.switches["toggle.hideAmounts"]
        XCTAssertTrue(hideAmountsToggle.waitForExistence(timeout: 5))
        if (hideAmountsToggle.value as? String) == "0" {
            hideAmountsToggle.tap()
        }

        app.navigationBars.buttons.firstMatch.tap()
        assertBottomBarVisible(in: app)
        tabButton("明细", in: app).tap()
        let homeExpense = app.staticTexts["summary.home.expense.value"]
        XCTAssertTrue(homeExpense.waitForExistence(timeout: 5))
        XCTAssertEqual(homeExpense.label, "••••")

        let record = recordElement("餐饮", in: app)
        XCTAssertTrue(record.waitForExistence(timeout: 5))
        record.tap()
        XCTAssertTrue(app.scrollViews["page.recordDetail"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["detail.amount"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["detail.amount"].label, "••••")
        saveScreenshot(named: "picnic-hidden")

        app.buttons["action.closeRecordDetail"].tap()
        tabButton("我的", in: app).tap()
        openSecuritySettings(in: app)
        XCTAssertTrue(hideAmountsToggle.waitForExistence(timeout: 5))
        hideAmountsToggle.tap()
        app.navigationBars.buttons.firstMatch.tap()
        assertBottomBarVisible(in: app)
        tabButton("明细", in: app).tap()
        XCTAssertNotEqual(homeExpense.label, "••••")
    }

    func testChangingHomePeriodUpdatesCardTitle() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        let titleButton = app.buttons["home.period.title"]
        XCTAssertTrue(titleButton.waitForExistence(timeout: 5))
        let initialTitle = titleButton.label

        titleButton.tap()
        let yearOption = app.descendants(matching: .any)["home.period.option.year"]
        XCTAssertTrue(yearOption.waitForExistence(timeout: 5))
        yearOption.tap()

        let updatedTitleButton = app.buttons["home.period.title"]
        XCTAssertTrue(updatedTitleButton.waitForExistence(timeout: 5))
        XCTAssertNotEqual(initialTitle, updatedTitleButton.label)
    }

    func testPicnicPeriodButtonsAndNavigation() {
        let app = launchApp(seedProfile: "screenshot_showcase", mode: "light")
        for page in ["home", "insights"] {
            if page == "insights" { app.buttons["tab.insights"].tap() }
            let previous = app.buttons[page + ".period.previous"]
            let next = app.buttons[page + ".period.next"]
            let title = app.descendants(matching: .any)[page + ".period.title"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            let initial = title.label
            if page == "home" {
                XCTAssertFalse(previous.exists)
                XCTAssertFalse(next.exists)
                title.tap()
            }
            XCTAssertTrue(previous.waitForExistence(timeout: 5))
            for button in [previous, next] {
                XCTAssertGreaterThanOrEqual(button.frame.width, 44)
                XCTAssertEqual(button.frame.height, 44, accuracy: 0.5)
                XCTAssertFalse(button.label.isEmpty)
            }
            XCTAssertEqual(previous.frame.midY, next.frame.midY, accuracy: 1)
            if page == "home" { XCTAssertFalse(next.isEnabled) }
            saveScreenshot(named: "icon-period-" + page)
            previous.tap()
            if page == "insights" { XCTAssertNotEqual(title.label, initial) }
            XCTAssertTrue(next.isEnabled)
            next.tap()
            if page == "home" {
                XCTAssertFalse(next.isEnabled)
                app.buttons["sheet.homePeriodPicker.close"].tap()
            }
            waitForLabel(initial, on: title)
        }
    }

    func testPicnicCategoryIconChoices() {
        let app = launchApp(seedProfile: "screenshot_showcase", mode: "dark")
        tabButton("我的", in: app).tap()
        openDataManagement(in: app)
        app.buttons["settings.categories"].tap()
        let add = app.buttons["button.addCategory"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let group = app.buttons["icon.group.picnic"]
        XCTAssertTrue(group.waitForExistence(timeout: 5))
        XCTAssertTrue(group.isSelected)
        XCTAssertTrue(app.buttons["category.icon.money"].isSelected)
        let meal = app.buttons["category.icon.acai-bowl"]
        meal.tap()
        XCTAssertTrue(meal.isSelected)
        Thread.sleep(forTimeInterval: 0.75)
        saveScreenshot(named: "icon-category-library")
        let all = app.buttons["icon.group.__all__"]
        all.tap()
        XCTAssertTrue(all.isSelected)
        group.tap()
        XCTAssertTrue(meal.isSelected)
    }

    func testHomeCanReturnDirectlyFromOlderPeriods() {
        let app = companionApp(seeded: true)
        let title = app.buttons["home.period.title"]
        let current = app.buttons["home.period.current"]
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        XCTAssertFalse(current.exists)
        let initial = title.label
        title.swipeRight()
        XCTAssertTrue(current.waitForExistence(timeout: 5))
        title.swipeRight()
        XCTAssertNotEqual(initial, title.label)
        XCTAssertFalse(app.buttons["growth.quiet"].exists)
        saveScreenshot(named: "history")
        current.tap()
        waitForLabel(initial, on: title)
        XCTAssertFalse(current.exists)
        title.tap()
        app.buttons["home.period.option.week"].tap()
        let week = title.label
        title.tap()
        app.buttons["home.period.previous"].tap()
        let reset = app.buttons["sheet.homePeriodPicker.current"]
        XCTAssertTrue(reset.waitForExistence(timeout: 5))
        XCTAssertEqual(reset.label, "回到本周")
        reset.tap()
        waitForLabel(week, on: title)
        XCTAssertFalse(current.exists)
    }

    func testHomePeriodNavigationMovesBetweenIntervals() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        let titleButton = app.buttons["home.period.title"]
        XCTAssertTrue(titleButton.waitForExistence(timeout: 5))
        let initialTitle = titleButton.label

        titleButton.swipeRight()
        XCTAssertTrue(titleButton.waitForExistence(timeout: 5))
        XCTAssertNotEqual(initialTitle, titleButton.label)
        XCTAssertFalse(app.buttons["sheet.homePeriodPicker.close"].exists)
        titleButton.swipeLeft()
        waitForLabel(initialTitle, on: titleButton)
        titleButton.swipeLeft()
        waitForLabel(initialTitle, on: titleButton)
    }

    func testHomeListShowsDateSectionsInsteadOfDetailTitle() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        XCTAssertTrue(app.descendants(matching: .any)["home.sectionDate.today"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["home.sectionDate.yesterday"].waitForExistence(timeout: 5))
    }

    func testAddingExpenseWithSelectedAccountShowsAccountInDetail() {
        let app = launchApp()

        addExpense(in: app, categoryName: "餐饮", amountDigits: ["1", "2"], accountName: "银行卡")
        let savedRecord = recordElement("餐饮", in: app)
        XCTAssertTrue(savedRecord.waitForExistence(timeout: 5))

        savedRecord.tap()
        XCTAssertTrue(app.scrollViews["page.recordDetail"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["银行卡"].waitForExistence(timeout: 5))
    }

    func testAddingExpenseWithYesterdayDateShowsDateInDetail() {
        let app = launchApp()

        addExpense(in: app, categoryName: "餐饮", amountDigits: ["1", "2"], dateShortcut: "昨天")
        let savedRecord = recordElement("餐饮", in: app)
        XCTAssertTrue(savedRecord.waitForExistence(timeout: 5))

        savedRecord.tap()
        XCTAssertTrue(app.scrollViews["page.recordDetail"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["昨天"].waitForExistence(timeout: 5))
    }

    func testAddingExpenseWithPreviousDateShowsUpOnHomeImmediately() {
        let app = launchApp()

        addExpense(in: app, categoryName: "餐饮", amountDigits: ["1", "2"], dateShortcut: "昨天")

        XCTAssertTrue(recordElement("餐饮", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["home.sectionDate.yesterday"].waitForExistence(timeout: 5))
    }

    func testHiddenExpenseCategoryIsRemovedFromAddRecordGrid() {
        let app = launchApp()

        tabButton("我的", in: app).tap()
        openDataManagement(in: app)
        XCTAssertTrue(app.buttons["settings.categories"].waitForExistence(timeout: 5))
        app.buttons["settings.categories"].tap()

        XCTAssertTrue(app.scrollViews["scroll.categoryManagement"].waitForExistence(timeout: 5))
        let foodToggle = categoryToggle("餐饮", in: app)
        XCTAssertTrue(foodToggle.waitForExistence(timeout: 5))
        foodToggle.tap()
        XCTAssertEqual(foodToggle.value as? String, "0")
        saveScreenshot(named: "pro-switch-states")

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.scrollViews["scroll.settingsCategory.dataManagement"].waitForExistence(timeout: 5))
        app.navigationBars.buttons["我的"].tap()
        assertBottomBarVisible(in: app)
        tabButton("明细", in: app).tap()
        tapAddRecord(in: app)

        XCTAssertFalse(categoryButton("餐饮", in: app).waitForExistence(timeout: 2))
        XCTAssertTrue(categoryButton("交通", in: app).waitForExistence(timeout: 5))
    }

    func testHiddenAccountIsRemovedFromAddRecordPicker() {
        let app = launchApp()

        tabButton("我的", in: app).tap()
        openDataManagement(in: app)
        XCTAssertTrue(app.buttons["settings.accounts"].waitForExistence(timeout: 5))
        app.buttons["settings.accounts"].tap()

        XCTAssertTrue(app.scrollViews["scroll.accountManagement"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["¥0.00"].waitForExistence(timeout: 5))
        app.staticTexts["银行卡"].press(forDuration: 0.8)
        let hide = app.buttons["action.visibilityAccount"]
        XCTAssertTrue(hide.waitForExistence(timeout: 5))
        hide.tap()
        XCTAssertTrue(app.staticTexts["已隐藏"].waitForExistence(timeout: 5))

        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        assertBottomBarVisible(in: app)
        tabButton("明细", in: app).tap()
        tapAddRecord(in: app)
        categoryButton("餐饮", in: app).tap()
        XCTAssertTrue(app.buttons["picker.inlineRecordAccount"].waitForExistence(timeout: 5))
        app.buttons["picker.inlineRecordAccount"].tap()

        XCTAssertFalse(accountButton("银行卡", in: app).waitForExistence(timeout: 2))
        XCTAssertTrue(accountButton("现金", in: app).waitForExistence(timeout: 5))
    }

    func testCreditStatementAndPayment() {
        let app = launchApp(arguments: ["-app.privacy.hideAmounts", "NO"])
        tabButton("我的", in: app).tap()
        openDataManagement(in: app)
        app.buttons["settings.accounts"].tap()
        app.buttons["action.addAccount"].tap()
        let name = app.textFields["input.accountName"]
        name.tap()
        name.typeText("白条")
        app.buttons["picker.accountType"].tap()
        app.buttons["信用卡"].firstMatch.tap()
        let balance = app.textFields["input.accountBalance"]
        balance.tap()
        balance.clearText()
        balance.typeText("380")
        app.buttons["credit.debt"].tap()
        app.buttons["action.saveAccount"].tap()
        app.staticTexts["白条"].firstMatch.tap()
        app.buttons["credit.open"].tap()
        let limit = app.textFields["credit.limit"]
        limit.tap()
        limit.typeText("5000")
        let minimum = app.textFields["credit.minimum"]
        minimum.tap()
        minimum.typeText("50")
        let save = app.buttons["credit.save"]
        if !save.isHittable { app.scrollViews.firstMatch.swipeUp() }
        save.tap()
        let outstanding = app.staticTexts["credit.outstanding"]
        XCTAssertTrue(outstanding.waitForExistence(timeout: 5))
        XCTAssertTrue(outstanding.label.contains("380.00"), outstanding.label)
        saveScreenshot(named: "credit-statement")
        app.buttons["credit.pay"].tap()
        let payment = app.textFields["credit.amount"]
        payment.tap()
        payment.typeText("80")
        saveScreenshot(named: "credit-payment")
        app.buttons["credit.confirm"].tap()
        XCTAssertTrue(outstanding.waitForExistence(timeout: 5))
        XCTAssertTrue(outstanding.label.contains("300.00"), outstanding.label)
        app.buttons["credit.tab.true"].tap()
        XCTAssertTrue(app.staticTexts["信用还款"].firstMatch.waitForExistence(timeout: 4))
    }

    func testCanCreateAndEditAccountFromAccountManagement() {
        let app = launchApp()

        tabButton("我的", in: app).tap()
        openDataManagement(in: app)
        XCTAssertTrue(app.buttons["settings.accounts"].waitForExistence(timeout: 5))
        app.buttons["settings.accounts"].tap()

        XCTAssertTrue(app.scrollViews["scroll.accountManagement"].waitForExistence(timeout: 5))
        app.buttons["action.addAccount"].tap()

        let nameField = app.textFields["input.accountName"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText("支付宝")

        let balanceField = app.textFields["input.accountBalance"]
        XCTAssertTrue(balanceField.waitForExistence(timeout: 5))
        balanceField.tap()
        balanceField.clearText()
        balanceField.typeText("1288.66")
        saveScreenshot(named: "picnic-account")

        let includedSwitch = app.descendants(matching: .any)["toggle.accountIncludedInAssets"]
        XCTAssertTrue(includedSwitch.waitForExistence(timeout: 5))
        includedSwitch.tap()

        app.buttons["action.saveAccount"].tap()
        XCTAssertTrue(app.staticTexts["支付宝"].waitForExistence(timeout: 5))
        let includedStatus = accountIncludedStatus("支付宝", in: app)
        XCTAssertTrue(includedStatus.waitForExistence(timeout: 5))
        XCTAssertEqual(includedStatus.value as? String, "excluded")
        XCTAssertTrue(app.staticTexts["¥1,288.66"].waitForExistence(timeout: 5))

        app.staticTexts["支付宝"].press(forDuration: 0.8)
        let editAccountButton = app.buttons["action.editAccount"]
        XCTAssertTrue(editAccountButton.waitForExistence(timeout: 5))
        editAccountButton.tap()
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.clearText()
        nameField.typeText("支付宝余额")
        app.buttons["action.saveAccount"].tap()

        XCTAssertTrue(app.staticTexts["支付宝余额"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["¥1,288.66"].waitForExistence(timeout: 5))
    }

    func testCanCreateAccountTransferWithoutChangingIncomeExpenseSummary() {
        let app = launchApp()

        tapAddRecord(in: app)
        XCTAssertTrue(app.buttons["transactionType.transfer"].waitForExistence(timeout: 5))
        app.buttons["transactionType.transfer"].tap()
        XCTAssertFalse(app.buttons["split.open"].exists)

        XCTAssertTrue(app.buttons["picker.transferSourceAccount"].waitForExistence(timeout: 5))
        app.buttons["picker.transferTargetAccount"].tap()
        let cardButton = accountButton("银行卡", in: app)
        XCTAssertTrue(cardButton.waitForExistence(timeout: 5))
        cardButton.tap()

        app.buttons["keypad.5"].tap()
        app.buttons["keypad.0"].tap()
        app.buttons["action.submitRecord"].tap()

        let transferRecord = recordElement("转账", in: app)
        XCTAssertTrue(transferRecord.waitForExistence(timeout: 5))
        XCTAssertTrue(transferRecord.label.contains("现金 -> 银行卡"))

        tabButton("洞悉", in: app).tap()
        XCTAssertTrue(app.staticTexts["summary.insights.expense.value"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["summary.insights.expense.value"].label, "¥0.00")
        XCTAssertTrue(app.staticTexts["summary.insights.income.value"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["summary.insights.income.value"].label, "¥0.00")
    }

    func testCanEditWeeklyBudgetAndSeeRemainingBudgetAfterRelaunch() {
        let app = launchApp()

        addFoodExpense(in: app)
        tabButton("计划", in: app).tap()

        XCTAssertTrue(app.buttons["action.editBudget.week"].waitForExistence(timeout: 5))
        let edit = app.buttons["action.editBudget.week"]
        if !edit.isHittable || edit.frame.maxY > app.frame.maxY - 110 {
            app.scrollViews["scroll.plansHome"].swipeUp()
        }
        edit.tap()

        let amountField = app.textFields["input.budgetAmount"]
        XCTAssertTrue(amountField.waitForExistence(timeout: 5))
        saveScreenshot(named: "budget")
        amountField.tap()
        amountField.clearText()
        amountField.typeText("500")
        saveScreenshot(named: "picnic-budget")
        app.buttons["action.saveBudget"].tap()

        XCTAssertTrue(app.staticTexts["budget.week.remaining"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["budget.week.remaining"].label, "¥488.00")

        app.terminate()
        app.launch()
        tabButton("计划", in: app).tap()

        XCTAssertTrue(app.staticTexts["budget.week.amount"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["budget.week.amount"].label, "¥500.00")
        XCTAssertTrue(app.staticTexts["budget.week.remaining"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["budget.week.remaining"].label, "¥488.00")
    }

    func testPlansPageShowsBudgetSubscriptionsAndInstallmentsSections() {
        let app = launchApp()

        addFoodExpense(in: app)
        tabButton("计划", in: app).tap()

        XCTAssertTrue(app.otherElements["plans.hero.monthBudget"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["plans.section.budgetOverview"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["plans.section.subscriptions"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["plans.section.installments"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.otherElements["plans.empty.subscriptions"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.otherElements["plans.empty.installments"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["action.addSubscription.empty"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["action.addInstallment.empty"].waitForExistence(timeout: 5))
    }

    func testScreenshotShowcaseSeedProfileBootsIntoRichState() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        XCTAssertTrue(recordElement("住房", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(recordElement("购物", in: app).waitForExistence(timeout: 5))

        tabButton("洞悉", in: app).tap()
        XCTAssertTrue(app.staticTexts["¥3,066.50"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["¥11,730.00"].waitForExistence(timeout: 5))

        tabButton("计划", in: app).tap()
        XCTAssertTrue(app.staticTexts["budget.month.amount"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["budget.month.amount"].label, "¥5,200.00")

        tabButton("我的", in: app).tap()
        XCTAssertTrue(app.buttons["settings.category.dataManagement"].waitForExistence(timeout: 5))
    }

    private func backupReminderScreen(local: Bool = false, english: Bool = false, pro: Bool = true,
                                      permission: String = "allowed", extra: [String] = []) -> XCUIApplication {
        var arguments = ["-numi.test.notifications", permission, "-app.privacy.lockEnabled", "NO"] + extra
        if english { arguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"] }
        let app = launchApp(languageCode: english ? "en" : "zh-Hans",
                            mode: english ? "dark" : "light", arguments: arguments)
        app.buttons["tab.settings"].tap()
        if pro { app.buttons["settings.debugProToggle"].tap() }
        if local {
            openDataManagement(in: app)
            app.buttons["settings.backup"].tap()
            XCTAssertTrue(app.scrollViews["scroll.backupManagement"].waitForExistence(timeout: 5))
        } else {
            openPlanNotifications(in: app)
            app.scrollViews["scroll.settingsCategory.notifications"].swipeUp()
        }
        XCTAssertTrue(app.switches["toggle.backup.reminder.enable"].waitForExistence(timeout: 5))
        return app
    }

    func testBackupReminderSharedAcrossPagesAndFreeDisable() {
        let app = backupReminderScreen(permission: "undecided", extra: ["-numi.test.manualBackup", "recent"])
        XCTAssertTrue(app.buttons["reminder.allow"].exists)
        app.switches["toggle.backup.reminder.enable"].tap()
        let next = app.descendants(matching: .any)["backup.reminder.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["reminder.permission"].label, "系统通知已开启")
        app.scrollViews["scroll.settingsCategory.notifications"].swipeUp()
        app.buttons["backup.reminder.days.7"].tap()
        let week = next.label
        app.buttons["backup.reminder.days.30"].tap()
        let month = next.label
        XCTAssertNotEqual(week, month)
        saveScreenshot(named: "backup-notice-scheduled")
        app.terminate()

        let local = backupReminderScreen(local: true, pro: false)
        XCTAssertTrue(local.buttons["backup.reminder.days.30"].isSelected)
        XCTAssertEqual(local.descendants(matching: .any)["backup.reminder.next"].label, month)
        let toggle = local.switches["toggle.backup.reminder.enable"]
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "0")
        XCTAssertFalse(local.buttons["backup.reminder.days.30"].exists)
        local.terminate()
        let reopened = backupReminderScreen(pro: false)
        XCTAssertEqual(reopened.switches["toggle.backup.reminder.enable"].value as? String, "0")
        reopened.switches["toggle.backup.reminder.enable"].tap()
        XCTAssertTrue(reopened.staticTexts["membership.details.title"].waitForExistence(timeout: 5))
    }

    func testBackupReminderDueAndTomorrow() {
        let app = backupReminderScreen(extra: ["-numi.test.manualBackup", "due"])
        let tomorrow = app.buttons["backup.reminder.tomorrow"]
        XCTAssertTrue(tomorrow.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["backup.reminder.due"].exists)
        let open = app.buttons["backup.route.open"]
        XCTAssertTrue(open.isHittable)
        saveScreenshot(named: "backup-route-due")
        open.tap()
        let page = app.scrollViews["scroll.backupManagement"]
        XCTAssertTrue(page.waitForExistence(timeout: 5))
        XCTAssertFalse(page.buttons["backup.route.open"].exists)
        XCTAssertFalse(app.buttons["backup.manual.create"].isEnabled)
        XCTAssertTrue(page.buttons["backup.reminder.tomorrow"].exists)
        app.buttons["backup.route.close"].tap()
        XCTAssertTrue(app.scrollViews["scroll.settingsCategory.notifications"].waitForExistence(timeout: 5))
        XCTAssertTrue(open.isHittable)
        tomorrow.tap()
        XCTAssertTrue(app.descendants(matching: .any)["backup.reminder.next"].waitForExistence(timeout: 5))
        XCTAssertFalse(tomorrow.exists)
        XCTAssertFalse(open.exists)
        XCTAssertTrue(app.descendants(matching: .any)["backup.reminder.latest"].label.contains("尚未备份"))
    }

    func testBackupDueEnglishDarkOpensWithoutBypassingPro() {
        let app = backupReminderScreen(english: true, pro: false, extra: ["-numi.test.manualBackup", "due"])
        XCTAssertEqual(app.staticTexts["app.theme.active"].value as? String, "dark")
        let open = app.buttons["backup.route.open"]
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        XCTAssertEqual(open.label, "Open backup")
        saveScreenshot(named: "backup-route-due-en")
        open.tap()
        XCTAssertTrue(app.scrollViews["scroll.backupManagement"].waitForExistence(timeout: 5))
        let password = app.secureTextFields["backup.manual.password"]
        password.tap()
        password.typeText("TestOnly18")
        app.buttons["backup.manual.create"].tap()
        XCTAssertTrue(app.staticTexts["membership.details.title"].waitForExistence(timeout: 5))
    }

    func testBackupReminderEnglishDarkDenied() {
        let app = backupReminderScreen(local: true, english: true, permission: "denied")
        XCTAssertEqual(app.staticTexts["app.theme.active"].value as? String, "dark")
        let toggle = app.switches["toggle.backup.reminder.enable"]
        toggle.tap()
        XCTAssertTrue(app.buttons["backup.reminder.settings"].waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "0")
        XCTAssertTrue(app.staticTexts["backup.reminder.authorization.failed"].label.contains("Notification permission"))
        saveScreenshot(named: "backup-notice-denied-en")
    }

    func testBackupReminderMissingRequestDoesNotRemainOn() {
        let app = backupReminderScreen(extra: ["-numi.test.dropBackup", "YES"])
        let toggle = app.switches["toggle.backup.reminder.enable"]
        toggle.tap()
        let retry = app.buttons["backup.reminder.retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "0")
        app.scrollViews["scroll.settingsCategory.notifications"].swipeUp()
        retry.tap()
        XCTAssertTrue(app.staticTexts["backup.reminder.schedule.failed"].waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "0")
    }

    private func backupScreen(english: Bool = false, pro: Bool = true) -> XCUIApplication {
        var arguments = ["-app.privacy.lockEnabled", "NO"]
        if english { arguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"] }
        let app = launchApp(languageCode: english ? "en" : "zh-Hans",
                            mode: english ? "dark" : "light", arguments: arguments)
        app.buttons["tab.settings"].tap()
        if pro { app.buttons["settings.debugProToggle"].tap() }
        openDataManagement(in: app)
        app.buttons["settings.backup"].tap()
        let page = app.scrollViews["scroll.backupManagement"]
        XCTAssertTrue(page.waitForExistence(timeout: 5))
        let toggle = app.switches["backup.auto.toggle"]
        for _ in 0..<3 where !toggle.isHittable { page.swipeUp() }
        XCTAssertTrue(toggle.waitForExistence(timeout: 4))
        return app
    }

    private func startLocalCopies(_ app: XCUIApplication) {
        app.switches["backup.auto.toggle"].tap()
        let start = app.buttons["backup.auto.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 4))
        for key in ["backup.auto.new", "backup.auto.repeat"] {
            let field = app.secureTextFields[key]
            field.tap()
            field.typeText("TestCopy16")
        }
        start.tap()
        XCTAssertTrue(app.buttons["backup.auto.now"].waitForExistence(timeout: 8))
    }

    func testAutomaticBackupSchedulePersistsAndPausesWithoutPro() {
        let app = backupScreen()
        startLocalCopies(app)
        let page = app.scrollViews["scroll.backupManagement"]
        page.swipeUp()
        let next = app.descendants(matching: .any)["backup.auto.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 4))
        let original = next.label
        let month = app.buttons["backup.auto.interval.30"]
        month.tap()
        XCTAssertTrue(month.isSelected)
        XCTAssertNotEqual(next.label, original)
        XCTAssertFalse(app.staticTexts["backup.auto.size"].firstMatch.label.isEmpty)
        XCTAssertEqual(app.buttons.matching(identifier: "backup.auto.share").count, 1)
        saveScreenshot(named: "automatic-schedule")
        app.terminate()

        let paused = backupScreen(english: true, pro: false)
        XCTAssertTrue(paused.staticTexts["backup.auto.paused"].waitForExistence(timeout: 5))
        XCTAssertFalse(paused.buttons["backup.auto.now"].exists)
        XCTAssertTrue(paused.buttons["backup.auto.share"].firstMatch.isEnabled)
        paused.terminate()

        let restored = backupScreen(english: true)
        let tab = restored.buttons["backup.auto.interval.30"]
        XCTAssertTrue(tab.waitForExistence(timeout: 4))
        XCTAssertTrue(tab.isSelected)
        restored.scrollViews["scroll.backupManagement"].swipeUp()
        XCTAssertEqual(restored.buttons.matching(identifier: "backup.auto.share").count, 1)
        saveScreenshot(named: "automatic-schedule-en")
        restored.switches["backup.auto.toggle"].tap()
        restored.buttons["backup.auto.stop"].tap()
        XCTAssertTrue(restored.buttons["backup.auto.share"].firstMatch.waitForExistence(timeout: 5))
    }

    func testAutomaticBackupEnglishDarkModeAndCancelDisable() {
        let app = backupScreen(english: true)
        XCTAssertEqual(app.staticTexts["app.theme.active"].value as? String, "dark")
        startLocalCopies(app)
        app.scrollViews["scroll.backupManagement"].swipeUp()
        let fortnight = app.buttons["backup.auto.interval.14"]
        fortnight.tap()
        XCTAssertTrue(fortnight.isSelected)
        XCTAssertEqual(app.buttons["backup.auto.now"].label, "Back up now")
        XCTAssertTrue(app.descendants(matching: .any)["backup.auto.next"].label.contains("Next due"))
        saveScreenshot(named: "automatic-dark")
        let toggle = app.switches["backup.auto.toggle"]
        toggle.tap()
        app.buttons["prompt.dismiss"].tap()
        XCTAssertEqual(toggle.value as? String, "1")
        XCTAssertTrue(fortnight.isSelected)
        toggle.tap()
        app.buttons["backup.auto.stop"].tap()
        let disabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: fortnight)
        wait(for: [disabled], timeout: 5)
        XCTAssertEqual(app.buttons.matching(identifier: "backup.auto.share").count, 1)
    }

    func testAutomaticBackupNowRotationConfirmationAndCancel() {
        let app = backupScreen()
        startLocalCopies(app)
        let page = app.scrollViews["scroll.backupManagement"]
        page.swipeUp()
        let now = app.buttons["backup.auto.now"]
        let count = app.staticTexts["backup.auto.count"]
        for target in [2, 3] {
            now.tap()
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH %@", String(target)), object: count)
            wait(for: [ready], timeout: 6)
        }
        let copies = app.buttons.matching(identifier: "backup.auto.share")
        XCTAssertEqual(copies.count, 3)
        now.tap()
        let confirm = app.buttons["backup.auto.rotate"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        saveScreenshot(named: "automatic-rotate")
        app.buttons["prompt.dismiss"].tap()
        XCTAssertEqual(copies.count, 3)
        now.tap()
        confirm.tap()
        XCTAssertTrue(app.staticTexts["已创建并验证本机副本"].waitForExistence(timeout: 5))
        XCTAssertEqual(copies.count, 3)
        app.switches["backup.auto.toggle"].tap()
        app.buttons["backup.auto.stop"].tap()
        let off = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: now)
        wait(for: [off], timeout: 5)
        app.switches["backup.auto.toggle"].tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 4))
        app.buttons["prompt.dismiss"].tap()
        XCTAssertFalse(app.buttons["backup.auto.start"].exists)
        XCTAssertEqual(copies.count, 3)
    }

    func testAutomaticBackupPersistsAfterDisableAndRequiresPassword() {
        let app = launchApp()
        XCTAssertTrue(app.scrollViews["scroll.transactionsHome"].waitForExistence(timeout: 5))
        tabButton("我的", in: app).tap()
        app.buttons["settings.debugProToggle"].tap()
        openDataManagement(in: app)
        app.buttons["settings.backup"].tap()
        let page = app.scrollViews["scroll.backupManagement"]
        XCTAssertTrue(page.waitForExistence(timeout: 5))
        page.swipeUp()
        let toggle = app.switches["backup.auto.toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 4))
        toggle.tap()
        let start = app.buttons["backup.auto.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 4))
        XCTAssertFalse(start.isEnabled)
        let secret = "Numi-2026"
        for key in ["backup.auto.new", "backup.auto.repeat"] {
            let field = app.secureTextFields[key]
            field.tap()
            field.typeText(secret)
        }
        XCTAssertTrue(start.isEnabled)
        start.tap()
        let share = app.buttons["backup.auto.share"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 8))
        toggle.tap()
        app.buttons["backup.auto.stop"].tap()
        page.swipeUp()
        let review = app.buttons["backup.auto.review"].firstMatch
        XCTAssertFalse(review.isEnabled)
        let password = app.secureTextFields["backup.auto.password"]
        password.tap()
        password.typeText(secret)
        review.tap()
        XCTAssertTrue(app.buttons["restore.review.replace"].waitForExistence(timeout: 5))
        app.buttons["restore.review.close"].tap()
        app.buttons["backup.auto.delete"].firstMatch.tap()
        app.buttons["prompt.confirm"].tap()
        let removed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: share)
        wait(for: [removed], timeout: 5)
    }

    func testBackupRestoreRequiresPasswordBeforeSelectingFile() {
        let app = launchApp()
        XCTAssertTrue(app.scrollViews["scroll.transactionsHome"].waitForExistence(timeout: 5))
        let settingsTab = tabButton("我的", in: app)
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 5))
        settingsTab.tap()
        openDataManagement(in: app)
        app.buttons["settings.backup"].tap()

        let restoreButton = app.buttons["backup.restore.selectFile"]
        XCTAssertTrue(restoreButton.waitForExistence(timeout: 5))
        XCTAssertFalse(restoreButton.isEnabled)
    }

    func testImportRecoveryRestoreIsDisabledWithoutSavedRecoveryPoint() {
        let app = launchApp()
        XCTAssertTrue(app.scrollViews["scroll.transactionsHome"].waitForExistence(timeout: 5))
        tabButton("我的", in: app).tap()
        openDataManagement(in: app)
        app.buttons["settings.importExport"].tap()

        let restoreButton = app.buttons["io.import.restorePrevious"]
        XCTAssertTrue(restoreButton.waitForExistence(timeout: 5))
        XCTAssertFalse(restoreButton.isEnabled)
    }

    private func statementApp(csv: String, english: Bool = false, retry: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["NUMI_UI_TEST_STORE_ID"] = uiTestStoreID
        app.launchEnvironment["NUMI_UI_TEST_STATEMENT"] = csv
        app.launchEnvironment["NUMI_UI_TEST_STATEMENT_RETRY"] = retry
        app.launchEnvironment["NUMI_UI_TEST_APP_LANGUAGE"] = english ? "en" : "zh-Hans"
        app.launchEnvironment["NUMI_UI_TEST_MODE"] = english ? "dark" : "light"
        app.launchArguments = ["-app.privacy.lockEnabled", "NO", "-app.privacy.hideAmounts", english ? "YES" : "NO"]
        app.launch()
        app.buttons["tab.settings"].tap()
        openDataManagement(in: app)
        app.buttons["settings.importExport"].tap()
        app.buttons["io.import.csv"].tap()
        let expected = retry == nil ? "statement.selected" : "statement.problem.reason"
        XCTAssertTrue(app.staticTexts[expected].waitForExistence(timeout: 5))
        return app
    }

    private let walletCSV = """
    交易明细
    交易时间,交易对方,交易类型,收/支,金额(元),当前状态,交易单号
    2026-12-08 09:20:00,街角咖啡,餐饮,支出,18.50,支付成功,100001
    2026-12-08 10:05:00,春日书店,购物,支出,35.90,支付成功,100002
    2026-12-08 11:20:00,手作集市,收款,收入,128.00,收款成功,100003
    2026-12-08 09:20:00,街角咖啡,餐饮,支出,18.50,支付成功,100001
    2026-12-09 09:15:00,春日书店,退款,收入,35.90,已退款￥35.90,100004
    2026-12-09 10:00:00,水果店,消费,支出,"1,25",支付成功,100005
    """

    private let disputedWalletCSV = """
    交易时间,交易对方,交易分类,收/支,金额,交易状态,交易订单号
    2026-12-08 09:20:00,街角咖啡,餐饮,支出,18.50,交易成功,A100001
    2026-12-08 09:20:00,街角咖啡,餐饮,支出,28.50,交易成功,A100001
    2026-12-08 10:05:00,春日书店,购物,支出,35.90,交易成功,A100002
    2026-12-08 10:05:00,春日书店,购物,支出,35.90,已部分退款￥5.90,A100002
    2026-12-08 11:20:00,手作集市,购物,支出,42.00,交易成功,A100003
    2026-12-08 11:20:00,手作集市,购物,支出,42,交易成功,A100003
    2026-12-09 10:20:00,果园,购物,支出,7.50,交易成功,A100004
    """

    func testStatementConflictFiltersPreserveSelection() {
        let app = statementApp(csv: disputedWalletCSV)
        app.buttons["statement.reviewConflicts"].tap()
        chooseCash(in: app)
        XCTAssertTrue(app.buttons["statement.filter.conflict"].isSelected)
        app.buttons["statement.tab.available"].tap()
        let total = app.staticTexts["statement.total.CNY.expense"]
        XCTAssertTrue(total.label.contains("49.50"))
        let review = app.buttons["statement.reviewConflicts"]
        XCTAssertTrue(review.label.contains("3"))
        saveScreenshot(named: "statement-warning")
        app.buttons["statement.row.6"].tap()
        XCTAssertTrue(total.label.contains("7.50"))
        review.tap()
        let skipped = app.descendants(matching: .any)
        XCTAssertTrue(skipped["statement.skip.2"].waitForExistence(timeout: 4))
        XCTAssertTrue(skipped["statement.skip.2"].label.contains("#3"))
        XCTAssertTrue(skipped["statement.skip.4"].label.contains("#5"))
        XCTAssertTrue(app.buttons["statement.filter.conflict"].isSelected)
        XCTAssertFalse(skipped["statement.skip.5"].exists)
        saveScreenshot(named: "statement-conflicts")
        app.buttons["statement.filter.refund"].tap()
        XCTAssertTrue(skipped["statement.skip.5"].label.contains("退款"))
        XCTAssertFalse(skipped["statement.skip.2"].exists)
        app.buttons["statement.filter.duplicate"].tap()
        XCTAssertTrue(skipped["statement.skip.7"].label.contains("重复"))
        app.buttons["statement.filter.all"].tap()
        XCTAssertTrue(skipped["statement.skip.2"].exists)
        app.buttons["statement.tab.available"].tap()
        XCTAssertFalse(app.buttons["statement.row.6"].isSelected)
        XCTAssertEqual(app.buttons["io.import.csv.confirm"].label, "导入 1 笔")
        XCTAssertTrue(total.label.contains("7.50"))
    }

    func testStatementConflictOnlyInEnglish() {
        let csv = disputedWalletCSV.split(separator: "\n").prefix(5).joined(separator: "\n")
        let app = statementApp(csv: csv, english: true)
        let confirm = app.buttons["io.import.csv.confirm"]
        XCTAssertFalse(confirm.isEnabled)
        XCTAssertFalse(app.buttons["statement.account.CNY"].exists)
        XCTAssertFalse(app.staticTexts["statement.total.CNY.expense"].exists)
        let skipped = app.descendants(matching: .any)
        let payment = skipped["statement.skip.4"]
        XCTAssertTrue(payment.label.contains("Compare with #5"))
        XCTAssertFalse(payment.label.contains("A100002") || payment.label.contains("35.90"))
        XCTAssertFalse(skipped["statement.skip.5"].label.contains("5.90"))
        saveScreenshot(named: "statement-conflicts-en")
        app.buttons["statement.filter.refund"].tap()
        XCTAssertFalse(payment.exists)
        XCTAssertFalse(confirm.isEnabled)
        app.buttons["statement.tab.available"].tap()
        app.buttons["statement.reviewConflicts"].tap()
        XCTAssertTrue(payment.waitForExistence(timeout: 4))
        XCTAssertFalse(confirm.isEnabled)
    }

    private let shiftedCSV = """
    交易时间,交易对方,收/支,交易状态,交易订单号,金额
    2026-12-08 09:20:00,小满花店,支出,交易成功,A123,1,234.56
    2026-12-08 10:20:00,街角咖啡,支出,交易成功,A124,18.50
    2026-12-08 11:20:00,A222333,支出,交易成功,87.65
    2026-12-08 11:25:00,春日书店,支出,已退款￥5.90,A126,5.90
    """

    func testStatementRepairAndFilterColumns() {
        let damaged = "账单明细\n交易时间,交易对方,收/支,交易状态,交易单号,金额,金额(元)\n" +
            "2026-12-08 09:20:00,小满花店,支出,交易成功,A123,50,80"
        let app = statementApp(csv: damaged, retry: shiftedCSV)
        XCTAssertTrue(app.staticTexts["statement.problem.reason"].label.contains("金额"))
        XCTAssertEqual(app.staticTexts["statement.problem.line"].label, "#2")
        XCTAssertFalse(app.buttons["io.import.csv.confirm"].exists)
        saveScreenshot(named: "statement-header")
        app.buttons["statement.problem.retry"].tap()
        let review = app.buttons["statement.reviewColumns"]
        XCTAssertTrue(review.waitForExistence(timeout: 5))
        chooseCash(in: app)
        XCTAssertTrue(app.staticTexts["statement.total.CNY.expense"].label.contains("18.50"))
        XCTAssertTrue(review.label.contains("2"))
        review.tap()
        let skipped = app.descendants(matching: .any)
        XCTAssertTrue(skipped["statement.skip.2"].waitForExistence(timeout: 4))
        XCTAssertFalse(skipped["statement.skip.2"].label.contains("小满花店"))
        XCTAssertFalse(skipped["statement.skip.4"].label.contains("A222333"))
        XCTAssertTrue(skipped["statement.skip.4"].label.contains("列数"))
        XCTAssertFalse(skipped["statement.skip.5"].exists)
        XCTAssertTrue(app.buttons["statement.filter.columns"].isSelected)
        saveScreenshot(named: "statement-columns")
        app.buttons["statement.filter.all"].tap()
        XCTAssertTrue(skipped["statement.skip.5"].exists)
        XCTAssertEqual(app.buttons["io.import.csv.confirm"].label, "导入 1 笔")
        app.buttons["statement.cancel"].tap()
        XCTAssertFalse(app.buttons["io.import.restorePrevious"].isEnabled)
    }

    func testStatementBrokenQuotesInEnglish() {
        let damaged = "type,amount,note\nexpense,18.50,\"Book\nshop\"\nexpense,\"87\"65,Private"
        let app = statementApp(csv: damaged, english: true, retry: shiftedCSV)
        XCTAssertTrue(app.staticTexts["statement.problem.reason"].label.contains("quotes"))
        XCTAssertEqual(app.staticTexts["statement.problem.line"].label, "#4")
        saveScreenshot(named: "statement-quotes-en")
        app.buttons["statement.problem.retry"].tap()
        XCTAssertTrue(app.buttons["statement.reviewColumns"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["statement.total.CNY.expense"].label, "••••")
        app.buttons["statement.reviewColumns"].tap()
        let row = app.descendants(matching: .any)["statement.skip.4"]
        XCTAssertTrue(row.waitForExistence(timeout: 4))
        XCTAssertFalse(row.label.contains("A222333") || row.label.contains("87.65"))
        XCTAssertFalse(app.buttons["io.import.csv.confirm"].isEnabled)
        saveScreenshot(named: "statement-columns-en")
    }

    private func chooseCash(in app: XCUIApplication) {
        let confirm = app.buttons["io.import.csv.confirm"]
        XCTAssertFalse(confirm.isEnabled)
        app.buttons["statement.account.CNY"].tap()
        app.buttons["现金"].firstMatch.tap()
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: confirm)
        wait(for: [ready], timeout: 6)
    }

    func testWalletLinkRefundAndUndo() {
        let header = "交易时间,交易对方,交易类型,收/支,金额(元),当前状态,交易单号"
        let original = statementApp(csv: header + "\n2026-12-08 09:20:00,街角咖啡,餐饮,支出,18.50,支付成功,100001")
        chooseCash(in: original)
        original.buttons["io.import.csv.confirm"].tap()
        XCTAssertTrue(original.buttons["io.import.restorePrevious"].waitForExistence(timeout: 6))
        original.terminate()
        let app = statementApp(csv: """
        交易时间,交易对方,交易类型,收/支,金额(元),交易状态,交易订单号
        2026-12-08 09:20:32,街角咖啡,餐饮,支出,18.50,交易成功,200001
        2026-12-08 10:21:12,街角咖啡,退款,收入,5,退款成功,200002
        """)
        let submit = app.buttons["io.import.csv.confirm"]
        let link = app.buttons["statement.link.2"]
        let refund = app.buttons["statement.link.3"]
        func selectAccount() {
            app.buttons["statement.account.CNY"].tap()
            app.buttons["现金"].firstMatch.tap()
            XCTAssertTrue(link.waitForExistence(timeout: 6))
        }
        selectAccount()
        XCTAssertFalse(submit.isEnabled)
        app.buttons["statement.row.2"].tap()
        XCTAssertTrue(submit.isEnabled)
        link.tap()
        XCTAssertTrue(link.isSelected)
        XCTAssertFalse(app.buttons["statement.row.2"].isSelected)
        if !refund.isHittable { app.scrollViews["scroll.csvImportReview"].swipeUp() }
        refund.tap()
        XCTAssertEqual(submit.label, "确认 2 笔")
        saveScreenshot(named: "wallet-link")
        submit.tap()
        let undo = app.buttons["io.import.restorePrevious"]
        XCTAssertTrue(undo.waitForExistence(timeout: 8))
        app.buttons["io.import.csv"].tap()
        XCTAssertTrue(app.staticTexts["statement.selected"].waitForExistence(timeout: 6))
        XCTAssertFalse(submit.isEnabled)
        XCTAssertFalse(link.exists)
        app.buttons["statement.cancel"].tap()
        undo.tap()
        let replace = app.buttons["restore.review.replace"]
        XCTAssertTrue(replace.waitForExistence(timeout: 6))
        replace.tap()
        XCTAssertTrue(undo.waitForExistence(timeout: 6))
        app.buttons["io.import.csv"].tap()
        XCTAssertTrue(app.staticTexts["statement.selected"].waitForExistence(timeout: 6))
        selectAccount()
        XCTAssertTrue(refund.exists)
    }

    func testStatementWalletSelectionImportAndUndo() {
        let app = statementApp(csv: walletCSV)
        let confirm = app.buttons["io.import.csv.confirm"]
        let total = app.staticTexts["statement.total.CNY.expense"]
        XCTAssertTrue(total.label.contains("54.40"))
        XCTAssertTrue(app.staticTexts["statement.total.CNY.income"].label.contains("128.00"))
        chooseCash(in: app)
        saveScreenshot(named: "statement-review")
        app.buttons["statement.row.3"].tap()
        XCTAssertTrue(total.label.contains("35.90"))
        XCTAssertEqual(confirm.label, "导入 2 笔")
        app.buttons["statement.clear"].tap()
        XCTAssertFalse(confirm.isEnabled)
        app.buttons["statement.reset"].tap()
        XCTAssertEqual(confirm.label, "导入 3 笔")
        app.buttons["statement.row.4"].tap()
        XCTAssertTrue(total.label.contains("18.50"))
        confirm.tap()
        let restore = app.buttons["io.import.restorePrevious"]
        XCTAssertTrue(restore.waitForExistence(timeout: 5))
        XCTAssertTrue(restore.isEnabled)
        app.buttons["io.import.csv"].tap()
        XCTAssertTrue(app.buttons["statement.row.4"].waitForExistence(timeout: 5))
        chooseCash(in: app)
        XCTAssertEqual(confirm.label, "导入 1 笔")
        XCTAssertTrue(total.label.contains("35.90"))
        app.buttons["statement.cancel"].tap()
        restore.tap()
        let replace = app.buttons["restore.review.replace"]
        XCTAssertTrue(replace.waitForExistence(timeout: 5))
        replace.tap()
        XCTAssertTrue(restore.waitForExistence(timeout: 5))
        XCTAssertFalse(restore.isEnabled)
        app.buttons["io.import.csv"].tap()
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        XCTAssertEqual(confirm.label, "导入 3 笔")
        XCTAssertTrue(total.label.contains("54.40"))
    }

    func testStatementPrivacyAndSkipExplanationsInEnglish() {
        let app = statementApp(csv: walletCSV, english: true)
        XCTAssertEqual(app.staticTexts["statement.total.CNY.expense"].label, "••••")
        XCTAssertTrue(app.buttons["statement.row.3"].label.contains("••••"))
        app.buttons["statement.tab.skipped"].tap()
        let skipped = app.descendants(matching: .any)
        XCTAssertTrue(skipped["statement.skip.6"].waitForExistence(timeout: 4))
        XCTAssertTrue(skipped["statement.skip.6"].label.contains("Duplicate"))
        XCTAssertFalse(skipped["statement.skip.6"].label.contains("18.50"))
        XCTAssertTrue(skipped["statement.skip.7"].label.contains("Refund"))
        XCTAssertFalse(skipped["statement.skip.7"].label.contains("35.90"))
        XCTAssertTrue(skipped["statement.skip.8"].label.contains("amount"))
        saveScreenshot(named: "statement-skipped-en")
        app.buttons["statement.cancel"].tap()
        XCTAssertFalse(app.buttons["io.import.restorePrevious"].isEnabled)
    }

    func testStatementSelectBeyondTwentyAndExplicitSimilar() {
        let csv = "type,amount,note\nexpense,8,Coffee\nexpense,8,Coffee\n" +
            (1...22).map { "expense,\($0),Book \($0)" }.joined(separator: "\n")
        let app = statementApp(csv: csv)
        let confirm = app.buttons["io.import.csv.confirm"]
        chooseCash(in: app)
        XCTAssertEqual(confirm.label, "导入 23 笔")
        let similar = app.buttons["statement.row.3"]
        XCTAssertFalse(similar.isSelected)
        similar.tap()
        XCTAssertEqual(confirm.label, "导入 24 笔")
        app.buttons["statement.clear"].tap()
        let last = app.buttons["statement.row.25"]
        for _ in 0..<6 where !last.isHittable { app.scrollViews["scroll.csvImportReview"].swipeUp() }
        XCTAssertTrue(last.isHittable)
        last.tap()
        XCTAssertTrue(last.isSelected)
        XCTAssertEqual(confirm.label, "导入 1 笔")
        saveScreenshot(named: "statement-last")
        app.buttons["statement.cancel"].tap()
        XCTAssertFalse(app.buttons["io.import.restorePrevious"].isEnabled)
    }

    // Opt in via scripts/verify_statement_picker.py. The app receives no injected statement.
    func testStatementSystemPicker() throws {
        guard let folder = ProcessInfo.processInfo.environment["NUMI_PICKER_FIXTURES"],
              folder.hasPrefix("NumiQA-") else { throw XCTSkip("Run scripts/verify_statement_picker.py on a simulator") }
        let app = launchApp(arguments: ["-app.privacy.lockEnabled", "NO", "-app.privacy.hideAmounts", "NO"])
        XCTAssertTrue(app.scrollViews["scroll.transactionsHome"].waitForExistence(timeout: 12))
        let settings = app.buttons["tab.settings"]
        settings.tap()
        if !app.scrollViews["scroll.settingsHome"].waitForExistence(timeout: 4), !settings.isSelected {
            settings.tap()
        }
        openDataManagement(in: app)
        app.buttons["settings.importExport"].tap()
        let open = app.buttons["io.import.csv"]
        let tabs = app.tabBars["DOC.browsingModeTabBar"]
        let restore = app.buttons["io.import.restorePrevious"]
        func item(_ name: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        }
        func pick(_ name: String) {
            XCTAssertTrue(tabs.waitForExistence(timeout: 15))
            let browse = tabs.buttons.element(boundBy: 2)
            if !browse.isSelected { browse.tap() }
            let target = item(name + "-" + folder.dropFirst("NumiQA-".count))
            if !target.waitForExistence(timeout: 1) {
                let local = app.cells.matching(NSPredicate(format: "identifier BEGINSWITH 'DOC.sidebar.item.' AND label CONTAINS 'iPhone'")).firstMatch
                let directory = item(folder)
                if !directory.exists && !local.exists { browse.tap() }
                if local.waitForExistence(timeout: 1) { local.tap() }
                XCTAssertTrue(directory.waitForExistence(timeout: 5))
                directory.tap()
            }
            XCTAssertTrue(target.waitForExistence(timeout: 5))
            if name == "NumiEmpty" { saveScreenshot(named: "statement-picker") }
            target.tap()
        }

        open.tap()
        XCTAssertTrue(tabs.waitForExistence(timeout: 15))
        app.navigationBars.buttons.matching(NSPredicate(format: "label IN %@", ["取消", "Cancel", "キャンセル"])).firstMatch.tap()
        XCTAssertFalse(restore.isEnabled)
        open.tap()
        pick("NumiEmpty")
        XCTAssertTrue(app.staticTexts["statement.problem.reason"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["statement.problem.reason"].label, "没有交易记录")
        saveScreenshot(named: "statement-empty")
        app.buttons["statement.problem.retry"].tap()
        pick("NumiAlipay")
        let source = app.staticTexts["statement.source"]
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        XCTAssertEqual(source.label, "支付宝 · CSV · 1 条记录")
        let total = app.staticTexts["statement.total.CNY.expense"]
        XCTAssertTrue(total.label.contains("18.50"))
        XCTAssertTrue(app.buttons["statement.row.2"].label.contains("小满花店"))
        chooseCash(in: app)
        saveScreenshot(named: "statement-alipay")
        let confirm = app.buttons["io.import.csv.confirm"]
        confirm.tap()
        XCTAssertTrue(restore.waitForExistence(timeout: 5))
        XCTAssertTrue(restore.isEnabled)

        open.tap()
        pick("NumiRepeat")
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        XCTAssertEqual(source.label, "支付宝 · XLSX · 1 条记录")
        app.buttons["statement.account.CNY"].tap()
        app.buttons["现金"].firstMatch.tap()
        let duplicate = app.descendants(matching: .any)["statement.skip.2"]
        let matched = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS '重复'"), object: duplicate)
        wait(for: [matched], timeout: 5)
        XCTAssertFalse(confirm.isEnabled)
        saveScreenshot(named: "statement-repeat")
        app.buttons["statement.cancel"].tap()

        open.tap()
        pick("NumiWeChat")
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        XCTAssertEqual(source.label, "微信支付 · CSV · 1 条记录")
        chooseCash(in: app)
        XCTAssertTrue(total.label.contains("18.50"))
        saveScreenshot(named: "statement-wechat")
        app.buttons["statement.cancel"].tap()
        restore.tap()
        let replace = app.buttons["restore.review.replace"]
        XCTAssertTrue(replace.waitForExistence(timeout: 5))
        replace.tap()
        XCTAssertTrue(restore.waitForExistence(timeout: 5))
        XCTAssertFalse(restore.isEnabled)
    }

    func testCSVImportEntryIsReachable() {
        let app = launchApp()
        tabButton("我的", in: app).tap()
        openDataManagement(in: app)
        app.buttons["settings.importExport"].tap()

        XCTAssertTrue(app.buttons["io.import.csv"].waitForExistence(timeout: 5))
    }

    func testDataManagementExportAndImportEntriesAreReachable() {
        let app = launchApp()
        tabButton("我的", in: app).tap()
        openDataManagement(in: app)
        app.buttons["settings.importExport"].tap()

        XCTAssertTrue(app.buttons["io.export.json"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["io.export.csv"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["io.import.json"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["io.import.csv"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["io.import.restorePrevious"].waitForExistence(timeout: 5))
    }

    func testPicnicPaletteGallery() {
        func capture(_ name: String) {
            // Tab selection updates before the crossfade, spring and illustration have settled.
            // Leave animations enabled, then sample the stationary page for visual comparisons.
            Thread.sleep(forTimeInterval: 0.75)
            saveScreenshot(named: name)
        }
        for theme in ["default", "brandWarm", "ocean", "iris"] {
            for mode in ["light", "dark"] {
                // Appearance seeds are intentionally consumed once per isolated store.
                uiTestStoreID = UUID().uuidString
                let app = launchApp(seedProfile: "screenshot_showcase", theme: theme, mode: mode)
                let appearance = app.staticTexts["app.theme.active"]
                XCTAssertTrue(appearance.waitForExistence(timeout: 6))
                XCTAssertEqual(appearance.label, theme)
                XCTAssertEqual(appearance.value as? String, mode)
                let prefix = "palette-\(theme)-\(mode)-"
                for tab in ["transactions", "insights", "plans", "settings"] {
                    let button = app.buttons["tab." + tab]
                    if tab != "transactions" { button.tap() }
                    XCTAssertTrue(button.isSelected)
                    XCTAssertEqual(appearance.value as? String, mode)
                    capture(prefix + tab)
                }
                tapAddRecord(in: app)
                let category = categoryButton("餐饮", in: app)
                XCTAssertTrue(category.waitForExistence(timeout: 5))
                capture(prefix + "categories")
                category.tap()
                XCTAssertTrue(app.buttons["keypad.1"].waitForExistence(timeout: 5))
                capture(prefix + "editor")
                app.terminate()
            }
        }
    }

    func testCaptureScreenshotShowcaseGallery() throws {
        let app = launchApp(seedProfile: "screenshot_showcase", theme: "default", mode: "light")

        XCTAssertTrue(app.staticTexts["summary.home.expense.value"].waitForExistence(timeout: 5))
        saveScreenshot(named: "01-transactions-home")

        app.buttons["action.openTransactionSearch"].tap()
        XCTAssertTrue(transactionSearchField(in: app).waitForExistence(timeout: 5))
        saveScreenshot(named: "02-transactions-search")
        app.buttons["action.closeTransactionSearch"].tap()

        let housingRecord = recordElement("住房", in: app)
        XCTAssertTrue(housingRecord.waitForExistence(timeout: 5))
        housingRecord.tap()
        XCTAssertTrue(app.scrollViews["page.recordDetail"].waitForExistence(timeout: 5))
        saveScreenshot(named: "03-record-detail")
        app.buttons["action.closeRecordDetail"].tap()
        let home = app.scrollViews["scroll.transactionsHome"]
        XCTAssertTrue(home.waitForExistence(timeout: 5))
        if !tabButton("洞悉", in: app).isHittable { home.swipeDown() }
        assertBottomBarVisible(in: app)
        tabButton("洞悉", in: app).tap()
        XCTAssertTrue(app.staticTexts["¥3,066.50"].waitForExistence(timeout: 5))
        saveScreenshot(named: "04-insights")

        tabButton("计划", in: app).tap()
        XCTAssertTrue(app.otherElements["plans.hero.monthBudget"].waitForExistence(timeout: 5))
        saveScreenshot(named: "05-plans")

        tabButton("我的", in: app).tap()
        XCTAssertTrue(app.buttons["settings.category.dataManagement"].waitForExistence(timeout: 5))
        saveScreenshot(named: "06-settings")

        openDataManagement(in: app)
        app.buttons["settings.accounts"].tap()
        XCTAssertTrue(app.scrollViews["scroll.accountManagement"].waitForExistence(timeout: 5))
        saveScreenshot(named: "07-accounts")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["settings.categories"].waitForExistence(timeout: 5))
        app.buttons["settings.categories"].tap()
        XCTAssertTrue(app.scrollViews["scroll.categoryManagement"].waitForExistence(timeout: 5))
        saveScreenshot(named: "08-categories-expense")

        let incomeButton = app.buttons["categoryKind.income"]
        XCTAssertTrue(incomeButton.waitForExistence(timeout: 5))
        incomeButton.tap()
        saveScreenshot(named: "09-categories-income")
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        assertBottomBarVisible(in: app)
        tabButton("明细", in: app).tap()
        tapAddRecord(in: app)
        XCTAssertTrue(categoryButton("餐饮", in: app).waitForExistence(timeout: 5))
        saveScreenshot(named: "10-add-record")
    }

    func testPrivacyShieldClosesProfileEditorWithoutSaving() {
        let app = launchApp(arguments: ["-app.privacy.autoBlur", "YES"])
        app.buttons["tab.settings"].tap()
        let profile = app.buttons["settings.profile"]
        XCTAssertTrue(profile.waitForExistence(timeout: 5))
        profile.tap()
        let name = app.textFields["settings.profile.nickname"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Draft")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(profile.waitForExistence(timeout: 6))
        XCTAssertFalse(name.exists)
        XCTAssertFalse(profile.label.contains("Draft"))
    }

    func testProfilePersistsAfterRelaunch() {
        let app = launchApp()
        app.buttons["tab.settings"].tap()
        let profile = app.buttons["settings.profile"]
        XCTAssertTrue(profile.waitForExistence(timeout: 5))
        profile.tap()
        let avatar = app.buttons["settings.profile.avatar.ledger"]
        XCTAssertTrue(avatar.waitForExistence(timeout: 5))
        avatar.tap()
        let name = app.textFields["settings.profile.nickname"]
        name.tap()
        name.typeText("Mochi")
        app.buttons["settings.profile.save"].tap()
        XCTAssertTrue(profile.waitForExistence(timeout: 5))
        app.terminate()
        let relaunched = launchApp()
        relaunched.buttons["tab.settings"].tap()
        let restored = relaunched.buttons["settings.profile"]
        XCTAssertTrue(restored.waitForExistence(timeout: 5))
        XCTAssertTrue(restored.label.contains("Mochi"))
        saveScreenshot(named: "profile-persisted")
        restored.tap()
        let selection = relaunched.buttons["settings.profile.avatar.ledger"]
        XCTAssertTrue(selection.waitForExistence(timeout: 5))
        XCTAssertTrue(selection.isSelected)
    }

    func testSettingsSearchOpensLocalizedThemeEntry() {
        let app = launchApp(languageCode: "en")
        app.buttons["tab.settings"].tap()
        let search = app.buttons["settings.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        let field = app.textFields["settings.search.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("theme")
        let destination = app.buttons["settings.theme"]
        XCTAssertTrue(destination.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["button.addRecord"].isHittable)
        saveScreenshot(named: "profile-search")
        destination.tap()
        XCTAssertTrue(app.scrollViews["scroll.themeSelection"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["button.addRecord"].isHittable)
        app.navigationBars.buttons.firstMatch.tap()
        let cancel = app.buttons["settings.search.cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.tap()
        XCTAssertTrue(app.buttons["button.addRecord"].waitForExistence(timeout: 5))
    }

    func testSettingsDisplaysMembershipStatusCard() {
        let app = launchApp(seedProfile: "screenshot_showcase")

        let settingsTab = tabButton("我的", in: app)
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 5))
        settingsTab.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts["我的"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["setting.title"].exists)
        let membershipCard = app.descendants(matching: .any)["settings.membership"]
        XCTAssertTrue(membershipCard.waitForExistence(timeout: 5))
        saveScreenshot(named: "settings-membership-status")
    }

    func testSettingsDebugEntryCanEnableProMembership() {
        let app = launchApp()
        tabButton("我的", in: app).tap()

        let debugToggle = app.buttons["settings.debugProToggle"]
        XCTAssertTrue(debugToggle.waitForExistence(timeout: 5))
        debugToggle.tap()

        XCTAssertTrue(debugToggle.label.contains("关闭测试 Pro 会员"))
        XCTAssertTrue(app.buttons["settings.membership"].label.contains("Pro 已激活"))
    }

    func testMembershipBenefitsDisplaysDetails() {
        let app = launchApp(theme: "default", mode: "light")
        app.buttons["tab.settings"].tap()
        app.buttons["settings.membership"].tap()
        XCTAssertTrue(app.staticTexts["membership.details.title"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["membership.example.unlimitedOrganization"].isHittable)
        for id in ["ledgers", "accounts", "subscriptions", "installments", "premiumThemes", "insightsReport",
                   "encryptedBackup", "multiCurrency", "cloudSync", "aiQuickRecord"] {
            let row = app.descendants(matching: .any)["membership.comparison." + id]
            XCTAssertTrue(row.isHittable, "Expected visible benefit: " + id)
        }
        saveScreenshot(named: "pro-benefits-first")
        let monthly = app.buttons["membership.plan.monthlyPro"]
        let yearly = app.buttons["membership.plan.yearlyPro"]
        let lifetime = app.buttons["membership.plan.lifetimePro"]
        XCTAssertTrue(yearly.isSelected)
        XCTAssertTrue(app.buttons["membership.restore"].exists)
        XCTAssertTrue(app.buttons["membership.purchase"].exists)
        monthly.tap()
        XCTAssertTrue(monthly.isSelected)
        lifetime.tap()
        XCTAssertTrue(lifetime.isSelected)
        yearly.tap()
        XCTAssertTrue(yearly.isSelected)
        saveScreenshot(named: "pro-membership")
        for id in ["unlimitedOrganization", "scheduledBills", "multiCurrency", "cloudSync",
                   "aiQuickRecord", "premiumThemes", "encryptedBackup"] {
            app.buttons["membership.page." + id].tap()
            let entry = app.buttons["membership.example." + id]
            XCTAssertTrue(entry.waitForExistence(timeout: 5))
            entry.tap()
            XCTAssertTrue(app.staticTexts["membership.demo." + id].waitForExistence(timeout: 5))
            saveScreenshot(named: "pro-example-" + id.lowercased())
            app.buttons["membership.demo.close"].tap()
        }
        XCTAssertFalse(app.staticTexts["功能预览 · 不含在 Pro 中"].exists)
    }

    func testMembershipCarouselAdvancesAndSwipes() {
        let app = launchApp(theme: "default", mode: "light")
        app.buttons["tab.settings"].tap()
        app.buttons["settings.membership"].tap()
        let first = app.buttons["membership.page.unlimitedOrganization"]
        let second = app.buttons["membership.page.scheduledBills"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(first.isSelected)
        let selected = NSPredicate(format: "isSelected == true")
        wait(for: [XCTNSPredicateExpectation(predicate: selected, object: second)], timeout: 10)
        saveScreenshot(named: "pro-benefits-second")
        app.buttons["membership.example.scheduledBills"].swipeRight()
        wait(for: [XCTNSPredicateExpectation(predicate: selected, object: first)], timeout: 4)
        XCTAssertTrue(app.buttons["membership.example.unlimitedOrganization"].isHittable)
        app.buttons["membership.example.unlimitedOrganization"].swipeLeft()
        wait(for: [XCTNSPredicateExpectation(predicate: selected, object: second)], timeout: 4)
        XCTAssertTrue(app.buttons["membership.example.scheduledBills"].isHittable)
    }

    func testPicnicActivatedProPass() {
        let app = launchApp(theme: "iris", mode: "dark")
        app.buttons["tab.settings"].tap()
        app.buttons["settings.debugProToggle"].tap()
        app.buttons["settings.membership"].tap()
        XCTAssertTrue(app.staticTexts["membership.details.title"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["membership.page.encryptedBackup"].exists)
        XCTAssertFalse(app.buttons["membership.plan.yearlyPro"].exists)
        XCTAssertFalse(app.buttons["membership.purchase"].exists)
        XCTAssertTrue(app.buttons["membership.restore"].exists)
        saveScreenshot(named: "pro-activated")
    }

    func testManualRatePersistsOfflineAndAppliesOnlyToNewRecords() {
        let arguments = ["-app.currency.autoUpdate", "NO", "-app.currency.default", "CNY", "-app.privacy.hideAmounts", "NO"]
        let app = launchApp(theme: "default", mode: "light", arguments: arguments)
        app.buttons["tab.settings"].tap()
        openDataManagement(in: app)
        app.buttons["settings.currency"].tap()
        let manual = app.buttons["currency.manualRate"]
        XCTAssertTrue(manual.waitForExistence(timeout: 5))
        manual.tap()
        let input = app.textFields["input.currencyManualRate"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        input.typeText("0.125")
        app.buttons["currency.manualSave"].tap()
        XCTAssertTrue(manual.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["currency.manualActive"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.switches["toggle.currency.auto.update"].value as? String, "0")
        app.terminate()
        let reopened = launchApp(seedProfile: "foreign_expense", arguments: arguments)
        let row = recordElement("餐饮", in: reopened)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let converted = reopened.staticTexts["detail.convertedAmount"]
        XCTAssertTrue(converted.waitForExistence(timeout: 5))
        XCTAssertTrue(converted.label.contains("100.00"))
        XCTAssertTrue(reopened.staticTexts["detail.conversionSource"].label.contains("汇率"))
        saveScreenshot(named: "fx-history")
    }

    func testPicnicProCurrencyContext() {
        let app = launchApp(theme: "default", mode: "light")
        app.buttons["tab.settings"].tap()
        openDataManagement(in: app)
        app.buttons["settings.currency"].tap()
        let toggle = app.switches["toggle.currency.auto.update"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.tap()
        XCTAssertTrue(app.staticTexts["membership.details.title"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["membership.page.multiCurrency"].isSelected)
        XCTAssertTrue(app.buttons["membership.example.multiCurrency"].isHittable)
        saveScreenshot(named: "pro-currency-context")
        app.buttons["取消"].tap()
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "0")
    }

    func testPicnicProAIContext() {
        let app = launchApp(arguments: ["-app.ai.claudeAPIKey", "", "-app.ai.qwenAPIKey", "", "-app.ai.deepseekAPIKey", ""])
        tapAddRecord(in: app)
        openEntryModes(in: app)
        let quickRecord = app.buttons["action.aiQuickRecord"]
        XCTAssertTrue(quickRecord.waitForExistence(timeout: 5))
        quickRecord.tap()
        let input = app.textViews["input.aiQuickRecordPrompt"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        input.typeText("Lunch 18")
        app.buttons["action.submitAIQuickRecord"].tap()
        XCTAssertTrue(app.staticTexts["membership.details.title"].waitForExistence(timeout: 7))
        XCTAssertTrue(app.buttons["membership.page.aiQuickRecord"].isSelected)
        XCTAssertTrue(app.buttons["membership.example.aiQuickRecord"].isHittable)
        saveScreenshot(named: "pro-ai-context")
    }

    func testPicnicSyncSwitchOpensContextualPassWithoutEnablingSync() {
        let app = launchApp(theme: "ocean", mode: "dark")
        app.buttons["tab.settings"].tap()
        openDataManagement(in: app)
        app.buttons["settings.sync"].tap()
        let toggle = app.switches["toggle.sync.enable"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "0")
        toggle.tap()
        XCTAssertTrue(app.staticTexts["membership.details.title"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["升级 Pro，即可通过 iCloud 在设备间同步账本。"].exists)
        XCTAssertTrue(app.buttons["membership.page.cloudSync"].isSelected)
        XCTAssertTrue(app.buttons["membership.example.cloudSync"].isHittable)
        saveScreenshot(named: "pro-sync-context")
        app.buttons["取消"].tap()
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "0")
    }

    private func assertProColumns(in app: XCUIApplication) {
        let free = app.staticTexts["membership.column.free"]
        let pro = app.staticTexts["membership.column.pro"]
        XCTAssertTrue(free.waitForExistence(timeout: 4))
        XCTAssertTrue(pro.exists)
        XCTAssertLessThan(free.frame.midX, pro.frame.midX)
        XCTAssertEqual(free.frame.midY, pro.frame.midY, accuracy: 3)
        let plans = ["monthlyPro", "yearlyPro", "lifetimePro"].map { app.buttons["membership.plan." + $0].frame }
        XCTAssertLessThan(plans[0].midX, plans[1].midX)
        XCTAssertLessThan(plans[1].midX, plans[2].midX)
        XCTAssertEqual(plans[0].midY, plans[2].midY, accuracy: 2)
    }

    func testPicnicEnglishProLayout() {
        let app = launchApp(languageCode: "en", theme: "default", mode: "light")
        app.buttons["tab.settings"].tap()
        app.buttons["settings.membership"].tap()
        XCTAssertTrue(app.staticTexts["membership.details.title"].waitForExistence(timeout: 5))
        assertProColumns(in: app)
        for id in ["multiCurrency", "cloudSync", "aiQuickRecord"] {
            let row = app.descendants(matching: .any)["membership.comparison." + id]
            XCTAssertTrue(row.isHittable)
            XCTAssertTrue(row.label.hasSuffix("Pro Included"))
        }
        saveScreenshot(named: "pro-english")
    }

    func testPicnicLargeTextProPass() {
        let app = launchApp(languageCode: "en", theme: "ocean", mode: "dark",
                            arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"])
        app.buttons["tab.settings"].tap()
        app.buttons["settings.membership"].tap()

        XCTAssertTrue(app.staticTexts["membership.details.title"].waitForExistence(timeout: 5))
        assertProColumns(in: app)
        saveScreenshot(named: "pro-large-text")
        let plan = app.buttons["membership.plan.monthlyPro"]
        for _ in 0..<5 where !plan.isHittable { app.swipeUp() }
        XCTAssertTrue(plan.isHittable)
        plan.tap()
        XCTAssertTrue(plan.isSelected)
        saveScreenshot(named: "pro-large-plans")
    }

    private func launchApp(
        seedProfile: String? = nil,
        languageCode: String? = "zh-Hans",
        theme: String? = nil,
        mode: String? = nil,
        arguments: [String] = [],
        receiptFixture: Bool = false
    ) -> XCUIApplication {
        let app = XCUIApplication()
        if receiptFixture { app.launchEnvironment["NUMI_UI_TEST_RECEIPT"] = "1" }
        app.launchArguments += arguments
        app.launchEnvironment["NUMI_UI_TEST_THEME"] = theme
        app.launchEnvironment["NUMI_UI_TEST_MODE"] = mode
        app.launchEnvironment["NUMI_UI_TEST_STORE_ID"] = uiTestStoreID
        if let languageCode {
            app.launchEnvironment["NUMI_UI_TEST_APP_LANGUAGE"] = languageCode
        }
        if let seedProfile {
            app.launchEnvironment["NUMI_SEED_PROFILE"] = seedProfile
            app.launchEnvironment["NUMI_SEED_RESET"] = "1"
        }
        app.launch()
        return app
    }

    private func saveScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func clearEditingNote(in app: XCUIApplication) {
        XCTAssertTrue(app.buttons["action.keyboardSubmitRecord"].waitForExistence(timeout: 5))
        let clearNote = app.buttons["action.clearEditRecordNote"]
        XCTAssertTrue(clearNote.isHittable)
        clearNote.tap()
        let cleared = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: clearNote)
        wait(for: [cleared], timeout: 3)
    }

    private func addFoodExpense(in app: XCUIApplication) {
        addExpense(in: app, categoryName: "餐饮", amountDigits: ["1", "2"])
    }

    private func addExpense(
        in app: XCUIApplication,
        categoryName: String,
        amountDigits: [String],
        note: String? = nil,
        accountName: String? = nil,
        dateShortcut: String? = nil
    ) {
        tapAddRecord(in: app)
        XCTAssertTrue(categoryButton(categoryName, in: app).waitForExistence(timeout: 5))

        categoryButton(categoryName, in: app).tap()
        XCTAssertTrue(app.buttons["keypad.0"].waitForExistence(timeout: 5))
        for digit in amountDigits {
            app.buttons["keypad.\(digit)"].tap()
        }
        if let accountName {
            app.buttons["picker.inlineRecordAccount"].tap()
            let accountButton = accountButton(accountName, in: app)
            XCTAssertTrue(accountButton.waitForExistence(timeout: 5))
            accountButton.tap()
        }
        if let dateShortcut {
            applyDateShortcut(dateShortcut, in: app)
        }
        if let note {
            let noteField = app.textFields["input.inlineRecordNote"]
            XCTAssertTrue(noteField.waitForExistence(timeout: 5))
            noteField.tap()
            noteField.typeText(note)
        }
        if app.buttons["action.keyboardSubmitRecord"].exists {
            app.buttons["action.keyboardSubmitRecord"].tap()
        } else {
            app.buttons["action.submitRecord"].tap()
        }
    }

    private func XCTAssertSavedFoodExpenseExists(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let savedRecord = recordElement("餐饮", in: app)
        XCTAssertTrue(savedRecord.waitForExistence(timeout: 5), file: file, line: line)
        let amount = recordAmountElement("餐饮", in: app)
        XCTAssertTrue(amount.waitForExistence(timeout: 5), file: file, line: line)
    }

    private func openEntryModes(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons["entry.modes"]
        XCTAssertTrue(button.waitForExistence(timeout: 5), file: file, line: line)
        button.tap()
        XCTAssertTrue(app.buttons["entry.manual"].waitForExistence(timeout: 5), file: file, line: line)
    }

    private func tapAddRecord(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let floatingButton = app.buttons["button.addRecord"]
        if floatingButton.waitForExistence(timeout: 2) {
            floatingButton.tap()
            return
        }

        let emptyButton = app.buttons["home.empty.primaryAction"]
        XCTAssertTrue(emptyButton.waitForExistence(timeout: 5), file: file, line: line)
        emptyButton.tap()
    }

    private func applyDateShortcut(_ title: String, in app: XCUIApplication) {
        let shortcut = app.buttons["keypad.openDatePicker"]
        XCTAssertTrue(shortcut.waitForExistence(timeout: 5))
        shortcut.tap()
        let day = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'dateShortcut.' AND label == %@", title)).firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        day.tap()
        XCTAssertTrue(day.isSelected)
        app.buttons["sheet.datePicker.confirm"].tap()
        waitForLabel(title, on: shortcut)
    }

    private func tabButton(_ title: String, in app: XCUIApplication) -> XCUIElement {
        let nativeTabButton = app.tabBars.buttons[title]
        if nativeTabButton.exists {
            return nativeTabButton
        }
        return app.buttons["tab.\(tabIdentifier(for: title))"]
    }

    private func revealSettingsEntry(_ entry: XCUIElement, in app: XCUIApplication) {
        let rail = app.buttons["button.addRecord"]
        if !entry.isHittable || (rail.exists && entry.frame.maxY > rail.frame.minY - 8) {
            app.scrollViews["scroll.settingsHome"].swipeUp()
        }
        XCTAssertTrue(entry.isHittable)
    }

    private func openDataManagement(in app: XCUIApplication) {
        let entry = app.buttons["settings.category.dataManagement"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        revealSettingsEntry(entry, in: app)
        entry.tap()
        XCTAssertTrue(app.scrollViews["scroll.settingsCategory.dataManagement"].waitForExistence(timeout: 5))
    }

    private func openAppearanceSettings(in app: XCUIApplication) {
        let entry = app.buttons["settings.category.appearance"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        revealSettingsEntry(entry, in: app)
        entry.tap()
        XCTAssertTrue(app.scrollViews["scroll.settingsCategory.appearance"].waitForExistence(timeout: 5))
    }

    private func openSecuritySettings(in app: XCUIApplication) {
        let entry = app.buttons["settings.category.security"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        revealSettingsEntry(entry, in: app)
        entry.tap()
        XCTAssertTrue(app.scrollViews["scroll.settingsCategory.security"].waitForExistence(timeout: 5))
    }

    private func waitForLabel(
        _ expected: String,
        on element: XCUIElement,
        timeout: TimeInterval = 5,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if element.waitForExistence(timeout: 0.2), element.label == expected {
                return
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }

        XCTFail("Expected label '\(expected)', got '\(element.label)'", file: file, line: line)
    }

    private func categoryButton(_ name: String, in app: XCUIApplication) -> XCUIElement {
        let direct = app.buttons["category.\(name)"]
        if direct.exists {
            return direct
        }
        return app.buttons.matching(NSPredicate(format: "label == %@", name)).firstMatch
    }

    private func accountButton(_ name: String, in app: XCUIApplication) -> XCUIElement {
        let direct = app.buttons["account.\(name)"]
        if direct.exists {
            return direct
        }
        return app.buttons.matching(NSPredicate(format: "label == %@", name)).firstMatch
    }

    private func recordElement(_ name: String, in app: XCUIApplication) -> XCUIElement {
        let direct = app.descendants(matching: .any)["record.\(name)"]
        if direct.exists {
            return direct
        }
        return app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", name))
            .firstMatch
    }

    private func searchRecordElement(_ name: String, in app: XCUIApplication) -> XCUIElement {
        let direct = app.descendants(matching: .any)["search.record.\(name)"]
        if direct.exists {
            return direct
        }
        return app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", name))
            .firstMatch
    }

    private func transactionSearchField(in app: XCUIApplication) -> XCUIElement {
        app.textFields.firstMatch
    }

    private func recordAmountElement(_ name: String, in app: XCUIApplication) -> XCUIElement {
        let direct = app.descendants(matching: .any)["record.amount.\(name)"]
        if direct.exists {
            return direct
        }
        return recordElement(name, in: app).staticTexts.element(boundBy: 0)
    }

    private func categoryToggle(_ name: String, in app: XCUIApplication) -> XCUIElement {
        let direct = app.descendants(matching: .any)["toggle.category.\(name)"]
        if direct.exists {
            return direct
        }
        return app.switches.matching(NSPredicate(format: "label == %@", name)).firstMatch
    }

    private func accountIncludedStatus(_ name: String, in app: XCUIApplication) -> XCUIElement {
        let direct = app.descendants(matching: .any)["account.includedStatus.\(name)"]
        if direct.exists {
            return direct
        }
        return app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", name))
            .firstMatch
    }

    private func tabIdentifier(for title: String) -> String {
        switch title {
        case "明细", "Transactions":
            return "transactions"
        case "洞悉", "Insights":
            return "insights"
        case "计划", "Plans":
            return "plans"
        case "我的", "Settings":
            return "settings"
        default:
            return title
        }
    }

    private func assertBottomBarVisible(
        in app: XCUIApplication,
        baselineAddButtonFrame: CGRect? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let addButton = app.buttons["button.addRecord"]
        let rail = app.otherElements["tab.rail"]

        XCTAssertTrue(addButton.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(rail.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(addButton.isHittable, file: file, line: line)
        XCTAssertTrue(rail.isHittable, file: file, line: line)

        if let baselineAddButtonFrame {
            XCTAssertLessThan(abs(addButton.frame.minY - baselineAddButtonFrame.minY), 36, file: file, line: line)
        }
    }

    private func assertBottomBarHiddenAfterScroll(
        in app: XCUIApplication,
        baselineAddButtonFrame: CGRect,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let addButton = app.buttons["button.addRecord"]
        let rail = app.otherElements["tab.rail"]

        XCTAssertTrue(addButton.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(rail.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertGreaterThan(addButton.frame.minY, baselineAddButtonFrame.maxY, file: file, line: line)
        XCTAssertGreaterThan(rail.frame.minY, baselineAddButtonFrame.minY + 36, file: file, line: line)
        XCTAssertFalse(addButton.isHittable && rail.isHittable, file: file, line: line)
    }
}

private extension XCUIElement {
    func clearText() {
        guard let value = value as? String, !value.isEmpty else { return }
        let deleteString = String(repeating: XCUIKeyboardKey.delete.rawValue, count: value.count)
        typeText(deleteString)
    }

}
