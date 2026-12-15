import SwiftUI
import NumiCore
#if canImport(UIKit)
import UIKit
#endif

struct NotificationSettingsButton: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        #if os(iOS)
        Button {
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
        } label: {
            Label(NumiLocalized.string("plan.notice.settings"), picnicSymbol: "slider.horizontal.3")
        }
        .buttonStyle(NumiPressStyle())
        #endif
    }
}

private struct ReminderPermissionAction: View {
    @ObservedObject private var center = PlanReminderCenter.shared

    var body: some View {
        if center.access == .denied {
            NotificationSettingsButton()
                .accessibilityIdentifier("reminder.openSettings")
        } else if center.access == .undecided {
            Button {
                Task { await center.requestPermission() }
            } label: {
                Label(NumiLocalized.string("plan.notice.allow"), picnicSymbol: "bell.badge")
            }
            .buttonStyle(NumiPressStyle())
            .accessibilityIdentifier("reminder.allow")
        }
    }
}

struct PlanReminderHeader: View {
    @ObservedObject private var center = PlanReminderCenter.shared

    var body: some View {
        TimelineView(.everyMinute) { clock in
            let dates = center.scheduled.values.filter { $0 > clock.date }
            NumiPicnicHeader(scene: .rest) {
                VStack(alignment: .leading, spacing: NumiSpacing.s2) {
                    Text(title)
                        .font(NumiFont.bodyStrong)
                        .foregroundStyle(NumiColor.textPrimary)
                        .accessibilityIdentifier("reminder.permission")
                    Text(summary(dates))
                        .font(NumiFont.bodySmall)
                        .foregroundStyle(NumiColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("reminder.summary")
                    if center.access == .denied || center.access == .undecided {
                        ReminderPermissionAction()
                            .font(NumiFont.bodyStrong)
                            .foregroundStyle(NumiColor.accentDeep)
                            .frame(minHeight: 44)
                    }
                }
            }
        }
        .task { center.reconcile() }
    }

    private var title: String {
        switch center.access {
        case .allowed: NumiLocalized.string("plan.notice.allowed")
        case .denied: NumiLocalized.string("plan.notice.denied")
        case .undecided, .unknown: NumiLocalized.string("plan.notice.permission")
        }
    }

    private func summary(_ dates: [Date]) -> String {
        if center.access == .denied { return NumiLocalized.string("plan.notice.blocked") }
        if !center.failed.isEmpty { return NumiLocalized.string("plan.notice.failure") }
        if let first = dates.min() {
            return NumiLocalized.string("plan.notice.count", dates.count, first.numiFormatted(.dateTime.month().day().hour().minute()))
        }
        if center.enabled.isEmpty { return NumiLocalized.string("plan.notice.guide") }
        if let schedule = center.schedule, schedule.active.isDisjoint(with: center.enabled) {
            return NumiLocalized.string("plan.list.inactive")
        }
        return NumiLocalized.string("plan.notice.waiting")
    }
}

struct PlanReminderSettings: View {
    @AppStorage(PlanReminderPreferences.minute, store: PlanReminderPreferences.store) private var minute = 540
    @AppStorage(PlanReminderPreferences.details, store: PlanReminderPreferences.store) private var details = false
    @AppStorage("app.privacy.lockEnabled") private var locked = false
    @AppStorage("app.privacy.hideAmounts") private var hidden = false
    @State private var editingTime = false
    @State private var draft = Date()
    private var protected: Bool { locked || hidden }
    private var time: Date {
        Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: Date()) ?? Date()
    }

    var body: some View {
        VStack(spacing: 0) {
            Button {
                draft = time
                editingTime = true
            } label: {
                HStack(spacing: NumiSpacing.s3) {
                    NumiSymbol(systemName: "clock", size: 28).numiIconTile()
                    Text(NumiLocalized.string("plan.notice.time"))
                        .font(NumiFont.bodyStrong)
                        .foregroundStyle(NumiColor.textPrimary)
                    Spacer()
                    HStack(spacing: 4) {
                        Text(time.numiTimeText()).font(NumiFont.bodyStrong)
                        NumiSymbol(systemName: "chevron.right", size: 14)
                    }
                    .foregroundStyle(NumiColor.accentDeep)
                }
                .frame(minHeight: 44)
                .padding(.horizontal, NumiSpacing.s4)
                .padding(.vertical, NumiSpacing.s2)
                .contentShape(Rectangle())
            }
            .buttonStyle(NumiPressStyle())
            .accessibilityIdentifier("reminder.time")
            .accessibilityValue(time.numiTimeText())
            NumiInsetDivider(leadingInset: 64)
            HStack(spacing: NumiSpacing.s3) {
                NumiSymbol(systemName: "lock.shield", size: 28).numiIconTile()
                VStack(alignment: .leading, spacing: 4) {
                    Text(NumiLocalized.string("plan.notice.preview")).font(NumiFont.bodyStrong)
                    Text(NumiLocalized.string(protected ? "plan.notice.protected" : "plan.notice.previewHint"))
                        .font(NumiFont.footnote)
                        .foregroundStyle(NumiColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("reminder.previewHint")
                }
                Spacer(minLength: 0)
                Toggle(NumiLocalized.string("plan.notice.preview"), isOn: Binding(
                    get: { details && !protected }, set: { if !protected { details = $0 } }
                ))
                .toggleStyle(NumiSwitchStyle(showsLabel: false))
                .disabled(protected)
                .accessibilityIdentifier("reminder.details")
            }
            .padding(NumiSpacing.s4)
        }
        .foregroundStyle(NumiColor.textPrimary)
        .numiCard()
        .numiSheet(isPresented: $editingTime) {
            NavigationStack {
                DatePicker(NumiLocalized.string("plan.notice.time"), selection: $draft, displayedComponents: .hourAndMinute)
                    #if os(iOS)
                    .datePickerStyle(.wheel)
                    #endif
                    .labelsHidden()
                    .accessibilityIdentifier("reminder.timePicker")
                    .navigationTitle(NumiLocalized.string("plan.notice.time"))
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    #endif
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(NumiLocalized.string("common.cancel")) { editingTime = false }
                                .accessibilityIdentifier("reminder.timeCancel")
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button(NumiLocalized.string("common.done")) {
                                let components = Calendar.current.dateComponents([.hour, .minute], from: draft)
                                minute = (components.hour ?? 9) * 60 + (components.minute ?? 0)
                                editingTime = false
                            }
                            .accessibilityIdentifier("reminder.timeSave")
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
    }
}

struct PlanReminderMenuAction: View {
    let id: PlanReminderID
    @ObservedObject private var center = PlanReminderCenter.shared

    var body: some View {
        let selected = center.enabled.contains(id) || center.requesting.contains(id)
        if center.access == .denied && !selected {
            ReminderPermissionAction()
        } else {
            Button {
                center.setEnabled(!selected, for: id)
            } label: {
                Label(NumiLocalized.string(selected ? "plan.notice.disable" : "plan.notice.enable"), picnicSymbol: "bell.badge")
            }
            .accessibilityIdentifier("reminder.menu")
        }
    }
}

struct PlanReminderRow: View {
    let id: PlanReminderID
    @ObservedObject private var center = PlanReminderCenter.shared
    @Environment(\.accessibilityReduceMotion) private var reduce
    private var active: Bool { center.schedule?.active.contains(id) == true }
    private var selected: Bool { center.enabled.contains(id) || center.requesting.contains(id) }

    var body: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s2) {
            HStack(spacing: NumiSpacing.s3) {
                NumiSymbol(systemName: "bell.badge", size: 28).numiIconTile()
                VStack(alignment: .leading, spacing: 4) {
                    Text(NumiLocalized.string("plan.notice.title")).font(NumiFont.bodyStrong)
                    TimelineView(.everyMinute) { clock in
                        Text(status(at: clock.date))
                            .font(NumiFont.footnote)
                            .fixedSize(horizontal: false, vertical: true)
                            .foregroundStyle(NumiColor.textSecondary)
                            .accessibilityIdentifier("reminder.status")
                    }
                }
                Spacer(minLength: 0)
                Toggle(NumiLocalized.string("plan.notice.title"), isOn: Binding(
                    get: { selected }, set: { center.setEnabled($0, for: id) }
                ))
                .toggleStyle(NumiSwitchStyle(showsLabel: false))
                .disabled(!selected && (!active || center.access == .denied))
                .accessibilityIdentifier("reminder.toggle")
            }
            if center.access == .denied {
                ReminderPermissionAction()
                    .font(NumiFont.bodyStrong)
                    .foregroundStyle(NumiColor.accentDeep)
                    .frame(minHeight: 44)
            }
        }
        .padding(NumiSpacing.s4)
        .foregroundStyle(NumiColor.textPrimary)
        .numiCard()
        .animation(NumiMotion.feedback(reduce: reduce), value: selected)
        .task { center.reconcile() }
    }

    private func status(at now: Date) -> String {
        if center.access == .denied { return NumiLocalized.string("plan.notice.blocked") }
        if !active { return NumiLocalized.string("plan.notice.inactive") }
        if center.requesting.contains(id) { return NumiLocalized.string("plan.notice.checking") }
        if center.failed.contains(id) { return NumiLocalized.string("reminder.schedule.failed") }
        if let date = center.scheduled[id], date > now {
            return NumiLocalized.string("plan.notice.next", date.numiFormatted(.dateTime.year().month().day().hour().minute()))
        }
        if selected { return NumiLocalized.string("plan.notice.waiting") }
        if let date = center.schedule?.requests[id]?.fire, date > now {
            return NumiLocalized.string("plan.notice.previewDate", date.numiFormatted(.dateTime.month().day().hour().minute()))
        }
        return NumiLocalized.string("plan.notice.past")
    }
}

public struct DeferredPlanReminderBanner: View {
    private let backup: Bool
    private let open: () -> Void
    private let dismiss: () -> Void

    public init(backup: Bool = false, open: @escaping () -> Void, dismiss: @escaping () -> Void) {
        self.backup = backup
        self.open = open
        self.dismiss = dismiss
    }

    public var body: some View {
        HStack {
            Button {
                open()
            } label: {
                HStack {
                    NumiSymbol(systemName: "bell.badge", size: 24)
                    Text(NumiLocalized.string(backup ? "backup.route.pending" : "plan.route.pending")).font(NumiFont.bodyStrong)
                    Spacer()
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("reminder.resume")
            Button { dismiss() } label: {
                NumiSymbol(systemName: "xmark", size: 18).frame(width: 44, height: 44)
            }
            .accessibilityLabel(NumiLocalized.string("common.cancel"))
            .accessibilityIdentifier("reminder.dismiss")
        }
        .buttonStyle(NumiPressStyle())
        .foregroundStyle(NumiColor.accentDeep)
        .padding(.leading, NumiSpacing.s4)
        .numiCard()
    }
}
