import XCTest
import NumiCore
@testable import NumiAppUI

final class MembershipCommerceTests: XCTestCase {
    func testCarouselShowsOnlyIncludedBenefitsWithTranslatedCopy() {
        NumiAppUILocalization.registerBundle()
        XCTAssertEqual(MembershipBenefit.paywallBenefits.map(\.id),
                       ["unlimitedOrganization", "scheduledBills", "multiCurrency", "cloudSync",
                        "aiQuickRecord", "premiumThemes", "encryptedBackup"])
        for language in ["zh-Hans", "zh-Hant", "en", "ja"] {
            for benefit in MembershipBenefit.paywallBenefits {
                for key in [benefit.titleKey, benefit.detailKey] {
                    XCTAssertNotEqual(NumiLocalized.lookup(key, locale: Locale(identifier: language)), key)
                }
            }
        }
    }

    func testComparisonHighlightsAndOfferPricesAreLocalized() {
        NumiAppUILocalization.registerBundle()
        let rows = MembershipComparisonRow.highlights
        XCTAssertEqual(rows.map(\.id), ["ledgers", "accounts", "subscriptions", "installments",
                                       "premiumThemes", "insightsReport", "encryptedBackup",
                                       "multiCurrency", "cloudSync", "aiQuickRecord"])
        let policy = MembershipPolicy.default
        let limits = [policy.maxFreeLedgers, policy.maxFreeAccounts, policy.maxFreeSubscriptions, policy.maxFreeInstallments]
        for language in ["zh-Hans", "zh-Hant", "en", "ja"] {
            let locale = Locale(identifier: language)
            for (row, limit) in zip(rows, limits) {
                let free = NumiLocalized.lookup(row.freeKey ?? "", locale: locale)
                XCTAssertEqual(Int(free.filter(\.isNumber)), limit)
                XCTAssertEqual(row.proKey, "membership.pass.unlimited")
            }
            for row in rows {
                for key in [row.titleKey, row.freeKey, row.proKey].compactMap({ $0 }) {
                    XCTAssertNotEqual(NumiLocalized.lookup(key, locale: locale), key)
                }
            }
            for plan in MembershipPlan.allCases {
                let key = "membership.offer." + plan.rawValue
                XCTAssertNotEqual(NumiLocalized.lookup(key, locale: locale), key)
                let title = NumiLocalized.format("membership.offer.buy." + plan.rawValue,
                                                  arguments: ["€12,90"], locale: locale)
                XCTAssertTrue(title.contains("€12,90"))
            }
        }
    }

    func testLoadedProductsExposeARealPriceForAnnualSavings() {
        let product = MembershipProduct(plan: .monthlyPro, displayPrice: "$8.00", price: 8)
        XCTAssertEqual(product.price, 8)
    }

    func testPaywallBenefitsPresentSevenIncludedScenes() throws {
        let scheduledBills = try XCTUnwrap(
            MembershipBenefit.paywallBenefits.first { $0.id == "scheduledBills" }
        )
        let currency = try XCTUnwrap(
            MembershipBenefit.paywallBenefits.first { $0.id == MembershipCommercialOffering.multiCurrency.rawValue }
        )
        let cloudSync = try XCTUnwrap(
            MembershipBenefit.paywallBenefits.first { $0.id == MembershipCommercialOffering.cloudSync.rawValue }
        )
        let aiRecord = try XCTUnwrap(
            MembershipBenefit.paywallBenefits.first { $0.id == MembershipCommercialOffering.aiQuickRecord.rawValue }
        )
        let themes = try XCTUnwrap(
            MembershipBenefit.paywallBenefits.first { $0.id == MembershipCommercialOffering.premiumThemes.rawValue }
        )

        XCTAssertEqual(MembershipBenefit.paywallBenefits.count, 7)
        XCTAssertNil(MembershipBenefit.paywallBenefits.first { $0.id == MembershipCommercialOffering.plannedSpendingForecast.rawValue })
        XCTAssertEqual(scheduledBills.icon, "calendar.badge.checkmark")
        XCTAssertEqual(scheduledBills.titleKey, "membership.benefit.scheduledBills.title")
        XCTAssertEqual(scheduledBills.palette.illustration, "pro-membership-subscription")
        XCTAssertEqual(currency.titleKey, "membership.benefit.currency.title")
        XCTAssertEqual(cloudSync.palette.illustration, "pro-membership-sync")
        XCTAssertEqual(aiRecord.palette.illustration, "pro-membership-ai")
        XCTAssertEqual(themes.titleKey, "membership.benefit.themes.title")
        XCTAssertEqual(MembershipCommercialOffering.allCases.count, 9)
    }

    func testCurrencySyncAndAIHaveProOnlyRowsAndContextualCopy() throws {
        NumiAppUILocalization.registerBundle()
        let contexts: [(MembershipCommercialOffering, MembershipPaywallContext)] = [
            (.multiCurrency, .multiCurrency), (.multiCurrency, .autoExchangeRate),
            (.cloudSync, .sync), (.aiQuickRecord, .aiRecord)
        ]
        for (offering, context) in contexts {
            let row = try XCTUnwrap(MembershipComparisonRow.highlights.first { $0.id == offering.rawValue })
            XCTAssertEqual(MembershipBenefit.ordered(for: context).first?.id, offering.rawValue)
            XCTAssertEqual(Set(MembershipBenefit.ordered(for: context).map(\.id)), Set(MembershipBenefit.paywallBenefits.map(\.id)))
            XCTAssertNil(row.freeKey)
            XCTAssertEqual(row.proKey, "membership.comparison.included")
            for language in ["zh-Hans", "zh-Hant", "en", "ja"] {
                let copy = NumiLocalized.lookup(context.messageKey, locale: Locale(identifier: language))
                XCTAssertTrue(copy.contains("Pro"))
                XCTAssertFalse(copy.localizedCaseInsensitiveContains("preview"))
            }
        }
    }

    func testLifetimeWinsRegardlessOfRecurringOrder() {
        for entries: [MembershipEntitlement] in [
            [.init(plan: .lifetimePro), .init(plan: .yearlyPro, expiresAt: .distantFuture)],
            [.init(plan: .yearlyPro, expiresAt: .distantFuture), .init(plan: .lifetimePro)]
        ] {
            XCTAssertEqual(MembershipEntitlementResolver.status(for: entries).tier, .proLifetime)
        }
    }

    func testLifetimeKeepsLatestSubscriptionForManagementOnly() {
        let monthly = MembershipEntitlement(plan: .monthlyPro, expiresAt: .distantPast)
        let yearly = MembershipEntitlement(plan: .yearlyPro, expiresAt: .distantFuture, renewal: .ending)
        let lifetime = MembershipEntitlement(plan: .lifetimePro)
        for entries in [[monthly, lifetime, yearly], [yearly, monthly, lifetime]] {
            let status = MembershipEntitlementResolver.status(for: entries)
            XCTAssertEqual(status.tier, .proLifetime)
            XCTAssertEqual(status.subscription, yearly)
            XCTAssertEqual(status.capabilities, MembershipStatus(tier: .proLifetime).capabilities)
        }
        XCTAssertNil(MembershipEntitlementResolver.status(for: [lifetime]).subscription)
        XCTAssertNil(MembershipStatus(tier: .free, subscription: yearly).subscription)
    }

    func testGracePeriodAndUnknownRenewalKeepAccess() {
        let grace = MembershipEntitlement(plan: .monthlyPro, expiresAt: .distantPast,
                                          renewal: .grace(until: .distantFuture))
        let status = MembershipEntitlementResolver.status(for: [grace])
        XCTAssertEqual(status.subscription, grace)
        XCTAssertEqual(status.tier, .proRecurring(plan: .monthlyPro, expiresAt: .distantPast))
        let legacy = MembershipStatus(tier: status.tier)
        XCTAssertEqual(legacy.subscription?.renewal, .unknown)
        XCTAssertEqual(legacy.capabilities, status.capabilities)
    }

    func testEqualPeriodEndHasDeterministicPlanAndRenewal() {
        let monthly = MembershipEntitlement(plan: .monthlyPro, renewal: .ending)
        let yearly = MembershipEntitlement(plan: .yearlyPro, renewal: .automatic(nextPlan: .monthlyPro))
        for entries in [[monthly, yearly], [yearly, monthly]] {
            let status = MembershipEntitlementResolver.status(for: entries)
            XCTAssertEqual(status.subscription, yearly)
            XCTAssertEqual(status.tier, .proRecurring(plan: .yearlyPro, expiresAt: nil))
        }
    }

    func testNoCurrentEntitlementRemovesAccess() {
        let status = MembershipEntitlementResolver.status(for: [])
        XCTAssertEqual(status.tier, .free)
        XCTAssertTrue(status.capabilities.isEmpty)
        XCTAssertEqual(status.source, .storeKit)
    }

    func testStoreKitGracePeriodRemainsEntitled() {
        let status = MembershipEntitlementResolver.status(for: [.init(plan: .monthlyPro, expiresAt: .distantPast)])
        XCTAssertTrue(status.tier.isPro, "StoreKit currentEntitlements includes valid billing grace periods")
    }

    func testNewestRecurringEntitlementWins() {
        let status = MembershipEntitlementResolver.status(for: [
            .init(plan: .monthlyPro, expiresAt: .distantPast),
            .init(plan: .yearlyPro, expiresAt: .distantFuture)
        ])
        XCTAssertEqual(status.tier, .proRecurring(plan: .yearlyPro, expiresAt: .distantFuture))
    }

    func testRenewalSummaryUsesGraceDeadlineAndNeverGuessesAutoRenewal() {
        NumiAppUILocalization.registerBundle()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let expired = now.addingTimeInterval(-86_400)
        let future = now.addingTimeInterval(86_400)
        let date = future.numiFormatted(.dateTime.year().month().day())
        func summary(_ renewal: MembershipRenewal, end: Date) -> MembershipRenewalSummary {
            .init(subscription: .init(plan: .monthlyPro, expiresAt: end, renewal: renewal), now: now)
        }
        let grace = summary(.grace(until: future), end: expired)
        XCTAssertEqual(grace.state, "grace")
        XCTAssertTrue(grace.detail?.contains(date) == true)
        XCTAssertNil(summary(.grace(until: nil), end: expired).detail)
        let unknown = summary(.unknown, end: expired)
        XCTAssertEqual(unknown.state, "unknown")
        XCTAssertNil(unknown.detail)
        XCTAssertTrue(summary(.unknown, end: future).detail?.contains(date) == true)
        let change = summary(.automatic(nextPlan: .yearlyPro), end: future)
        XCTAssertTrue(change.detail?.contains(NumiLocalized.string("membership.offer.yearlyPro")) == true)
        XCTAssertTrue(change.detail?.contains(date) == true)
        XCTAssertTrue(summary(.ending, end: future).detail?.contains(date) == true)
        for language in ["zh-Hans", "zh-Hant", "en", "ja"] {
            for suffix in ["automatic", "next", "change", "ending", "until", "unknown", "grace",
                           "graceEnd", "lifetime", "retained", "openFailed"] {
                let key = "membership.renewal." + suffix
                XCTAssertNotEqual(NumiLocalized.lookup(key, locale: Locale(identifier: language)), key)
            }
        }
    }

    func testMembershipLegalLinksRequireBothHTTPSURLs() {
        XCTAssertNil(MembershipLegalLinks(terms: "file:///terms.html", privacy: "https://sample.org/privacy"))
        XCTAssertNil(MembershipLegalLinks(terms: "https://sample.org", privacy: "https://sample.org"))
        XCTAssertNil(MembershipLegalLinks(terms: "https://secret@sample.org", privacy: "https://sample.org/privacy"))
        XCTAssertNil(MembershipLegalLinks(terms: "https://example.com/terms", privacy: nil))
        XCTAssertNil(MembershipLegalLinks(terms: "http://example.com/terms", privacy: "https://example.com/privacy"))

        let links = MembershipLegalLinks(
            terms: "https://example.com/terms",
            privacy: "https://example.com/privacy"
        )
        XCTAssertEqual(links?.terms.absoluteString, "https://example.com/terms")
        XCTAssertEqual(links?.privacy.absoluteString, "https://example.com/privacy")
    }

    @MainActor
    func testPurchaseUpdatesStatusAndUnlocksGate() async {
        let service = CommerceStub()
        let controller = controller(service)
        await controller.loadProducts()
        await controller.purchase(.yearlyPro)
        XCTAssertEqual(controller.status.tier, .proLifetime)
        XCTAssertEqual(controller.decision(for: .createLedger(currentCount: 200)), .granted)
        XCTAssertEqual(controller.messageKey, "membership.commerce.purchase.success")
        XCTAssertEqual(controller.state, .ready)
    }

    @MainActor
    func testPendingDoesNotUnlockAccess() async {
        let service = CommerceStub()
        service.outcome = .pending
        let controller = controller(service)
        await controller.loadProducts()
        await controller.purchase(.yearlyPro)
        XCTAssertEqual(controller.status.tier, .free)
        XCTAssertEqual(controller.messageKey, "membership.commerce.purchase.pending")
    }

    @MainActor
    func testCancelledPurchaseDoesNotReportFailure() async {
        let service = CommerceStub()
        service.outcome = .cancelled
        let controller = controller(service)
        await controller.loadProducts()
        await controller.purchase(.yearlyPro)
        XCTAssertNil(controller.messageKey)
        XCTAssertEqual(controller.status.tier, .free)
    }

    @MainActor
    func testUnverifiedPurchaseNeverUnlocks() async {
        let service = CommerceStub()
        service.purchaseError = MembershipCommerceError.verificationFailed
        let controller = controller(service)
        await controller.loadProducts()
        await controller.purchase(.yearlyPro)
        XCTAssertEqual(controller.status.tier, .free)
        XCTAssertEqual(controller.messageKey, "membership.commerce.verification.failed")
    }

    @MainActor
    func testMissingProductsCannotBePurchased() async {
        let service = CommerceStub()
        service.catalog = []
        let controller = controller(service)
        await controller.loadProducts()
        await controller.purchase(.yearlyPro)
        XCTAssertEqual(service.purchaseCount, 0)
        XCTAssertEqual(controller.productErrorKey, "membership.commerce.products.empty")
    }

    @MainActor
    func testLoadFailureCanRetry() async {
        let service = CommerceStub()
        service.loadError = MembershipCommerceError.unavailable
        let controller = controller(service)
        await controller.loadProducts()
        XCTAssertEqual(controller.productErrorKey, "membership.commerce.products.failed")
        service.loadError = nil
        await controller.loadProducts()
        XCTAssertEqual(controller.products.count, 1)
        XCTAssertNil(controller.productErrorKey)
    }

    @MainActor
    func testRestoreEmptyRemovesStalePro() async {
        let service = CommerceStub()
        let controller = controller(service)
        await controller.loadProducts()
        await controller.purchase(.yearlyPro)
        await controller.restore()
        XCTAssertEqual(controller.status.tier, .free)
        XCTAssertEqual(controller.messageKey, "membership.commerce.restore.empty")
    }

    @MainActor
    func testRestoreFailureKeepsExistingAccess() async {
        let service = CommerceStub()
        let controller = controller(service)
        await controller.loadProducts()
        await controller.purchase(.yearlyPro)
        service.restoreError = MembershipCommerceError.unavailable
        await controller.restore()
        XCTAssertTrue(controller.status.tier.isPro)
        XCTAssertEqual(controller.messageKey, "membership.commerce.restore.failed")
    }

    @MainActor
    func testForegroundRefreshHandlesRefundAndExpiry() async {
        let service = CommerceStub()
        let controller = controller(service)
        service.current = .init(tier: .proLifetime, source: .storeKit)
        await controller.refreshStatus()
        XCTAssertTrue(controller.status.tier.isPro)
        service.current = .init(tier: .free, source: .storeKit)
        await controller.refreshStatus()
        XCTAssertFalse(controller.status.tier.isPro)
    }

    @MainActor
    func testDebugProOverrideUnlocksFeaturesAndSurvivesStatusRefresh() async {
        let service = CommerceStub()
        let controller = controller(service)

        controller.enableTestProMembership()

        XCTAssertTrue(controller.isTestProMembershipEnabled)
        XCTAssertTrue(controller.status.tier.isPro)
        XCTAssertEqual(controller.decision(for: .openBatchEdit), .granted)

        await controller.refreshStatus()

        XCTAssertTrue(controller.status.tier.isPro)
    }

    @MainActor
    func testLeavingTestModeRefreshesSubscriptionAndNeverSyncsWhileTesting() async {
        let service = CommerceStub()
        let controller = controller(service)
        controller.enableTestProMembership()
        await controller.restore()
        XCTAssertEqual(service.restoreCount, 0)
        XCTAssertEqual(controller.status.tier, .proLifetime)

        service.current = .init(tier: .proRecurring(plan: .yearlyPro, expiresAt: .distantFuture), source: .storeKit)
        await controller.disableTestProMembership()
        XCTAssertTrue(controller.hasResolvedStatus)
        XCTAssertEqual(controller.status, service.current)
        await controller.loadProducts()
        await controller.purchase(.yearlyPro)
        XCTAssertEqual(service.purchaseCount, 0)
    }

    @MainActor
    func testRenewalLookupOnlyEnrichesCurrentSubscription() async {
        let service = CommerceStub()
        let controller = controller(service)
        service.current = MembershipEntitlementResolver.status(for: [
            .init(plan: .lifetimePro), .init(plan: .monthlyPro)
        ])
        await controller.refreshStatus()
        await controller.refreshRenewal()
        XCTAssertEqual(controller.status.subscription?.renewal, .ending)
        XCTAssertEqual(controller.status.tier, .proLifetime)
        XCTAssertEqual(controller.status.lastUpdatedAt, service.current.lastUpdatedAt)

        service.onLookup = {
            service.current = .free
            await controller.refreshStatus()
        }
        await controller.refreshRenewal()
        service.onLookup = nil
        XCTAssertEqual(controller.status, .free)
    }

    @MainActor
    func testCacheDoesNotGrantAccessOnRestart() async {
        let service = CommerceStub()
        let suite = UserDefaults(suiteName: "membership.tests.\(UUID().uuidString)")!
        defer { suite.removeObject(forKey: "membership.displayCache") }
        let first = MembershipController(service: service, defaults: suite)
        service.current = .init(tier: .proLifetime, source: .storeKit)
        await first.refreshStatus()
        let second = MembershipController(service: service, defaults: suite)
        XCTAssertEqual(second.cachedTier, .proLifetime)
        XCTAssertEqual(second.status.tier, .free)
        XCTAssertEqual(second.decision(for: .openAIRecord), .blocked(context: .aiRecord))
    }

    @MainActor
    private func controller(_ service: CommerceStub) -> MembershipController {
        MembershipController(service: service, defaults: UserDefaults(suiteName: "membership.tests.\(UUID().uuidString)")!)
    }
}

@MainActor
private final class CommerceStub: MembershipCommerceService {
    var catalog = [MembershipProduct(plan: .yearlyPro, displayPrice: "$29.99")]
    var current = MembershipStatus(tier: .free, source: .storeKit)
    var outcome = MembershipPurchaseOutcome.purchased(.init(tier: .proLifetime, source: .storeKit))
    var purchaseError: Error?
    var restoreError: Error?
    var loadError: Error?
    var purchaseCount = 0
    var restoreCount = 0
    var onLookup: (() async -> Void)?
    func renewal(for subscription: MembershipEntitlement) async -> MembershipRenewal {
        await onLookup?()
        return .ending
    }
    func loadProducts() async throws -> [MembershipProduct] {
        if let loadError { throw loadError }
        return catalog
    }
    func purchase(_ plan: MembershipPlan) async throws -> MembershipPurchaseOutcome {
        purchaseCount += 1
        if let purchaseError { throw purchaseError }
        return outcome
    }
    func restore() async throws -> MembershipStatus {
        restoreCount += 1
        if let restoreError { throw restoreError }
        return current
    }
    func currentStatus() async -> MembershipStatus { current }
    func observeUpdates() -> AsyncStream<Void> { AsyncStream { $0.finish() } }
}
