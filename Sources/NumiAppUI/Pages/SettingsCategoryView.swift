import SwiftUI
import NumiCore

public enum SettingsCategory: String, CaseIterable, Identifiable {
    case featureExtensions
    case dataManagement
    case appearance
    case security
    case notifications
    case aiLab

    public var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .featureExtensions: "setting.category.featureExtensions"
        case .dataManagement: "setting.category.dataManagement"
        case .appearance: "setting.category.appearance"
        case .security: "setting.category.security"
        case .notifications: "setting.category.notifications"
        case .aiLab: "setting.category.aiLab"
        }
    }

    var summaryKey: String {
        switch self {
        case .featureExtensions: "setting.category.featureExtensions.summary"
        case .dataManagement: "setting.category.dataManagement.summary"
        case .appearance: "setting.category.appearance.summary"
        case .security: "setting.category.security.summary"
        case .notifications: "setting.category.notifications.summary"
        case .aiLab: "setting.category.aiLab.summary"
        }
    }

    var iconName: String {
        switch self {
        case .featureExtensions: "puzzlepiece.extension"
        case .dataManagement: "externaldrive"
        case .appearance: "paintpalette"
        case .security: "lock.shield"
        case .notifications: "bell.badge"
        case .aiLab: "sparkles"
        }
    }
}

public struct SettingsCategoryCard: View {
    @ObservedObject private var themeController = NumiThemeController.shared
    let category: SettingsCategory

    public init(category: SettingsCategory) {
        self.category = category
    }

    public var body: some View {
        HStack(spacing: NumiSpacing.s3) {
            NumiSymbol(systemName: category.iconName, size: 36)

            VStack(alignment: .leading, spacing: 3) {
                Text(NumiLocalized.string(category.titleKey))
                    .font(NumiFont.rounded(size: 16, weight: .semibold))
                    .foregroundStyle(NumiColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(NumiLocalized.string(category.summaryKey))
                    .font(NumiFont.footnote)
                    .foregroundStyle(NumiColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 8)

            Spacer(minLength: 0)

            NumiSymbol(systemName: "chevron.right", size: 16)
                .foregroundStyle(NumiColor.textTertiary)
        }
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .padding(.horizontal, 5)
        .overlay(alignment: .bottom) {
            if category != .aiLab { NumiInsetDivider(leadingInset: 52, trailingInset: 4) }
        }
        .contentShape(Rectangle())
    }
}

public struct SettingsCategoryPage<Content: View>: View {
    @Environment(\.openBackupReminder) private var openBackup
    @ObservedObject private var themeController = NumiThemeController.shared
    @AppStorage(NumiCompanion.enabledKey) private var companion = true
    private let category: SettingsCategory
    private let content: Content

    public init(category: SettingsCategory, @ViewBuilder content: () -> Content) {
        self.category = category
        self.content = content()
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NumiSpacing.s3) {
                if category == .notifications { PlanReminderHeader() }
                Text(NumiLocalized.string(category.summaryKey))
                    .numiSectionHeading()
                    .padding(.horizontal, NumiSpacing.s1)

                VStack(spacing: 0) { content }
                    .numiCard()
                if category == .appearance {
                    Toggle(isOn: $companion) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(NumiLocalized.string("moment.title")).font(NumiFont.bodyStrong)
                            Text(NumiLocalized.string("moment.help")).font(NumiFont.footnote)
                                .foregroundStyle(NumiColor.textSecondary)
                        }
                    }.padding(NumiSpacing.s4).numiCard().accessibilityIdentifier("moment.enabled")
                }
                if category == .notifications {
                    PlanReminderSettings()
                    PlanReminderList()
                    BackupReminderSettings(openBackup: openBackup)
                }
            }
            .padding(NumiSpacing.s5)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .background(NumiColor.surfacePage)
        .navigationTitle(NumiLocalized.string(category.titleKey))
        .modifier(LargeTitleNavigationChrome())
        .accessibilityIdentifier("scroll.settingsCategory.\(category.rawValue)")
    }
}

public struct PlanSettingsView: View {
    @ObservedObject private var themeController = NumiThemeController.shared
    @AppStorage("plans.forecast.horizon.days") private var forecastHorizonDays = PlanForecastHorizon.thirtyDays.rawValue
    @AppStorage("app.subscription.requiresConfirmation") private var requiresSubscriptionConfirmation = false

    public static let preferenceKeys = (
        forecastHorizon: "plans.forecast.horizon.days",
        subscriptionConfirmation: "app.subscription.requiresConfirmation"
    )

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NumiSpacing.s5) {
                settingGroup(title: NumiLocalized.string("setting.category.planSettings.preview")) {
                    NumiTabs(selection: $forecastHorizonDays, values: PlanForecastHorizon.allCases.map(\.rawValue), prefix: "forecast.") {
                        NumiLocalized.string("plans.forecast.horizon." + String($0))
                    }.accessibilityElement(children: .contain)
                    .accessibilityIdentifier("settings.planSettings.forecastHorizon")
                }

                settingGroup(title: NumiLocalized.string("setting.category.planSettings.subscription")) {
                    Toggle(isOn: $requiresSubscriptionConfirmation) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(NumiLocalized.string("subscription.confirmation.mode"))
                                .font(NumiFont.bodyStrong)
                                .foregroundStyle(NumiColor.textPrimary)
                            Text(NumiLocalized.string("subscription.confirmation.mode.detail"))
                                .font(NumiFont.caption)
                                .foregroundStyle(NumiColor.textSecondary)
                        }
                    }
                    .tint(NumiColor.accentDeep)
                    .accessibilityIdentifier("settings.planSettings.subscriptionConfirmation")
                }
            }
            .padding(NumiSpacing.s5)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .background(NumiColor.surfacePage)
        .navigationTitle(NumiLocalized.string("setting.category.planSettings"))
        .modifier(LargeTitleNavigationChrome())
        .accessibilityIdentifier("scroll.settingsPlanSettings")
    }

    @ViewBuilder
    private func settingGroup<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            Text(title)
                .numiSectionHeading()
            VStack { content() }
                .padding(NumiSpacing.s4)
                .numiCard()
        }
    }
}

/// The same ordered rows drive category pages and search results.
enum SettingsItem: String, CaseIterable {
    case plans = "setting.category.plans"
    case planSettings = "setting.category.planSettings"
    case quickSetup = "quickSetup.title"
    case widget = "nm.widget.title"
    case ledgers = "setting.ledger"
    case categories = "setting.category"
    case accounts = "setting.account"
    case currency = "setting.multi.currency"
    case sync = "setting.icloud.sync"
    case importExport = "setting.import.export"
    case backup = "setting.local.backup"
    case language = "setting.language"
    case theme = "setting.theme"
    case privacyLock = "setting.privacy.lock"
    case unlockMethod = "setting.unlock.method"
    case changePassword = "setting.change.password"
    case autoBlur = "setting.auto.blur"
    case hideAmounts = "setting.hide.amounts"
    case installmentReminder = "setting.installment.reminder.days"
    case subscriptionReminder = "setting.subscription.reminder.days"
    case ai = "setting.ai.config"
    case siri = "siri.shortcuts.title"

    var searchKeys: [String] {
        switch self {
        case .quickSetup: [rawValue, "quickSetup.screen", "quickSetup.phrase", "quickSetup.keywords", "quickSetup.messages", "payments.sms", "payments.bank",
                           "quickSetup.templates", "merchant.library", "quickSetup.learn"]
        case .ai: [rawValue, "setting.ai.api.key", "setting.ai.provider.claude", "setting.ai.provider.deepseek", "setting.ai.provider.qwen"]
        case .privacyLock: [rawValue, "setting.lock.biometric", "setting.lock.passcode"]
        case .planSettings: [rawValue, "setting.category.planSettings.preview", "setting.category.planSettings.subscription"]
        default: [rawValue]
        }
    }
}

extension SettingsCategory {
    var items: [SettingsItem] {
        switch self {
        case .featureExtensions: [.plans, .planSettings, .quickSetup, .widget]
        case .dataManagement: [.ledgers, .categories, .accounts, .currency, .sync, .importExport, .backup]
        case .appearance: [.language, .theme]
        case .security: [.privacyLock, .unlockMethod, .changePassword, .autoBlur, .hideAmounts]
        case .notifications: [.installmentReminder, .subscriptionReminder]
        case .aiLab: [.ai, .siri]
        }
    }
}

struct SettingsSearch {
    let categories: [SettingsCategory]
    let items: [SettingsItem]

    init(query: String, available: [SettingsItem], locale: Locale = NumiLocalized.currentLocale) {
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else {
            categories = SettingsCategory.allCases
            items = []
            return
        }
        let locales = locale.language.languageCode == .english ? [locale] : [locale, Locale(identifier: "en")]
        func matches(_ key: String) -> Bool {
            locales.contains { language in
                let title = NumiLocalized.lookup(key, locale: language)
                return title.range(of: keyword, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: language) != nil
            }
        }
        categories = SettingsCategory.allCases.filter { matches($0.titleKey) || matches($0.summaryKey) }
        items = available.filter { $0.searchKeys.contains(where: matches) }
    }
}

struct SettingsSearchField: View {
    @EnvironmentObject private var bottomBar: NumiBottomAccessoryController
    @Binding var text: String
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            PicnicIcon(name: "search", size: 20).accessibilityHidden(true)
            TextField(NumiLocalized.string("setting.search"), text: $text)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .focused($focused)
                .submitLabel(.search)
                .accessibilityIdentifier("settings.search.field")
            if !text.isEmpty {
                NumiClearFieldButton(text: $text)
                    .padding(.trailing, 8)
                    .accessibilityIdentifier("settings.search.clear")
            }
        }
        .padding(.leading, 12)
        .numiField(active: focused)
        .onAppear {
            bottomBar.setHidden(true, source: .settingsSearch)
            focused = true
        }
        .onDisappear { bottomBar.setHidden(false, source: .settingsSearch) }
    }
}
