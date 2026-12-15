import SwiftUI
import Observation
import NumiCore

/// UI tests seed a writable preference once per isolated store. Command-line
/// defaults would take priority over every subsequent tap in Appearance.
public enum NumiAppearancePreferences {
    public static let themeKey = "app.theme.id"
    public static let modeKey = "app.colorSchemeMode"

    public static let store: UserDefaults = {
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        if let id = environment["NUMI_UI_TEST_STORE_ID"], !id.isEmpty,
           let defaults = UserDefaults(suiteName: "Numi.UITests.Appearance." + id) {
            if defaults.object(forKey: themeKey) == nil, let theme = environment["NUMI_UI_TEST_THEME"] {
                defaults.set(theme, forKey: themeKey)
            }
            if defaults.object(forKey: modeKey) == nil, let mode = environment["NUMI_UI_TEST_MODE"] {
                defaults.set(mode, forKey: modeKey)
            }
            return defaults
        }
        #endif
        return .standard
    }()
}

// MARK: - Theme Controller

public final class NumiThemeController: ObservableObject, Observable {
    public static let shared = NumiThemeController()

    // Keep the existing Combine publishers. Views reading NumiColor directly
    // also need a dependency even when SwiftUI reuses the same row or sheet.
    private let observation = ObservationRegistrar()
    @Published public private(set) var theme: NumiTheme
    @Published public private(set) var colorScheme: ColorScheme = .light

    private init(initialTheme: NumiTheme = .default) {
        theme = initialTheme
    }

    public func apply(theme: NumiTheme) {
        guard self.theme != theme else { return }
        observation.withMutation(of: self, keyPath: \.currentPalette) {
            self.theme = theme
        }
    }

    public func updateColorScheme(_ scheme: ColorScheme) {
        guard self.colorScheme != scheme else { return }
        observation.withMutation(of: self, keyPath: \.currentPalette) {
            self.colorScheme = scheme
        }
    }

    /// 当前生效的 palette
    public var currentPalette: ThemePalette {
        observation.access(self, keyPath: \.currentPalette)
        return theme.palette(for: colorScheme)
    }
}

// MARK: - Theme Scope

public struct NumiThemeScope<Content: View>: View {
    @ObservedObject private var controller = NumiThemeController.shared
    @AppStorage(NumiAppearancePreferences.modeKey, store: NumiAppearancePreferences.store) private var colorSchemeMode: ColorSchemeMode = .system
    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(\.accessibilityReduceMotion) private var reduce

    private let theme: NumiTheme
    private let content: () -> Content

    public init(theme: NumiTheme, @ViewBuilder content: @escaping () -> Content) {
        self.theme = theme
        self.content = content
    }

    public var body: some View {
        let resolvedScheme = colorSchemeMode.resolve(systemScheme: systemColorScheme)

        content()
            .environmentObject(controller)
            .tint(NumiColor.accentDeep)
            .toggleStyle(NumiSwitchStyle())
            .font(NumiFont.body)
            .foregroundStyle(NumiColor.textPrimary)
            .animation(NumiMotion.palette(reduce: reduce), value: theme.id)
            #if DEBUG
            .overlay(alignment: .topLeading) {
                if ProcessInfo.processInfo.environment["NUMI_UI_TEST_STORE_ID"] != nil {
                    Text(controller.theme.id)
                        .font(NumiFont.caption)
                        .foregroundStyle(.clear)
                        .allowsHitTesting(false)
                        .accessibilityIdentifier("app.theme.active")
                        .accessibilityValue(systemColorScheme == .dark ? "dark" : "light")
                }
            }
            #endif
            .onAppear {
                controller.apply(theme: theme)
                controller.updateColorScheme(resolvedScheme)
            }
            .onChange(of: theme.id) { _, _ in
                controller.apply(theme: theme)
            }
            .onChange(of: systemColorScheme) { _, newValue in
                controller.updateColorScheme(colorSchemeMode.resolve(systemScheme: newValue))
            }
            .onChange(of: colorSchemeMode) { _, _ in
                controller.updateColorScheme(colorSchemeMode.resolve(systemScheme: systemColorScheme))
            }
    }
}
