import SwiftUI
import NumiCore

enum ProfileAvatar: String, CaseIterable {
    case rest, ledger, analysis, savings

    var scene: PicnicScene {
        switch self {
        case .rest: .rest
        case .ledger: .ledger
        case .analysis: .analysis
        case .savings: .savings
        }
    }

    var name: String { NumiLocalized.string("setting.profile.avatar." + rawValue) }
}

enum LedgerMilestone: Equatable {
    case firstEntry
    case entries(Int)
    case streak(Int)

    init?(count: Int, streak: Int) {
        guard count > 0 else { return nil }
        if let days = [365, 100, 30, 7].first(where: { streak >= $0 }) {
            self = .streak(days)
        } else if let entries = [1000, 500, 100, 50, 10].first(where: { count >= $0 }) {
            self = .entries(entries)
        } else {
            self = .firstEntry
        }
    }

    var title: String {
        switch self {
        case .firstEntry: NumiLocalized.string("setting.profile.badge.first")
        case .entries(let count): NumiLocalized.string("setting.profile.badge.count", count)
        case .streak(let days): NumiLocalized.string("setting.profile.badge.streak", days)
        }
    }
}

struct SettingsProfile: View {
    let status: MembershipStatus
    let milestone: LedgerMilestone?
    @AppStorage("app.profile.nickname", store: NumiAppearancePreferences.store) private var nickname = ""
    @AppStorage("app.profile.avatar", store: NumiAppearancePreferences.store) private var avatar = ProfileAvatar.rest
    @State private var isEditing = false
    @Environment(\.numiPrivacyShielded) private var isShielded
    @ObservedObject private var theme = NumiThemeController.shared

    private var displayName: String {
        nickname.isEmpty ? NumiLocalized.string("setting.profile.default") : nickname
    }

    var body: some View {
        NumiPicnicHeader(scene: avatar.scene) {
            VStack(alignment: .leading, spacing: 0) {
                Button { isEditing = true } label: {
                    HStack(spacing: 6) {
                        Text(displayName)
                            .font(NumiFont.title)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        PicnicIcon(name: "pen", size: 18)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(NumiPressStyle())
                .accessibilityLabel([displayName, avatar.name, NumiLocalized.string("setting.profile.edit")].joined(separator: ", "))
                .accessibilityIdentifier("settings.profile")

                if let milestone {
                    HStack(spacing: 5) {
                        PicnicIcon(name: "flower", size: 18).accessibilityHidden(true)
                        Text(milestone.title)
                            .font(NumiFont.bodySmall)
                            .accessibilityIdentifier("settings.profile.badge")
                    }
                }

                NavigationLink { MembershipBenefitsView() } label: {
                    HStack(spacing: 5) {
                        if status.tier.isPro { PicnicIcon(name: "check", size: 15) }
                        Text(NumiLocalized.string(status.tier.isPro ? "membership.pro.active" : "setting.profile.free"))
                            .font(NumiFont.rounded(size: 13, weight: .bold))
                        PicnicIcon(name: "right", size: 13)
                    }
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .background(NumiPaper(fill: NumiColor.tabMark, radius: 8))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(NumiPressStyle())
                .accessibilityIdentifier("settings.membership")
            }
            .foregroundStyle(NumiColor.textPrimary)
        }
        .disabled(isShielded)
        .accessibilityHidden(isShielded)
        .numiSheet(isPresented: $isEditing) {
            ProfileEditor(nickname: nickname, avatar: avatar) { name, selection in
                nickname = name
                avatar = selection
            }
            .opacity(isShielded ? 0 : 1)
            .disabled(isShielded)
            .allowsHitTesting(!isShielded)
            .accessibilityHidden(isShielded)
            .animation(nil, value: isShielded)
            .presentationDetents([.medium, .large])
        }
        .onChange(of: isShielded) { _, shielded in
            guard shielded, isEditing else { return }
            var transaction = SwiftUI.Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { isEditing = false }
        }
    }
}

private struct ProfileEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var nickname: String
    @State var avatar: ProfileAvatar
    let save: (String, ProfileAvatar) -> Void

    var body: some View {
        NumiBottomSheet(
            title: NumiLocalized.string("setting.profile.edit"),
            accessibilityPrefix: "settings.profile",
            confirmAccessibilitySuffix: "save",
            dismissTitle: NumiLocalized.string("common.cancel"),
            confirmTitle: NumiLocalized.string("common.save"),
            onDismiss: { dismiss() },
            onConfirm: {
                save(nickname.trimmingCharacters(in: .whitespacesAndNewlines), avatar)
                dismiss()
            }
        ) {
            VStack(alignment: .leading, spacing: NumiSpacing.s3) {
                Text(NumiLocalized.string("setting.profile.nickname")).font(NumiFont.bodyStrong)
                TextField(NumiLocalized.string("setting.profile.default"), text: $nickname)
                    .textFieldStyle(NumiTextFieldStyle())
                    .accessibilityLabel(NumiLocalized.string("setting.profile.nickname"))
                    .accessibilityIdentifier("settings.profile.nickname")

                Text(NumiLocalized.string("setting.profile.avatar")).font(NumiFont.bodyStrong)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 60), spacing: 8)]) {
                    ForEach(ProfileAvatar.allCases, id: \.self) { option in
                        Button { avatar = option } label: {
                            PicnicArt.image("scene\(option.scene.rawValue)")
                                .resizable().scaledToFit().frame(height: 50)
                                .frame(maxWidth: .infinity).padding(.vertical, 12)
                                .background(NumiPaper(fill: option == avatar ? NumiColor.tabMark : NumiColor.surfaceCard, radius: 12))
                                .overlay(alignment: .topTrailing) {
                                    if option == avatar { PicnicIcon(name: "check", size: 18) }
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(NumiPressStyle())
                        .accessibilityLabel(option.name)
                        .accessibilityAddTraits(option == avatar ? .isSelected : [])
                        .accessibilityIdentifier("settings.profile.avatar." + option.rawValue)
                    }
                }
                Text(NumiLocalized.string("setting.profile.local"))
                    .font(NumiFont.footnote)
                    .foregroundStyle(NumiColor.textSecondary)
            }
            .padding(NumiSpacing.s4)
            .foregroundStyle(NumiColor.textPrimary)
        }
    }
}
