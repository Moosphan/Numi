import SwiftUI
import NumiCore

private struct OpenReminderKey: EnvironmentKey {
    static let defaultValue: (PlanReminderID) -> Void = { _ in }
}

private extension EnvironmentValues {
    var openReminder: (PlanReminderID) -> Void {
        get { self[OpenReminderKey.self] }
        set { self[OpenReminderKey.self] = newValue }
    }
}

public extension View {
    func onOpenPlanReminder(_ action: @escaping (PlanReminderID) -> Void) -> some View {
        environment(\.openReminder, action)
    }
}

struct PlanReminderList: View {
    @ObservedObject private var center = PlanReminderCenter.shared
    @Environment(\.openReminder) private var open
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let directory = center.directory, !center.enabled.isEmpty {
            TimelineView(.everyMinute) { clock in
                let rows = directory.sortedEntries(enabled: center.enabled, scheduled: center.scheduled, now: clock.date)
                if !rows.isEmpty {
                    VStack(alignment: .leading, spacing: NumiSpacing.s3) {
                        Text(NumiLocalized.string("plan.list.heading")).numiSectionHeading()
                        VStack(spacing: 0) {
                            ForEach(rows) { entry in
                                if entry.id != rows.first?.id { NumiInsetDivider(leadingInset: 64) }
                                row(entry, now: clock.date)
                            }
                        }
                        .numiCard()
                        .animation(NumiMotion.feedback(reduce: reduceMotion), value: rows.map(\.id))
                    }
                }
            }
        }
    }

    private func row(_ entry: PlanReminderDirectory.Entry, now: Date) -> some View {
        let canOpen = entry.active && entry.ledger != nil
        let icon: String = switch entry.id {
        case .subscription: "repeat"
        case .installment: "creditcard"
        }
        return HStack(spacing: NumiSpacing.s1) {
            Button {
                if center.failed.contains(entry.id) && center.access == .allowed { center.reconcile() }
                else { open(entry.id) }
            } label: {
                HStack(spacing: NumiSpacing.s3) {
                    NumiSymbol(systemName: icon, size: 28).numiIconTile()
                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.name)
                            .font(NumiFont.bodyStrong)
                            .foregroundStyle(NumiColor.textPrimary)
                        Text(status(entry, now: now))
                            .font(NumiFont.footnote)
                            .foregroundStyle(NumiColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    if canOpen { NumiSymbol(systemName: "chevron.right", size: 14) }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(NumiPressStyle())
            .disabled(!canOpen)
            .accessibilityIdentifier("reminder.item." + entry.id.identifier)
            Menu {
                Button { center.setEnabled(false, for: entry.id) } label: {
                    Label(NumiLocalized.string("plan.notice.disable"), picnicSymbol: "bell.badge")
                }
            } label: {
                NumiSymbol(systemName: "ellipsis.circle", size: 23).frame(width: 44, height: 44)
            }
            .accessibilityIdentifier("reminder.options." + entry.id.identifier)
            .accessibilityLabel(NumiLocalized.string("plan.list.manage", entry.name))
        }
        .foregroundStyle(NumiColor.accentDeep)
        .padding(.leading, NumiSpacing.s4)
        .padding(.trailing, NumiSpacing.s2)
        .padding(.vertical, NumiSpacing.s3)
    }

    private func status(_ entry: PlanReminderDirectory.Entry, now: Date) -> String {
        guard let ledger = entry.ledger else { return NumiLocalized.string("plan.list.unassigned") }
        let detail: String
        if !entry.active {
            switch entry.id {
            case .subscription: detail = NumiLocalized.string("plan.list.paused")
            case .installment: detail = NumiLocalized.string("plan.list.settled")
            }
        } else if center.access == .denied {
            detail = NumiLocalized.string("plan.notice.denied")
        } else if center.failed.contains(entry.id) {
            detail = NumiLocalized.string("plan.list.failed")
        } else if let date = center.scheduled[entry.id], date > now {
            detail = NumiLocalized.string("plan.list.scheduled", date.numiFormatted(.dateTime.month().day().hour().minute()))
        } else {
            detail = NumiLocalized.string("plan.list.waiting")
        }
        return ledger.localizedDisplayName + " · " + detail
    }
}
