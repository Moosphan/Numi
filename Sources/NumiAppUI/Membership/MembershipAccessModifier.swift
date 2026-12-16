import SwiftUI
import NumiCore

extension MembershipPaywallContext {
    var messageKey: String {
        switch self {
        case .limitLedger: "membership.limit.ledgers"
        case .limitAccount: "membership.limit.accounts"
        case .limitSubscription: "membership.limit.subscriptions"
        case .limitInstallment: "membership.limit.installments"
        case .limitRecurringRule: "membership.limit.recurring"
        case .multiCurrency, .autoExchangeRate: "membership.limit.currency"
        case .sync: "membership.limit.sync"
        case .backup: "membership.limit.backup"
        case .aiRecord, .siriEnhanced: "membership.limit.ai"
        case .premiumThemes: "membership.limit.themes"
        case .advancedInsights, .advancedBudget: "membership.limit.insights"
        case .advancedPlans: "membership.limit.plans"
        case .batchEdit: "membership.limit.batch"
        case .advancedImportExport: "membership.limit.import"
        case .settingsEntry: "membership.paywall.description"
        }
    }
}

extension MembershipPaywallContext: Identifiable {
    public var id: String {
        switch self {
        case .settingsEntry: "settingsEntry"
        case .limitLedger: "limitLedger"
        case .limitAccount: "limitAccount"
        case .limitSubscription: "limitSubscription"
        case .limitInstallment: "limitInstallment"
        case .limitRecurringRule: "limitRecurringRule"
        case .multiCurrency: "multiCurrency"
        case .autoExchangeRate: "autoExchangeRate"
        case .sync: "sync"
        case .backup: "backup"
        case .advancedInsights: "advancedInsights"
        case .advancedBudget: "advancedBudget"
        case .advancedPlans: "advancedPlans"
        case .aiRecord: "aiRecord"
        case .siriEnhanced: "siriEnhanced"
        case .batchEdit: "batchEdit"
        case .premiumThemes: "premiumThemes"
        case .advancedImportExport: "advancedImportExport"
        }
    }
}

/// Presents the contextual upgrade page without disabling existing data-management controls.
@MainActor
private struct MembershipPaywallSheetModifier: ViewModifier {
    @Binding var context: MembershipPaywallContext?
    let returnToDraft: Bool

    func body(content: Content) -> some View {
        content
            .numiSheet(item: $context) { context in
                NavigationStack {
                    MembershipBenefitsView(context: context)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button(NumiLocalized.string(returnToDraft ? "membership.quota.back" : "common.cancel")) {
                                    self.context = nil
                                }
                                .accessibilityIdentifier("membership.close")
                            }
                        }
                }
            }
    }
}

extension View {
    @MainActor
    public func membershipPaywall(context: Binding<MembershipPaywallContext?>, returnToDraft: Bool = false) -> some View {
        modifier(MembershipPaywallSheetModifier(context: context, returnToDraft: returnToDraft))
    }
}

/// Shown only when a free user reaches the limit. Existing rows keep their normal actions.
struct MembershipLimitNotice: View {
    let request: MembershipFeatureRequest
    @ObservedObject private var membership = MembershipController.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let limit = MembershipFeatureGate(status: membership.status).reachedLimit(for: request)
        Group {
            if membership.hasResolvedStatus, let limit {
                HStack(alignment: .top, spacing: NumiSpacing.s2) {
                    PicnicIcon(name: "seal", size: 18).accessibilityHidden(true)
                    Text(NumiLocalized.string("membership.quota.info", Int64(limit.count), Int64(limit.maximum)))
                        .font(NumiFont.footnote)
                        .foregroundStyle(NumiColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("membership.quota." + limit.context.id)
                }
                .padding(NumiSpacing.s3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(NumiPaper(fill: NumiColor.controlFill))
                .transition(.opacity)
            }
        }
        .animation(NumiMotion.press(reduce: reduceMotion), value: limit)
    }
}

/// Keep the form mounted while presenting the paywall. Never auto-submit after renewal.
struct MembershipSaveButton: View {
    let title: String
    let creation: MembershipFeatureRequest?
    var additionalRequirement: MembershipFeatureRequest? = nil
    @Binding var paywall: MembershipPaywallContext?
    let save: () -> Void
    @ObservedObject private var membership = MembershipController.shared

    private var blockedContext: MembershipPaywallContext? {
        guard let creation else { return nil }
        if case .blocked(let context) = membership.decision(for: creation) { return context }
        if let additionalRequirement,
           case .blocked(let context) = membership.decision(for: additionalRequirement) { return context }
        return nil
    }

    var body: some View {
        Button(title) {
            if let blockedContext { paywall = blockedContext }
            else { save() }
        }
        .accessibilityValue(blockedContext == nil ? "" : NumiLocalized.string("membership.quota.requiresPro"))
    }
}
