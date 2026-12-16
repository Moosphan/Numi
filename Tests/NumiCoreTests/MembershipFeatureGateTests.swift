import XCTest
@testable import NumiCore

final class MembershipFeatureGateTests: XCTestCase {

    func testCommercialOfferingsIncludeCurrenciesSyncAndAIQuickRecord() {
        XCTAssertEqual(
            MembershipCommercialOffering.allCases.map(\.rawValue),
            [
                "unlimitedOrganization",
                "subscriptions",
                "plannedSpendingForecast",
                "installments",
                "premiumThemes",
                "encryptedBackup",
                "multiCurrency",
                "cloudSync",
                "aiQuickRecord"
            ]
        )
    }
    func testAnnualSavingsUsesTwelveMonthlyPrices() {
        XCTAssertEqual(MembershipAnnualSavings.percent(monthlyPrice: 8, yearlyPrice: 48), 50)
    }

    func testAnnualSavingsIsHiddenWhenYearlyPlanIsNotCheaper() {
        XCTAssertNil(MembershipAnnualSavings.percent(monthlyPrice: 8, yearlyPrice: 96))
    }

    func testCreationLimitMatchesCreationDecisionOnDowngradeAndRenewal() {
        let free = MembershipFeatureGate(status: MembershipEntitlementResolver.status(for: []))
        let grace = MembershipFeatureGate(status: MembershipEntitlementResolver.status(for: [
            .init(plan: .monthlyPro, expiresAt: .distantPast, renewal: .grace(until: .distantFuture))
        ]))
        let renewed = MembershipFeatureGate(status: MembershipEntitlementResolver.status(for: [
            .init(plan: .yearlyPro, expiresAt: .distantFuture)
        ]))
        let cases: [(MembershipFeatureRequest, Int, Int, MembershipPaywallContext)] = [
            (.createLedger(currentCount: 2), 2, 2, .limitLedger),
            (.createAccount(currentCount: 23), 23, 20, .limitAccount),
            (.createSubscription(currentCount: 4), 4, 3, .limitSubscription),
            (.createInstallment(currentCount: 2), 2, 2, .limitInstallment),
            (.createRecurringRule(currentCount: 2), 2, 2, .limitRecurringRule)
        ]
        for (request, count, maximum, context) in cases {
            let limit = free.reachedLimit(for: request)
            XCTAssertEqual(limit?.count, count)
            XCTAssertEqual(limit?.maximum, maximum)
            XCTAssertEqual(limit?.context, context)
            XCTAssertEqual(free.decision(for: request), .blocked(context: context))
            for gate in [grace, renewed] {
                XCTAssertNil(gate.reachedLimit(for: request))
                XCTAssertEqual(gate.decision(for: request), .granted)
            }
        }
    }

    func testCreationLimitUsesInjectedPolicyAndIgnoresOtherCapabilities() {
        let gate = MembershipFeatureGate(status: .free, policy: .init(maxFreeLedgers: 5))
        XCTAssertNil(gate.reachedLimit(for: .createLedger(currentCount: 4)))
        XCTAssertEqual(gate.decision(for: .createLedger(currentCount: 4)), .granted)
        XCTAssertEqual(gate.reachedLimit(for: .createLedger(currentCount: 5))?.maximum, 5)
        XCTAssertNil(gate.reachedLimit(for: .openMultiCurrency))
        XCTAssertEqual(gate.decision(for: .openMultiCurrency), .blocked(context: .multiCurrency))
    }

    func testFreeTierBlocksTheThirdLedger() {
        let gate = MembershipFeatureGate(status: .free)

        XCTAssertEqual(
            gate.decision(for: .createLedger(currentCount: 2)),
            .blocked(context: .limitLedger)
        )
    }

    func testFreeTierAllowsUsageBelowEachDocumentedLimit() {
        let gate = MembershipFeatureGate(status: .free)

        XCTAssertEqual(gate.decision(for: .createLedger(currentCount: 1)), .granted)
        XCTAssertEqual(gate.decision(for: .createAccount(currentCount: 19)), .granted)
        XCTAssertEqual(gate.decision(for: .createSubscription(currentCount: 2)), .granted)
        XCTAssertEqual(gate.decision(for: .createInstallment(currentCount: 1)), .granted)
        XCTAssertEqual(gate.decision(for: .createRecurringRule(currentCount: 1)), .granted)
    }

    func testFreeTierBlocksPremiumCapabilitiesWithRelevantPaywallContexts() {
        let gate = MembershipFeatureGate(status: .free)

        XCTAssertEqual(gate.decision(for: .openMultiCurrency), .blocked(context: .multiCurrency))
        XCTAssertEqual(gate.decision(for: .openICloudSync), .blocked(context: .sync))
        XCTAssertEqual(gate.decision(for: .openEncryptedBackup), .blocked(context: .backup))
    }

    func testProTierGrantsEveryDocumentedCapabilityAndRemovesLimits() {
        let tier = MembershipTier.proLifetime
        let gate = MembershipFeatureGate(status: MembershipStatus(tier: tier))

        XCTAssertEqual(MembershipCapabilityResolver.capabilities(for: tier), Set(MembershipCapability.allCases))
        XCTAssertEqual(gate.decision(for: .createLedger(currentCount: 2)), .granted)
        XCTAssertEqual(gate.decision(for: .createAccount(currentCount: 20)), .granted)
        XCTAssertEqual(gate.decision(for: .openMultiCurrency), .granted)
    }

    func testCurrencySyncAndAIRequireProAndWorkForEveryPaidPlan() {
        let requests: [(MembershipFeatureRequest, MembershipPaywallContext)] = [
            (.openMultiCurrency, .multiCurrency), (.openAutoExchangeRate, .autoExchangeRate),
            (.openICloudSync, .sync), (.openAIRecord, .aiRecord)
        ]
        let free = MembershipFeatureGate(status: .free)
        for (request, context) in requests {
            XCTAssertEqual(free.decision(for: request), .blocked(context: context))
            for plan in MembershipPlan.allCases {
                let tier: MembershipTier = plan == .lifetimePro ? .proLifetime : .proRecurring(plan: plan, expiresAt: .distantFuture)
                let gate = MembershipFeatureGate(status: MembershipStatus(tier: tier))
                XCTAssertEqual(gate.decision(for: request), .granted)
            }
        }
    }
}
