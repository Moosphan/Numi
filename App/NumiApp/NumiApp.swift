import SwiftUI
import UIKit
import UserNotifications
import NumiCore
import NumiAppUI

@main
struct NumiApp: App {
    private static let appLanguageKey = "app.language"
    @AppStorage(NumiAppearancePreferences.themeKey, store: NumiAppearancePreferences.store) private var themeID = NumiTheme.default.id
    @AppStorage(NumiAppearancePreferences.modeKey, store: NumiAppearancePreferences.store) private var colorSchemeMode: ColorSchemeMode = .system
    @AppStorage("app.language") private var languageCode: String = "system"
    @AppStorage("app.currency.default") private var defaultCurrencyCode = "CNY"
    @AppStorage("app.currency.autoUpdate") private var isAutoExchangeRateEnabled = true
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var appearanceBridge = UIKitAppearanceBridge()

    init() {
        let inbox = ReminderNotificationInbox.shared
        UNUserNotificationCenter.current().delegate = inbox
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        if let store = env["NUMI_UI_TEST_STORE_ID"], !store.isEmpty,
           let identifier = env["NUMI_UI_TEST_PLAN_TAP"] {
            inbox.receive(identifier)
        }
        #endif
        NumiFont.installNavigationFonts()
        applyLaunchOverrides()
        NumiAppUILocalization.registerBundle()
    }

    var body: some Scene {
        WindowGroup {
            NumiThemeScope(theme: NumiTheme.theme(for: themeID)) {
                RootShellView()
                    .onOpenURL { url in
                        NotificationCenter.default.post(
                            name: .init("NumiIncomingURL"),
                            object: url
                        )
                    }
            }
            .id(languageCode)
            .environment(\.locale, resolvedLocale)
            .preferredColorScheme(colorSchemeMode.swiftUIScheme)
            .task {
                appearanceBridge.start()
                applyColorScheme(colorSchemeMode)
                await MembershipController.shared.start()
                await refreshAutomaticExchangeRatesIfNeeded()
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(60)) } catch { break }
                    await MembershipController.shared.refreshStatus()
                }
            }
            .onChange(of: colorSchemeMode) { _, newValue in
                applyColorScheme(newValue)
            }
            .onChange(of: scenePhase) { _, _ in
                applyColorScheme(colorSchemeMode)
                if scenePhase == .active {
                    Task {
                        await MembershipController.shared.refreshStatus()
                        await refreshAutomaticExchangeRatesIfNeeded()
                    }
                }
            }
        }
    }

    private var resolvedLocale: Locale {
        if languageCode == "system" {
            return .autoupdatingCurrent
        }
        return Locale(identifier: languageCode)
    }

    private func refreshAutomaticExchangeRatesIfNeeded() async {
        let decision = MembershipController.shared.decision(for: .openAutoExchangeRate)
        guard AutomaticExchangeRateRefreshPolicy.shouldRefresh(
            isEnabled: isAutoExchangeRateEnabled,
            accessDecision: decision
        ) else { return }
        await ExchangeRateService.shared.fetchRatesIfNeeded(base: defaultCurrencyCode)
    }

    private func applyLaunchOverrides() {
        let environment = ProcessInfo.processInfo.environment
        guard let languageOverride = environment["NUMI_UI_TEST_APP_LANGUAGE"]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !languageOverride.isEmpty else {
            return
        }

        UserDefaults.standard.set(languageOverride, forKey: Self.appLanguageKey)
    }

    /// 通过 UIKit 层设置外观，确保系统弹窗（Menu、confirmationDialog）也能适配
    private func applyColorScheme(_ mode: ColorSchemeMode) {
        DispatchQueue.main.async {
            let style = mode.uiKitStyle
            appearanceBridge.apply(style: style)
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }
                .forEach { $0.overrideUserInterfaceStyle = style }
        }
    }
}

@MainActor
private final class UIKitAppearanceBridge: ObservableObject {
    private var isStarted = false
    private var observers: [NSObjectProtocol] = []
    private var currentStyle: UIUserInterfaceStyle = .unspecified

    func start() {
        guard !isStarted else { return }
        isStarted = true

        let center = NotificationCenter.default
        observers.append(
            center.addObserver(
                forName: UIWindow.didBecomeVisibleNotification,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                guard
                    let self,
                    let window = notification.object as? UIWindow
                else { return }

                // The observer is delivered on OperationQueue.main.
                MainActor.assumeIsolated {
                    window.overrideUserInterfaceStyle = self.currentStyle
                }
            }
        )
    }

    func apply(style: UIUserInterfaceStyle) {
        currentStyle = style
    }

    deinit {
        let center = NotificationCenter.default
        observers.forEach(center.removeObserver)
    }
}

// MARK: - ColorSchemeMode Extension

extension ColorSchemeMode {
    var swiftUIScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var uiKitStyle: UIUserInterfaceStyle {
        switch self {
        case .system: return .unspecified
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// The delegate is weakly held by iOS. Keep a tap until the first shell can consume it,
/// including when the notification launches the app before the window exists.
@MainActor
final class ReminderNotificationInbox: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = ReminderNotificationInbox()
    @Published private(set) var pending: ReminderDestination?

    func receive(_ identifier: String) {
        if let target = ReminderDestination(identifier) { pending = target }
    }

    func take() -> ReminderDestination? {
        guard let pending else { return nil }
        self.pending = nil
        return pending
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        let request = response.notification.request
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              request.trigger is UNCalendarNotificationTrigger else { return }
        await receive(request.identifier)
    }
}
