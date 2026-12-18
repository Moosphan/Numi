import SwiftUI
import NumiCore

struct ShortcutSetupView<Rehearsal: View, Activity: View>: View {
    private enum Mode: String, CaseIterable { case screen, phrase, messages }
    @ObservedObject private var theme = NumiThemeController.shared
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.openURL) private var openURL
    @State private var mode = Mode.screen
    @State private var failed = false
    let rehearsal: () -> Rehearsal
    @ViewBuilder let activity: (Bool) -> Activity

    private func text(_ key: String) -> String { NumiLocalized.string("quickSetup." + key) }
    private func copy(_ key: String) -> String { text(mode.rawValue + "." + key) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NumiSpacing.s4) {
                NumiTabs(selection: $mode, values: Mode.allCases, prefix: "quickSetup.tab.") { text($0.rawValue) }
                instructions
                    .id(mode)
                    .transition(reduce ? .identity : .opacity)
            }
            .padding(NumiSpacing.s4)
            .padding(.bottom, 120)
            .animation(NumiMotion.feedback(reduce: reduce), value: mode)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(NumiColor.textPrimary)
        .background(NumiColor.surfacePage)
        .navigationTitle(text("title"))
        .modifier(LargeTitleNavigationChrome())
    }

    private var instructions: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s4) {
            HStack(spacing: NumiSpacing.s3) {
                NumiCompanion(.searching, size: 68)
                VStack(alignment: .leading, spacing: NumiSpacing.s1) {
                    Text(copy("intro")).font(NumiFont.title)
                    Text(copy("detail")).font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                }
            }
            if mode != .phrase { activity(mode == .messages) }
            if mode != .messages {
                VStack(alignment: .leading, spacing: NumiSpacing.s4) {
                    if mode == .screen {
                        step(1, "capture")
                        step(2, "draft")
                        step(3, "bind")
                    } else {
                        step(1, "input")
                        step(2, "record")
                        NavigationLink(destination: rehearsal) {
                            Text(NumiLocalized.string("siri.try.title"))
                        }
                        .buttonStyle(NumiActionStyle(primary: false, icon: "mic"))
                        .accessibilityIdentifier("quickSetup.try")
                    }
                    #if os(iOS)
                    Button(text("create")) {
                        guard let url = URL(string: "shortcuts://create-shortcut") else { return }
                        openURL(url) { accepted in failed = !accepted }
                    }
                    .buttonStyle(NumiActionStyle(icon: "add"))
                    .accessibilityIdentifier("quickSetup.create")
                    if failed {
                        Text(text("failed")).font(NumiFont.bodySmall).foregroundStyle(NumiColor.negativeText)
                    }
                    #endif
                }
                .padding(NumiSpacing.s4)
                .numiCard()
                HStack(alignment: .top, spacing: NumiSpacing.s2) {
                    PicnicIcon(name: "shield", size: 20)
                    Text(copy("privacy")).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                        .accessibilityIdentifier("quickSetup.privacy")
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func step(_ number: Int, _ key: String) -> some View {
        HStack(alignment: .top, spacing: NumiSpacing.s3) {
            Text(String(number)).font(NumiFont.bodyStrong)
                .frame(width: 30, height: 30).background(NumiPaper(fill: NumiColor.iconBackground))
            VStack(alignment: .leading, spacing: NumiSpacing.s1) {
                Text(copy(key)).font(NumiFont.bodyStrong)
                    .accessibilityIdentifier("quickSetup." + key)
                Text(copy(key + "Hint")).font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
            }
        }
    }
}
