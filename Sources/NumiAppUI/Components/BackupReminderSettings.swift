import SwiftUI
import NumiCore

private struct OpenBackupReminderKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

extension EnvironmentValues {
    var openBackupReminder: (() -> Void)? {
        get { self[OpenBackupReminderKey.self] }
        set { self[OpenBackupReminderKey.self] = newValue }
    }
}

public extension View {
    func onOpenBackupReminder(_ action: @escaping () -> Void) -> some View {
        environment(\.openBackupReminder, action)
    }
}

struct BackupReminderSettings: View {
    var openBackup: (() -> Void)? = nil
    @ObservedObject private var reminders = BackupReminderCenter.shared
    @ObservedObject private var membership = MembershipController.shared
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var paywall: MembershipPaywallContext?

    var body: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            Text(NumiLocalized.string("backup.reminder.title")).numiSectionHeading()
            VStack(alignment: .leading, spacing: NumiSpacing.s3) {
                HStack(spacing: NumiSpacing.s3) {
                    NumiSymbol(systemName: "bell.badge", size: 25).numiIconTile()
                    Text(NumiLocalized.string("backup.reminder.enable"))
                        .font(NumiFont.bodyStrong)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Toggle(NumiLocalized.string("backup.reminder.enable"), isOn: Binding(
                        get: { reminders.enabled },
                        set: { enabled in
                            if enabled { enable() } else { reminders.setEnabled(false) }
                        }
                    ))
                    .toggleStyle(NumiSwitchStyle(showsLabel: false))
                    .accessibilityIdentifier("toggle.backup.reminder.enable")
                }
                if reminders.enabled {
                    NumiTabs(selection: Binding(get: { reminders.days }, set: { days in
                        withPro { reminders.setInterval(days) }
                    }), values: BackupReminderSchedulePolicy.intervals, prefix: "backup.reminder.days.") {
                        NumiLocalized.string("backup.reminder.interval.\($0)")
                    }
                    row("backup.reminder.latest", value: reminders.lastBackup.map(formatted)
                        ?? NumiLocalized.string("backup.reminder.none"))
                }
                feedback
            }
            .font(NumiFont.footnote)
            .foregroundStyle(NumiColor.textPrimary)
            .padding(NumiSpacing.s4)
            .numiCard()
        }
        .animation(NumiMotion.panel(reduce: reduce), value: reminders.enabled)
        .task { reminders.refresh() }
        .onChange(of: reminders.status) { _, status in
            let plans = PlanReminderCenter.shared
            switch status {
            case .scheduled, .due:
                if plans.access != .allowed { plans.reconcile() }
            case .denied, .failed:
                plans.reconcile()
            default: break
            }
        }
        .membershipPaywall(context: $paywall)
    }

    @ViewBuilder private var feedback: some View {
        switch reminders.status {
        case .off:
            message("backup.reminder.desc")
        case .checking:
            message("plan.notice.checking")
        case .scheduled(let date):
            TimelineView(.everyMinute) { clock in
                if date > clock.date {
                    row("backup.reminder.next", value: formatted(date))
                } else {
                    due
                }
            }
        case .due:
            due
        case .denied:
            message("backup.reminder.authorization.failed")
            NotificationSettingsButton()
                .font(NumiFont.bodyStrong)
                .foregroundStyle(NumiColor.accentDeep)
                .frame(minHeight: 44)
                .accessibilityIdentifier("backup.reminder.settings")
        case .failed:
            message("backup.reminder.schedule.failed")
            Button(NumiLocalized.string("backup.reminder.retry"), action: enable)
                .buttonStyle(NumiActionStyle(icon: "sticker20"))
                .accessibilityIdentifier("backup.reminder.retry")
        }
    }

    private var due: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s2) {
            message("backup.reminder.due")
            HStack(spacing: NumiSpacing.s2) {
                if let openBackup {
                    Button(NumiLocalized.string("backup.route.open"), action: openBackup)
                        .buttonStyle(NumiActionStyle(icon: "sticker19"))
                        .accessibilityIdentifier("backup.route.open")
                }
                Button(NumiLocalized.string("backup.reminder.tomorrow")) {
                    withPro { reminders.remindTomorrow() }
                }
                .buttonStyle(NumiActionStyle(primary: openBackup == nil, icon: openBackup == nil ? "sticker20" : nil))
                .accessibilityIdentifier("backup.reminder.tomorrow")
            }
        }
    }

    private func message(_ key: String) -> some View {
        Text(NumiLocalized.string(key))
            .foregroundStyle(NumiColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(key)
    }

    private func formatted(_ date: Date) -> String {
        date.numiFormatted(.dateTime.year().month().day().hour().minute())
    }

    private func row(_ key: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(NumiLocalized.string(key)).foregroundStyle(NumiColor.textSecondary)
            Spacer(minLength: NumiSpacing.s2)
            Text(value).multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(key)
    }

    private func enable() { withPro { reminders.setEnabled(true) } }

    private func withPro(_ action: () -> Void) {
        switch membership.decision(for: .openEncryptedBackup) {
        case .granted: action()
        case .blocked(let context): paywall = context
        }
    }
}
