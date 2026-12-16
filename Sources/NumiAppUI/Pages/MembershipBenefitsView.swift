import SwiftUI
import NumiCore

@MainActor
public struct MembershipBenefitsView: View {
    @ObservedObject private var themeController = NumiThemeController.shared
    @ObservedObject private var membership: MembershipController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    private let context: MembershipPaywallContext?
    private var status: MembershipStatus { membership.status }
    @State private var selectedPlan: MembershipPlan = .yearlyPro
    @State private var example: MembershipBenefit?
    @State private var confirmLifetimeUpgrade = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var isTransacting: Bool {
        switch membership.state {
        case .restoring, .purchasing: true
        case .idle, .loadingProducts, .ready: false
        }
    }
    private var isLifetime: Bool { status.tier == .proLifetime }
    private var canShowStore: Bool { legalLinks != nil && !membership.products.isEmpty }

    public init(controller: MembershipController? = nil, context: MembershipPaywallContext? = nil) {
        self.membership = controller ?? .shared
        self.context = context
    }

    public var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.height < 670
            ScrollView {
                VStack(spacing: compact ? 8 : 10) {
                    if let context {
                        Text(NumiLocalized.string(context.messageKey))
                            .font(NumiFont.bodySmall)
                            .foregroundStyle(NumiColor.accentDeep)
                            .padding(NumiSpacing.s3)
                            .frame(maxWidth: .infinity)
                            .background(NumiPaper(fill: NumiColor.controlFill))
                    }
                    MembershipCarousel(
                        compact: compact, inlineArt: compact && status.subscription != nil && !dynamicTypeSize.isAccessibilitySize,
                        benefits: MembershipBenefit.ordered(for: context),
                        paused: example != nil || membership.messageKey != nil || confirmLifetimeUpgrade || isTransacting
                    ) { example = $0 }
                    if status.tier.isPro { membershipStatusSection }
                    MembershipComparison(compact: compact)
                    if !isLifetime {
                        planSelector
                        checkout
                    } else {
                        legalButtons
                    }
                }
                .padding(.horizontal, compact ? 14 : NumiSpacing.s4)
                .padding(.top, compact ? 4 : 8)
                .padding(.bottom, NumiSpacing.s6)
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
            }
        }
        .clipped()
        .background(NumiColor.surfacePage)
        .navigationTitle("")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(NumiLocalized.string("membership.details.title"))
                    .font(NumiFont.rounded(size: 20, weight: .bold))
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    .foregroundStyle(NumiColor.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("membership.details.title")
            }
            ToolbarItem(placement: .primaryAction) {
                Button(NumiLocalized.string("membership.offer.restore")) {
                    Task { await membership.restore() }
                }
                .disabled(!membership.canRestore)
                .accessibilityLabel(NumiLocalized.string("membership.purchase.restore"))
                .accessibilityIdentifier("membership.restore")
            }
        }
        .numiSheet(item: $example) { benefit in
            NumiBottomSheet(
                title: NumiLocalized.string(benefit.titleKey),
                accessibilityPrefix: "membership.demo",
                onDismiss: { example = nil }
            ) {
                VStack(spacing: NumiSpacing.s4) {
                    PicnicArt.image(benefit.palette.scene)
                        .resizable().scaledToFit().frame(height: 108)
                        .accessibilityHidden(true)
                    Text(NumiLocalized.string(benefit.detailKey))
                        .font(NumiFont.body)
                        .foregroundStyle(NumiColor.textSecondary)
                    Text(NumiLocalized.string("membership.demo." + benefit.id))
                        .font(NumiFont.bodyStrong)
                        .foregroundStyle(NumiColor.textPrimary)
                        .accessibilityIdentifier("membership.demo." + benefit.id)
                    Text(NumiLocalized.string("membership.demo.note"))
                        .font(NumiFont.footnote)
                        .foregroundStyle(NumiColor.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(NumiSpacing.s4)
            }
            .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.height(420), .large])
        }
        .task {
            await membership.start()
            if !isLifetime && membership.products.isEmpty { await membership.loadProducts() }
        }
        .numiPrompt(
            NumiLocalized.string("membership.details.title"),
            isPresented: Binding(
                get: { membership.messageKey != nil },
                set: { if !$0 { membership.messageKey = nil } }
            ),
            message: NumiLocalized.string(membership.messageKey ?? "membership.details.title")
        )
        .numiPrompt(
            NumiLocalized.string("membership.commerce.lifetime.warning"),
            isPresented: $confirmLifetimeUpgrade,
            confirm: NumiLocalized.string("membership.commerce.buy.lifetime"),
            action: { Task { await membership.purchase(.lifetimePro) } }
        )
        .accessibilityIdentifier("membership.benefits.scroll")
    }

    private var planSelector: some View {
        HStack(spacing: NumiSpacing.s2) {
            ForEach(MembershipPlan.allCases, id: \.self) { plan in
                let price = membership.products.first(where: { $0.plan == plan })?.displayPrice
                Button {
                    withAnimation(NumiMotion.press(reduce: reduceMotion)) { selectedPlan = plan }
                } label: {
                    MembershipPlanCard(plan: plan, isSelected: selectedPlan == plan, price: price,
                                       savings: plan == .yearlyPro ? yearlySavingsPercent : nil)
                }
                .buttonStyle(NumiPressStyle())
                .accessibilityAddTraits(selectedPlan == plan ? [.isSelected] : [])
                .accessibilityIdentifier("membership.plan.\(plan.rawValue)")
                .disabled(isTransacting)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(NumiLocalized.string("membership.plan.title"))
    }

    private var selectedProduct: MembershipProduct? {
        membership.products.first { $0.plan == selectedPlan }
    }

    private var yearlySavingsPercent: Int? {
        MembershipAnnualSavings.percent(
            monthlyPrice: membership.products.first(where: { $0.plan == .monthlyPro })?.price,
            yearlyPrice: membership.products.first(where: { $0.plan == .yearlyPro })?.price
        )
    }

    private var checkout: some View {
        VStack(spacing: NumiSpacing.s1) {
            Button {
                if case .proRecurring = status.tier, selectedPlan == .lifetimePro {
                    confirmLifetimeUpgrade = true
                } else {
                    let plan = selectedPlan
                    Task { await membership.purchase(plan) }
                }
            } label: {
                HStack {
                    if isTransacting || (legalLinks != nil && membership.state == .loadingProducts) {
                        ProgressView().tint(NumiColor.accentDeep)
                    }
                    Text(purchaseTitle)
                }
            }
            .buttonStyle(NumiActionStyle())
            .disabled(!canPurchase)
            .accessibilityIdentifier("membership.purchase")

            if legalLinks == nil {
                Text(NumiLocalized.string("membership.commerce.legal.required"))
                    .padding(.top, NumiSpacing.s3)
            }
            if membership.state != .loadingProducts && selectedProduct == nil {
                Button {
                    Task { await membership.loadProducts() }
                } label: {
                    Label(NumiLocalized.string("membership.pass.retry"), picnicSymbol: "arrow.clockwise")
                        .font(NumiFont.bodySmall)
                        .foregroundStyle(NumiColor.accentDeep)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(NumiPressStyle())
                .disabled(isTransacting)
                .accessibilityIdentifier("membership.products.retry")
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: NumiSpacing.s3) {
                    billingNote.fixedSize()
                    legalButtons.fixedSize()
                }
                VStack(spacing: 0) {
                    billingNote
                    legalButtons
                }
            }
        }
        .font(NumiFont.caption)
        .foregroundStyle(NumiColor.textSecondary)
        .multilineTextAlignment(.center)
        .animation(NumiMotion.press(reduce: reduceMotion), value: selectedPlan)
    }

    @ViewBuilder private var billingNote: some View {
        if let error = membership.productErrorKey {
            Text(NumiLocalized.string(error))
        } else if selectedPlan == .lifetimePro {
            Text(NumiLocalized.string("membership.commerce.lifetime.note"))
        } else {
            Text(NumiLocalized.string("membership.offer.renewal"))
        }
    }

    private var legalButtons: some View {
        HStack(spacing: NumiSpacing.s3) {
            Button { openLegal(legalLinks?.terms) } label: {
                Text(NumiLocalized.string("membership.commerce.terms")).frame(minHeight: 44).contentShape(Rectangle())
            }
            Text("·").accessibilityHidden(true)
            Button { openLegal(legalLinks?.privacy) } label: {
                Text(NumiLocalized.string("membership.commerce.privacy")).frame(minHeight: 44).contentShape(Rectangle())
            }
        }
        .font(NumiFont.footnote)
        .foregroundStyle(NumiColor.textSecondary)
        .buttonStyle(NumiPressStyle())
        .accessibilityIdentifier("membership.purchase.terms")
    }

    private var canPurchase: Bool {
        guard !membership.state.isBusy, status.tier != .proLifetime,
              legalLinks != nil,
              selectedProduct != nil else { return false }
        if case .proRecurring(let plan, _) = status.tier, plan == selectedPlan { return false }
        return true
    }

    private var purchaseTitle: String {
        if isTransacting { return NumiLocalized.string("membership.commerce.processing") }
        if case .proRecurring(let plan, _) = status.tier, plan == selectedPlan {
            return NumiLocalized.string("membership.commerce.current.plan")
        }
        if legalLinks != nil && membership.state == .loadingProducts {
            return NumiLocalized.string("membership.plan.price.pending")
        }
        guard canShowStore, let product = selectedProduct else {
            return NumiLocalized.string("membership.pass.unavailable")
        }
        return NumiLocalized.string("membership.offer.buy." + selectedPlan.rawValue, product.displayPrice)
    }

    private var membershipStatusSection: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s1) {
            if let subscription = status.subscription {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        statusHeading.fixedSize()
                        Spacer()
                        manageSubscription.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        statusHeading
                        manageSubscription
                    }
                }
                subscriptionDetails(subscription)
            } else {
                statusHeading.frame(maxWidth: .infinity)
            }
        }
        .foregroundStyle(NumiColor.accentDeep)
        .padding(.horizontal, NumiSpacing.s3)
        .padding(.vertical, NumiSpacing.s2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NumiPaper(fill: NumiColor.controlFill))
        .animation(NumiMotion.press(reduce: reduceMotion), value: status.subscription)
        .task(id: status.lastUpdatedAt) { await membership.refreshRenewal() }
    }

    private var statusHeading: some View {
        HStack {
            PicnicIcon(name: "seal", size: 22).accessibilityHidden(true)
            Text(NumiLocalized.string(isLifetime ? "membership.plan.lifetime.term" : "membership.pro.active"))
                .font(NumiFont.bodyStrong)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("membership.pass.status")
    }

    private var manageSubscription: some View {
        Button {
            guard let url = URL(string: "https://apps.apple.com/account/subscriptions") else { return }
            openURL(url) { accepted in
                if !accepted { membership.messageKey = "membership.renewal.openFailed" }
            }
        } label: {
            HStack(spacing: NumiSpacing.s1) {
                Text(NumiLocalized.string("membership.commerce.manage")).font(NumiFont.bodySmall)
                NumiSymbol(systemName: "chevron.right", size: 14).accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityIdentifier("membership.subscription.manage")
    }

    private func subscriptionDetails(_ subscription: MembershipEntitlement) -> some View {
        let summary = MembershipRenewalSummary(subscription: subscription)
        return VStack(alignment: .leading, spacing: NumiSpacing.s1) {
            Text(summary.title)
                .font(NumiFont.bodySmall)
                .foregroundStyle(NumiColor.textPrimary)
                .accessibilityIdentifier("membership.subscription." + summary.state)
            if let detail = summary.detail {
                Text(detail).accessibilityIdentifier("membership.subscription.detail")
            }
            if isLifetime {
                Text(NumiLocalized.string(subscription.renewal == .ending
                    ? "membership.renewal.retained" : "membership.renewal.lifetime"))
                    .accessibilityIdentifier("membership.subscription.lifetime")
            }
        }
        .font(NumiFont.footnote)
        .foregroundStyle(NumiColor.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var legalLinks: MembershipLegalLinks? {
        MembershipLegalLinks(
            terms: Bundle.main.object(forInfoDictionaryKey: "NumiTermsURL") as? String,
            privacy: Bundle.main.object(forInfoDictionaryKey: "NumiPrivacyURL") as? String
        )
    }

    private func openLegal(_ url: URL?) {
        guard let url else {
            membership.messageKey = "membership.commerce.legal.unavailable"
            return
        }
        openURL(url)
    }
}

struct MembershipRenewalSummary {
    let state: String
    let title: String
    let detail: String?

    init(subscription: MembershipEntitlement, now: Date = Date()) {
        func dated(_ key: String, _ date: Date?) -> String? {
            guard let date, date > now else { return nil }
            return NumiLocalized.string(key, date.numiFormatted(.dateTime.year().month().day()))
        }

        let plan = NumiLocalized.string("membership.offer." + subscription.plan.rawValue)
        switch subscription.renewal {
        case .automatic(let next):
            state = "automatic"
            var details = [String]()
            if let renewal = dated("membership.renewal.next", subscription.expiresAt) {
                details.append(renewal)
            }
            if let next, next != subscription.plan {
                details.append(NumiLocalized.string("membership.renewal.change",
                                                    NumiLocalized.string("membership.offer." + next.rawValue)))
            }
            detail = details.isEmpty ? nil : details.joined(separator: " · ")
        case .ending:
            state = "ending"
            detail = dated("membership.renewal.until", subscription.expiresAt)
        case .grace(let until):
            state = "grace"
            detail = dated("membership.renewal.graceEnd", until)
        case .unknown:
            state = "unknown"
            if let end = subscription.expiresAt, end > now {
                detail = NumiLocalized.string("membership.commerce.period.end") + " · " + end.numiFormatted(.dateTime.year().month().day())
            } else {
                detail = nil
            }
        }
        title = plan + " · " + NumiLocalized.string("membership.renewal." + state)
    }
}

struct MembershipBenefit: Equatable, Identifiable {
    let id: String
    let icon: String
    let titleKey: String
    let detailKey: String
    let palette: MembershipHeroPalette

    static func ordered(for context: MembershipPaywallContext?) -> [Self] {
        let focus: MembershipCommercialOffering? = switch context {
        case .multiCurrency, .autoExchangeRate: .multiCurrency
        case .sync: .cloudSync
        case .aiRecord, .siriEnhanced: .aiQuickRecord
        case .backup: .encryptedBackup
        case .premiumThemes: .premiumThemes
        default: nil
        }
        guard let focus, let index = paywallBenefits.firstIndex(where: { $0.id == focus.rawValue }) else {
            return paywallBenefits
        }
        var cards = paywallBenefits
        let first = cards.remove(at: index)
        cards.insert(first, at: 0)
        return cards
    }

    static let paywallBenefits: [MembershipBenefit] = [
        .init(
            id: MembershipCommercialOffering.unlimitedOrganization.rawValue,
            icon: "book.fill",
            titleKey: "membership.benefit.unlimited.title",
            detailKey: "membership.benefit.unlimited.detail",
            palette: .sunset
        ),
        .init(
            id: "scheduledBills",
            icon: "calendar.badge.checkmark",
            titleKey: "membership.benefit.scheduledBills.title",
            detailKey: "membership.benefit.scheduledBills.detail",
            palette: .violet
        ),
        .init(
            id: MembershipCommercialOffering.multiCurrency.rawValue,
            icon: "globe.americas.fill",
            titleKey: "membership.benefit.currency.title",
            detailKey: "membership.benefit.currency.detail",
            palette: .sky
        ),
        .init(
            id: MembershipCommercialOffering.cloudSync.rawValue,
            icon: "icloud.and.arrow.up",
            titleKey: "membership.benefit.sync.title",
            detailKey: "membership.benefit.sync.detail",
            palette: .indigo
        ),
        .init(
            id: MembershipCommercialOffering.aiQuickRecord.rawValue,
            icon: "sparkles",
            titleKey: "membership.benefit.ai.title",
            detailKey: "membership.benefit.ai.detail",
            palette: .coral
        ),
        .init(
            id: MembershipCommercialOffering.premiumThemes.rawValue,
            icon: "paintpalette.fill",
            titleKey: "membership.benefit.themes.title",
            detailKey: "membership.benefit.themes.detail",
            palette: .teal
        ),
        .init(
            id: MembershipCommercialOffering.encryptedBackup.rawValue,
            icon: "lock.shield",
            titleKey: "membership.benefit.security.title",
            detailKey: "membership.benefit.security.detail",
            palette: .mint
        )
    ]
}

enum MembershipHeroPalette: Equatable {
    case violet, sunset, mint, sky, teal, indigo, coral

    var illustration: String {
        switch self {
        case .violet: "pro-membership-subscription"
        case .sunset: "pro-membership-ledgers"
        case .mint: "pro-membership-security"
        case .sky: "pro-membership-currency"
        case .teal: "pro-membership-themes"
        case .indigo: "pro-membership-sync"
        case .coral: "pro-membership-ai"
        }
    }

    var scene: String {
        switch self {
        case .violet, .sky: "scene2"
        case .sunset, .coral: "scene0"
        case .mint, .indigo: "scene1"
        case .teal: "scene3"
        }
    }
}

private struct MembershipCarousel: View {
    let compact: Bool
    let inlineArt: Bool
    let benefits: [MembershipBenefit]
    let paused: Bool
    let showExample: (MembershipBenefit) -> Void
    @ObservedObject private var theme = NumiThemeController.shared
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var page: Int? = 0
    @GestureState private var dragging = false

    private var automaticPage: Int? {
        guard phase == .active, !paused, !dragging, !reduceMotion, !voiceOver,
              !typeSize.isAccessibilitySize else { return nil }
        return page
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(benefits.indices, id: \.self) { index in
                        slide(benefits[index])
                            .containerRelativeFrame(.horizontal)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $page, anchor: .center)
            .simultaneousGesture(DragGesture().updating($dragging) { _, state, _ in state = true })
            .task(id: automaticPage) {
                guard let start = automaticPage else { return }
                do { try await Task.sleep(for: .seconds(6)) } catch { return }
                select((start + 1) % benefits.count)
            }
            HStack(spacing: 0) {
                ForEach(benefits.indices, id: \.self) { index in
                    Button { select(index) } label: {
                        Capsule()
                            .fill(NumiColor.textPrimary.opacity(page == index ? 0.85 : 0.24))
                            .frame(width: page == index ? 17 : 5, height: 5)
                            .frame(maxWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(NumiPressStyle())
                    .accessibilityLabel(NumiLocalized.string(benefits[index].titleKey))
                    .accessibilityValue(NumiLocalized.string("membership.benefit.pager.position",
                                                           Int64(index + 1), Int64(benefits.count)))
                    .accessibilityAddTraits(page == index ? [.isSelected] : [])
                    .accessibilityIdentifier("membership.page." + benefits[index].id)
                }
            }
            .animation(NumiMotion.tab(reduce: reduceMotion), value: page)
            .padding(.top, -16)
            .padding(.bottom, -8)
        }
        .background(NumiPaper(fill: background, radius: NumiRadius.sheet))
    }

    private func select(_ index: Int) {
        withAnimation(NumiMotion.tab(reduce: reduceMotion)) { page = index }
    }

    private var background: Color {
        switch benefits[page ?? 0].palette {
        case .violet, .coral: NumiColor.membershipPeach
        case .mint: NumiColor.positiveBackground
        case .teal, .indigo: NumiColor.controlFill
        default: NumiColor.sky
        }
    }

    private func slide(_ benefit: MembershipBenefit) -> some View {
        let layout = inlineArt ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 4))
        return Button { showExample(benefit) } label: {
            layout {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(NumiLocalized.string(benefit.titleKey))
                            .font(NumiFont.rounded(size: compact ? 21 : 23, weight: .bold))
                            .lineLimit(1).minimumScaleFactor(0.64)
                            .foregroundStyle(NumiColor.textPrimary)
                        Spacer(minLength: 0)
                        if !inlineArt {
                            NumiSymbol(systemName: benefit.icon, size: compact ? 25 : 29)
                        }
                    }
                    Text(NumiLocalized.string(benefit.detailKey))
                        .font(NumiFont.bodySmall)
                        .lineLimit(2).minimumScaleFactor(0.85)
                        .foregroundStyle(NumiColor.textSecondary)
                }
                PicnicArt.image(benefit.palette.scene)
                    .resizable().scaledToFit()
                    .frame(width: inlineArt ? 86 : nil, height: inlineArt ? 68 : (compact ? 80 : 100))
                    .frame(maxWidth: inlineArt ? nil : .infinity)
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, compact ? 14 : 16)
            .padding(.top, compact ? 9 : 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(NumiPressStyle(scale: 0.99))
        .accessibilityHint(NumiLocalized.string("membership.demo.open"))
        .accessibilityIdentifier("membership.example." + benefit.id)
    }
}

private struct PassCrown: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: 4))
        path.addLine(to: CGPoint(x: 8, y: 9))
        path.addLine(to: CGPoint(x: 13, y: 0))
        path.addLine(to: CGPoint(x: 19, y: 8))
        path.addLine(to: CGPoint(x: 27, y: 3))
        path.addLine(to: CGPoint(x: 24, y: 17))
        path.addQuadCurve(to: CGPoint(x: 3, y: 17), control: CGPoint(x: 14, y: 15))
        path.closeSubpath()
        return path
    }
}

private struct MembershipPlanCard: View {
    let plan: MembershipPlan
    let isSelected: Bool
    let price: String?
    let savings: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 2) {
                Text(NumiLocalized.string("membership.offer." + plan.rawValue))
                    .font(NumiFont.bodySmall)
                    .lineLimit(1).minimumScaleFactor(0.72)
                    .foregroundStyle(isSelected ? NumiColor.accentDeep : NumiColor.textSecondary)
                Spacer(minLength: 0)
                NumiSymbol(systemName: isSelected ? "checkmark.circle.fill" : "circle", size: 18)
                    .foregroundStyle(isSelected ? NumiColor.accentDeep : NumiColor.textTertiary)
            }
            if let price {
                Text(price)
                    .font(NumiFont.rounded(size: 20, weight: .bold))
                    .lineLimit(1).minimumScaleFactor(0.6)
            } else {
                Text(NumiLocalized.string(billingKey))
                    .font(NumiFont.rounded(size: 15, weight: .bold))
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .foregroundStyle(NumiColor.textPrimary)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, minHeight: 61, maxHeight: .infinity)
        .numiChoice(selected: isSelected)
        .accessibilityHint(savings.map { NumiLocalized.string("membership.plan.yearly.savings", $0) } ?? "")
    }

    private var billingKey: String {
        switch plan {
        case .monthlyPro: "membership.pass.monthly"
        case .yearlyPro: "membership.pass.yearly"
        case .lifetimePro: "membership.commerce.once"
        }
    }
}

struct MembershipComparisonRow: Identifiable {
    let id: String
    let art: String
    let titleKey: String
    let freeKey: String?
    let proKey: String

    static let highlights: [Self] = [
        .init(id: "ledgers", art: "sticker28", titleKey: "membership.comparison.ledgers",
              freeKey: "membership.comparison.two", proKey: "membership.pass.unlimited"),
        .init(id: "accounts", art: "sticker22", titleKey: "membership.comparison.accounts",
              freeKey: "membership.comparison.twenty", proKey: "membership.pass.unlimited"),
        .init(id: "subscriptions", art: "sticker30", titleKey: "membership.comparison.subscriptions",
              freeKey: "membership.comparison.three", proKey: "membership.pass.unlimited"),
        .init(id: "installments", art: "credit", titleKey: "membership.comparison.installments",
              freeKey: "membership.comparison.two", proKey: "membership.pass.unlimited"),
        .init(id: "premiumThemes", art: "sticker18", titleKey: "membership.comparison.themes",
              freeKey: "membership.comparison.one", proKey: "membership.offer.all"),
        .init(id: "insightsReport", art: "sticker29", titleKey: "membership.offer.report",
              freeKey: nil, proKey: "membership.offer.csv"),
        .init(id: "encryptedBackup", art: "sticker19", titleKey: "membership.benefit.security.title",
              freeKey: nil, proKey: "membership.offer.create"),
        .init(id: MembershipCommercialOffering.multiCurrency.rawValue, art: "globe", titleKey: "membership.benefit.currency.title",
              freeKey: nil, proKey: "membership.comparison.included"),
        .init(id: MembershipCommercialOffering.cloudSync.rawValue, art: "cloud", titleKey: "membership.benefit.sync.title",
              freeKey: nil, proKey: "membership.comparison.included"),
        .init(id: MembershipCommercialOffering.aiQuickRecord.rawValue, art: "sticker21", titleKey: "membership.benefit.ai.title",
              freeKey: nil, proKey: "membership.comparison.included")
    ]
}

private struct MembershipComparison: View {
    let compact: Bool
    @ObservedObject private var theme = NumiThemeController.shared
    private var freeWidth: CGFloat { compact ? 56 : 62 }
    private var proWidth: CGFloat { compact ? 84 : 90 }
    private var freeLabel: String { NumiLocalized.string("membership.comparison.free") }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text(NumiLocalized.string("membership.offer.benefits")).numiSectionHeading()
                Spacer(minLength: 0)
                Text(freeLabel)
                    .lineLimit(1).minimumScaleFactor(0.72)
                    .accessibilityIdentifier("membership.column.free")
                    .font(NumiFont.rounded(size: 14, weight: .bold))
                    .foregroundStyle(NumiColor.textSecondary)
                    .frame(width: freeWidth)
                HStack(spacing: 4) {
                    PassCrown()
                        .fill(NumiColor.passGold)
                        .overlay(PassCrown().stroke(NumiColor.pupInk, style: StrokeStyle(lineWidth: 2, lineJoin: .round)))
                        .frame(width: 27, height: 18).scaleEffect(0.78)
                        .accessibilityHidden(true)
                    Text("Pro").font(NumiFont.bodyStrong)
                        .accessibilityIdentifier("membership.column.pro")
                }
                .foregroundStyle(NumiColor.textPrimary)
                .frame(width: proWidth)
                .frame(minHeight: compact ? 29 : 32)
                .background(NumiColor.tabMark, in: UnevenRoundedRectangle(topLeadingRadius: 11, topTrailingRadius: 11))
            }
            ForEach(MembershipComparisonRow.highlights) { row in
                NumiInsetDivider(leadingInset: 0, trailingInset: 0)
                comparison(row)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.leading, 12)
        .padding(.trailing, 9)
        .padding(.vertical, compact ? 6 : 9)
        .numiCard()
    }

    private func comparison(_ row: MembershipComparisonRow) -> some View {
        let free = row.freeKey.map { NumiLocalized.string($0) }
        let freeDescription = free ?? NumiLocalized.string("membership.comparison.notIncluded")
        let title = NumiLocalized.string(row.titleKey)
        let pro = NumiLocalized.string(row.proKey)
        return HStack(spacing: 0) {
            HStack(spacing: 8) {
                PicnicIcon(name: row.art, size: compact ? 22 : 25)
                Text(title).font(NumiFont.rounded(size: compact ? 14 : 15))
                    .foregroundStyle(NumiColor.textPrimary)
                    .lineLimit(2).minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(free ?? "—")
                .font(NumiFont.bodySmall)
                .foregroundStyle(NumiColor.textSecondary)
                .frame(width: freeWidth)
            Text(pro)
                .font(NumiFont.rounded(size: 14, weight: .bold))
                .foregroundStyle(NumiColor.accentDeep)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 5)
                .frame(width: proWidth)
        }
        .padding(.vertical, 2)
        .frame(minHeight: compact ? 29 : 31)
        .background(alignment: .trailing) {
            let radius: CGFloat = row.id == MembershipComparisonRow.highlights.last?.id ? 10 : 0
            UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius)
                .fill(NumiColor.sky).frame(width: proWidth)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title). \(freeLabel) \(freeDescription). Pro \(pro)")
        .accessibilityIdentifier("membership.comparison." + row.id)
        #if os(iOS)
        .accessibilityShowsLargeContentViewer()
        #endif
    }
}
