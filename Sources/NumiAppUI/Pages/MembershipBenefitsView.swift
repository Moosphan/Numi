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
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isTransacting: Bool {
        switch membership.state {
        case .restoring, .purchasing: true
        case .idle, .loadingProducts, .ready: false
        }
    }
    private var isLifetime: Bool { status.tier == .proLifetime }
    private var usesInlineCheckout: Bool {
        dynamicTypeSize.isAccessibilitySize || verticalSizeClass == .compact || !canShowStore
    }
    private var canShowStore: Bool { legalLinks != nil && !membership.products.isEmpty }

    public init(controller: MembershipController? = nil, context: MembershipPaywallContext? = nil) {
        self.membership = controller ?? .shared
        self.context = context
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: NumiSpacing.s6) {
                if let context {
                    Text(NumiLocalized.string(context.messageKey))
                        .font(NumiFont.bodySmall)
                        .foregroundStyle(NumiColor.accentDeep)
                        .padding(NumiSpacing.s3)
                        .frame(maxWidth: .infinity)
                        .background(NumiPaper(fill: NumiColor.controlFill))
                }
                MembershipPass(tier: status.tier) { example = $0 }
                if case .proRecurring = status.tier { membershipStatusSection }
                if !isLifetime {
                    planSelector
                    if usesInlineCheckout { checkout }
                }
                comparison
                previewSection
                if isLifetime { legalButtons }
            }
            .padding(.horizontal, NumiSpacing.s4)
            .padding(.top, NumiSpacing.s3)
            .padding(.bottom, NumiSpacing.s6)
        }
        .background(NumiColor.surfacePage)
        .navigationTitle("")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(NumiLocalized.string("membership.purchase.restore")) {
                    Task { await membership.restore() }
                }
                .disabled(membership.state.isBusy)
                .accessibilityIdentifier("membership.restore")
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !isLifetime && !usesInlineCheckout {
                checkout
                    .padding(.horizontal, NumiSpacing.s4)
                    .padding(.top, NumiSpacing.s2)
                    .background(NumiColor.surfacePage.ignoresSafeArea(edges: .bottom))
                    .overlay(alignment: .top) { NumiInsetDivider(leadingInset: 0, trailingInset: 0) }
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
                    if let disclaimer = benefit.availability.previewBadgeKey {
                        Text(NumiLocalized.string(disclaimer))
                            .font(NumiFont.footnote.weight(.semibold))
                            .foregroundStyle(NumiColor.accentDeep)
                    }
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
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            HStack(spacing: NumiSpacing.s2) {
                Text(NumiLocalized.string("membership.plan.title")).numiSectionHeading()
                Spacer(minLength: 0)
                if membership.state == .loadingProducts {
                    ProgressView().controlSize(.small)
                } else if membership.productErrorKey != nil || selectedProduct == nil {
                    Button {
                        Task { await membership.loadProducts() }
                    } label: {
                        Label(NumiLocalized.string("membership.pass.retry"), picnicSymbol: "arrow.clockwise")
                            .font(NumiFont.footnote)
                            .foregroundStyle(NumiColor.accentDeep)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(NumiPressStyle())
                    .disabled(isTransacting)
                    .accessibilityIdentifier("membership.products.retry")
                }
            }
            .frame(minHeight: 44)
            let layout = dynamicTypeSize >= .xxLarge
                ? AnyLayout(VStackLayout(spacing: NumiSpacing.s2))
                : AnyLayout(HStackLayout(spacing: NumiSpacing.s2))
            layout {
                ForEach(MembershipPlan.allCases, id: \.self) { plan in
                    let price = membership.products.first(where: { $0.plan == plan })?.displayPrice
                    Button { selectedPlan = plan } label: {
                        MembershipPlanCard(
                            plan: plan, isSelected: selectedPlan == plan, price: price,
                            yearlySavingsPercent: plan == .yearlyPro ? yearlySavingsPercent : nil
                        )
                    }
                    .buttonStyle(NumiPressStyle())
                    .accessibilityAddTraits(selectedPlan == plan ? [.isSelected] : [])
                    .accessibilityIdentifier("membership.plan.\(plan.rawValue)")
                    .disabled(isTransacting)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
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

    private var previewSection: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s2) {
            Text(NumiLocalized.string("membership.pass.preview"))
                .font(NumiFont.bodySmall.weight(.semibold))
                .foregroundStyle(NumiColor.textSecondary)
                .accessibilityAddTraits(.isHeader)
            ForEach(MembershipBenefit.previews) { benefit in
                Button { example = benefit } label: {
                    HStack(spacing: NumiSpacing.s3) {
                        NumiSymbol(systemName: benefit.icon, size: 26)
                        Text(NumiLocalized.string(benefit.titleKey)).font(NumiFont.body)
                        Spacer()
                        PicnicIcon(name: "next", size: 16)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(NumiPressStyle())
                .accessibilityIdentifier("membership.example." + benefit.id)
                .accessibilityHint(NumiLocalized.string("membership.benefit.preview.notIncluded"))
            }
        }
        .padding(.horizontal, NumiSpacing.s1)
    }

    private var comparison: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(NumiLocalized.string("membership.comparison.title"))
                .numiSectionHeading()
                .padding(.bottom, NumiSpacing.s3)

            if !dynamicTypeSize.isAccessibilitySize {
                HStack {
                    Text(NumiLocalized.string("membership.comparison.feature"))
                    Spacer()
                    Text(NumiLocalized.string("membership.comparison.free")).frame(width: 58)
                    Text("Pro").frame(width: 58).foregroundStyle(NumiColor.accentDeep)
                }
                .font(NumiFont.rounded(size: 13, weight: .bold))
                .foregroundStyle(NumiColor.textTertiary)
                .padding(.bottom, NumiSpacing.s2)
            }

            ForEach(comparisonRows) { row in
                MembershipComparisonRowView(row: row)
                if row.id != comparisonRows.last?.id {
                    NumiInsetDivider(leadingInset: 0, trailingInset: 0)
                }
            }
        }
        .padding(NumiSpacing.s4)
        .numiCard()
    }

    private var checkout: some View {
        VStack(spacing: NumiSpacing.s2) {
            Button {
                if case .proRecurring = status.tier, selectedPlan == .lifetimePro {
                    confirmLifetimeUpgrade = true
                } else {
                    let plan = selectedPlan
                    Task { await membership.purchase(plan) }
                }
            } label: {
                HStack {
                    if isTransacting { ProgressView().tint(NumiColor.accentDeep) }
                    Text(NumiLocalized.string(purchaseTitleKey))
                    if canPurchase, let product = selectedProduct {
                        Text(product.displayPrice)
                    }
                }
            }
            .buttonStyle(NumiActionStyle())
            .disabled(!canPurchase)
            .accessibilityIdentifier("membership.purchase")

            if legalLinks == nil {
                Text(NumiLocalized.string("membership.commerce.legal.required"))
            } else if let errorKey = membership.productErrorKey {
                Text(NumiLocalized.string(errorKey))
            } else {
                Text(NumiLocalized.string(selectedPlan == .lifetimePro ? "membership.commerce.lifetime.note" : "membership.commerce.renewal.note"))
            }
            legalButtons
        }
        .font(NumiFont.caption)
        .foregroundStyle(NumiColor.textSecondary)
        .multilineTextAlignment(.center)
        .animation(NumiMotion.press(reduce: reduceMotion), value: selectedPlan)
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

    private var purchaseTitleKey: String {
        if isTransacting { return "membership.commerce.processing" }
        if status.tier == .proLifetime { return "membership.pro.active" }
        if case .proRecurring(let plan, _) = status.tier, plan == selectedPlan { return "membership.commerce.current.plan" }
        if legalLinks != nil && membership.state == .loadingProducts { return "membership.plan.price.pending" }
        if !canShowStore || selectedProduct == nil { return "membership.pass.unavailable" }
        return selectedPlan == .lifetimePro ? "membership.commerce.buy.lifetime" : "membership.purchase.start"
    }

    private var membershipStatusSection: some View {
        VStack(spacing: NumiSpacing.s2) {
            Text(NumiLocalized.string("membership.pro.active")).font(NumiFont.bodyStrong)
            if case .proRecurring(_, let expiration) = status.tier {
                if let expiration {
                    HStack {
                        Text(NumiLocalized.string("membership.commerce.period.end"))
                        Text(expiration, style: .date)
                    }.font(NumiFont.footnote)
                }
                Button {
                    if let url = URL(string: "https://apps.apple.com/account/subscriptions") { openURL(url) }
                } label: {
                    Text(NumiLocalized.string("membership.commerce.manage"))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(NumiPressStyle())
            }
        }
        .foregroundStyle(NumiColor.accentDeep)
        .padding(NumiSpacing.s3)
        .frame(maxWidth: .infinity)
        .background(NumiPaper(fill: NumiColor.controlFill))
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

    private var comparisonRows: [MembershipComparisonRow] {
        [
            .init(id: "ledgers", titleKey: "membership.comparison.ledgers", free: .text("membership.comparison.two"), pro: .text("membership.pass.unlimited")),
            .init(id: "accounts", titleKey: "membership.comparison.accounts", free: .text("membership.comparison.twenty"), pro: .text("membership.pass.unlimited")),
            .init(id: "subscriptions", titleKey: "membership.comparison.subscriptions", free: .text("membership.comparison.three"), pro: .text("membership.pass.unlimited")),
            .init(id: "installments", titleKey: "membership.comparison.installments", free: .text("membership.comparison.two"), pro: .text("membership.pass.unlimited")),
            .init(id: "premiumThemes", titleKey: "membership.comparison.themes", free: .text("membership.comparison.one")),
            .init(id: "insightsReport", titleKey: "membership.comparison.insightsReport", free: .unavailable),
            .init(id: "encryptedBackup", titleKey: "membership.comparison.encryptedBackup", free: .unavailable),
            .init(id: "bookkeeping", titleKey: "membership.comparison.bookkeeping", free: .check),
            .init(id: "dataExport", titleKey: "membership.comparison.dataExport", free: .check),
            .init(id: "privacy", titleKey: "membership.comparison.privacy", free: .check)
        ]
    }
}

enum MembershipBenefitAvailability: Equatable {
    case included
    case preview

    /// A preview is shown for product discovery only; it must never be presented as
    /// an entitlement included in the active Pro product.
    var previewBadgeKey: String? {
        switch self {
        case .included: nil
        case .preview: "membership.benefit.preview.notIncluded"
        }
    }
}

struct MembershipBenefit: Equatable, Identifiable {
    let id: String
    let icon: String
    let titleKey: String
    let detailKey: String
    let palette: MembershipHeroPalette
    let availability: MembershipBenefitAvailability

    static let included = paywallBenefits.filter { $0.availability == .included }
    static let previews = paywallBenefits.filter { $0.availability == .preview }

    static let paywallBenefits: [MembershipBenefit] = [
        .init(
            id: MembershipCommercialOffering.unlimitedOrganization.rawValue,
            icon: "book.fill",
            titleKey: "membership.benefit.unlimited.title",
            detailKey: "membership.benefit.unlimited.detail",
            palette: .sunset,
            availability: .included
        ),
        .init(
            id: "scheduledBills",
            icon: "calendar.badge.checkmark",
            titleKey: "membership.benefit.scheduledBills.title",
            detailKey: "membership.benefit.scheduledBills.detail",
            palette: .violet,
            availability: .included
        ),
        .init(
            id: "currencyPreview",
            icon: "globe.americas.fill",
            titleKey: "membership.benefit.currency.title",
            detailKey: "membership.benefit.currency.detail",
            palette: .sky,
            availability: .preview
        ),
        .init(
            id: "cloudSyncPreview",
            icon: "icloud.and.arrow.up",
            titleKey: "membership.benefit.sync.title",
            detailKey: "membership.benefit.sync.detail",
            palette: .indigo,
            availability: .preview
        ),
        .init(
            id: "aiQuickRecordPreview",
            icon: "sparkles",
            titleKey: "membership.benefit.ai.title",
            detailKey: "membership.benefit.ai.detail",
            palette: .coral,
            availability: .preview
        ),
        .init(
            id: MembershipCommercialOffering.premiumThemes.rawValue,
            icon: "paintpalette.fill",
            titleKey: "membership.benefit.themes.title",
            detailKey: "membership.benefit.themes.detail",
            palette: .teal,
            availability: .included
        ),
        .init(
            id: MembershipCommercialOffering.encryptedBackup.rawValue,
            icon: "lock.shield",
            titleKey: "membership.benefit.security.title",
            detailKey: "membership.benefit.security.detail",
            palette: .mint,
            availability: .included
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

private struct MembershipPass: View {
    let tier: MembershipTier
    let showExample: (MembershipBenefit) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduce
    @ObservedObject private var theme = NumiThemeController.shared
    @State private var appeared = false

    private var caption: String {
        switch tier {
        case .free: "membership.pass.name"
        case .proLifetime: "membership.plan.lifetime.term"
        case .proRecurring(let plan, _): plan == .monthlyPro ? "membership.plan.monthly" : "membership.plan.yearly"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            cover
            NumiInsetDivider(leadingInset: 15, trailingInset: 15)
                .overlay {
                    HStack {
                        Circle().fill(NumiColor.surfacePage)
                        Spacer()
                        Circle().fill(NumiColor.surfacePage)
                    }
                    .frame(height: 18)
                    .padding(.horizontal, -9)
                }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4),
                                     count: typeSize.isAccessibilitySize ? 1 : (typeSize >= .xxLarge ? 2 : 4)),
                      spacing: NumiSpacing.s2) {
                ForEach(MembershipBenefit.included) { benefit in
                    Button { showExample(benefit) } label: {
                        VStack(spacing: 5) {
                            NumiSymbol(systemName: benefit.icon, size: 34)
                            Text(NumiLocalized.string("membership.pass." + benefit.id))
                                .font(NumiFont.footnote.weight(.semibold))
                                .foregroundStyle(NumiColor.textPrimary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity, minHeight: 60)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(NumiPressStyle(orange: true))
                    .accessibilityLabel(NumiLocalized.string(benefit.titleKey))
                    .accessibilityHint(NumiLocalized.string("membership.demo.open"))
                    .accessibilityIdentifier("membership.example." + benefit.id)
                }
            }
            .padding(NumiSpacing.s3)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(NumiLocalized.string("membership.benefits.title"))
        }
        .background(NumiColor.surfaceCard)
        .clipShape(NumiPaperShape(radius: NumiRadius.card))
        .overlay(NumiPaperShape(radius: NumiRadius.card).strokeBorder(NumiColor.paperStroke).allowsHitTesting(false))
        .onAppear { appeared = true }
    }

    private var cover: some View {
        let stacked = typeSize >= .xxLarge
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            VStack(alignment: .leading, spacing: NumiSpacing.s2) {
                Text(NumiLocalized.string("membership.details.title"))
                    .font(NumiFont.rounded(size: 33, weight: .bold))
                    .lineLimit(1).minimumScaleFactor(0.65)
                    .foregroundStyle(NumiColor.textPrimary)
                    .overlay(alignment: .topTrailing) {
                        PassCrown()
                            .fill(NumiColor.passGold)
                            .overlay(PassCrown().stroke(NumiColor.pupInk, style: StrokeStyle(lineWidth: 1.7, lineJoin: .round)))
                            .frame(width: 27, height: 18)
                            .rotationEffect(.degrees(12))
                            .offset(x: -8, y: -15)
                            .accessibilityHidden(true)
                    }
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("membership.details.title")
                HStack(spacing: 5) {
                    PicnicIcon(name: tier.isPro ? "seal" : "flower", size: 18)
                    Text(NumiLocalized.string(caption))
                        .font(NumiFont.bodySmall.weight(.semibold))
                }
                .foregroundStyle(NumiColor.textPrimary)
                .accessibilityIdentifier("membership.pass.status")
            }
            .padding(.leading, stacked ? 0 : NumiSpacing.s4)
            .padding(.top, 26)
            .padding(.bottom, stacked ? 0 : 36)
            .frame(maxWidth: .infinity, alignment: stacked ? .center : .leading)
            PicnicArt.image("scene2")
                .resizable().scaledToFit()
                .frame(maxWidth: stacked ? 150 : .infinity)
                .padding(.trailing, stacked ? 0 : 6)
                .padding(.top, 16)
                .scaleEffect(appeared || reduce ? 1 : 0.88, anchor: .bottom)
                .animation(NumiMotion.orange(reduce: reduce), value: appeared)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isImage)
                .accessibilityLabel(NumiLocalized.string("membership.pass.name"))
                .accessibilityIdentifier("membership.hero.illustration")
        }
        .frame(maxWidth: .infinity, minHeight: 148)
        .background(alignment: .bottom) {
            PicnicArt.image("meadow").resizable().frame(height: 62)
                .opacity(theme.colorScheme == .dark ? 0.5 : 1)
                .accessibilityHidden(true)
        }
        .background(NumiColor.sky)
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
    let yearlySavingsPercent: Int?

    private var termKey: String {
        switch plan {
        case .monthlyPro: "membership.plan.monthly.term"
        case .yearlyPro: "membership.plan.yearly.term"
        case .lifetimePro: "membership.plan.lifetime.term"
        }
    }

    private var billingKey: String {
        switch plan {
        case .monthlyPro: "membership.pass.monthly"
        case .yearlyPro: "membership.pass.yearly"
        case .lifetimePro: "membership.commerce.once"
        }
    }

    var body: some View {
        VStack(spacing: NumiSpacing.s2) {
            HStack(spacing: 4) {
                if plan == .yearlyPro {
                    Text(yearlySavingsPercent.map { NumiLocalized.string("membership.plan.yearly.savings", $0) }
                         ?? NumiLocalized.string("membership.plan.yearly.badge"))
                        .font(NumiFont.caption.weight(.bold))
                        .foregroundStyle(NumiColor.accentDeep)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                NumiSymbol(systemName: isSelected ? "checkmark.circle.fill" : "circle", size: 20)
                    .foregroundStyle(isSelected ? NumiColor.accentDeep : NumiColor.textTertiary)
            }
            Text(NumiLocalized.string(termKey))
                .font(NumiFont.bodyStrong)
                .foregroundStyle(NumiColor.textPrimary)
            if let price {
                Text(price)
                    .font(NumiFont.title)
                    .foregroundStyle(NumiColor.accentDeep)
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            Text(NumiLocalized.string(billingKey))
                .font(NumiFont.footnote)
                .foregroundStyle(NumiColor.textSecondary)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, NumiSpacing.s2)
        .padding(.vertical, NumiSpacing.s3)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .numiChoice(selected: isSelected)
    }
}

private struct MembershipComparisonRow: Identifiable {
    enum Value { case check, unavailable, text(String) }
    let id: String
    let titleKey: String
    let free: Value
    var pro: Value = .check
}

private struct MembershipComparisonRowView: View {
    let row: MembershipComparisonRow
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                accessibilitySizeLayout
            } else {
                standardLayout
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary)
    }

    private var standardLayout: some View {
        HStack(spacing: NumiSpacing.s2) {
            Text(NumiLocalized.string(row.titleKey))
                .font(NumiFont.bodySmall)
                .foregroundStyle(NumiColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: NumiSpacing.s1)
            value(row.free).frame(width: 58)
            value(row.pro).frame(width: 58)
        }
        .padding(.vertical, NumiSpacing.s3)
    }

    private var accessibilitySizeLayout: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s2) {
            Text(NumiLocalized.string(row.titleKey))
                .font(NumiFont.bodySmall)
                .foregroundStyle(NumiColor.textSecondary)
            HStack(spacing: NumiSpacing.s4) {
                comparisonStatus(title: NumiLocalized.string("membership.comparison.free"), value: row.free)
                comparisonStatus(title: "Pro", value: row.pro)
            }
        }
        .padding(.vertical, NumiSpacing.s3)
    }

    private func comparisonStatus(title: String, value: MembershipComparisonRow.Value) -> some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s1) {
            Text(title)
                .font(NumiFont.caption)
                .foregroundStyle(NumiColor.textTertiary)
            self.value(value)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func value(_ value: MembershipComparisonRow.Value) -> some View {
        switch value {
        case .check: availabilityIcon(isIncluded: true)
        case .unavailable: availabilityIcon(isIncluded: false)
        case .text(let key):
            Text(NumiLocalized.string(key))
                .font(NumiFont.footnote)
                .foregroundStyle(key == "membership.pass.unlimited" ? NumiColor.accentDeep : NumiColor.textSecondary)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)
        }
    }

    private func availabilityIcon(isIncluded: Bool) -> some View {
        NumiSymbol(systemName: isIncluded ? "checkmark.circle.fill" : "minus.circle.fill", size: 21)
            .foregroundStyle(isIncluded ? NumiColor.accentDeep : NumiColor.textTertiary)
    }

    private var accessibilitySummary: String {
        "\(NumiLocalized.string(row.titleKey)). \(NumiLocalized.string("membership.comparison.free")): \(valueDescription(row.free)). Pro: \(valueDescription(row.pro))"
    }

    private func valueDescription(_ value: MembershipComparisonRow.Value) -> String {
        switch value {
        case .check: NumiLocalized.string("membership.comparison.included")
        case .unavailable: NumiLocalized.string("membership.comparison.notIncluded")
        case .text(let key): NumiLocalized.string(key)
        }
    }
}
