import SwiftUI
import NumiCore

struct AutomaticBackupSection: View {
    let export: () -> BookkeepingSnapshot
    let share: (URL) -> Void
    let restore: (URL, String) -> Void
    let didCreate: () -> Void
    let paywall: (MembershipPaywallContext) -> Void
    @State private var restorePassword = ""
    @ObservedObject private var controller = AutomaticBackupController.shared
    @ObservedObject private var membership = MembershipController.shared
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var setup = false
    @State private var replacing = false
    @State private var stopping = false
    @State private var password = ""
    @State private var confirmation = ""
    @State private var interval = 7
    @State private var selectedForDeletion: AutomaticBackupStore.Copy?

    var body: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            Text(NumiLocalized.string("auto.title")).numiSectionHeading()
            VStack(alignment: .leading, spacing: NumiSpacing.s3) {
                HStack {
                    NumiSymbol(systemName: "lock.doc", size: 24).numiIconTile()
                    Text(NumiLocalized.string("auto.local")).font(NumiFont.bodyStrong)
                    Text(NumiLocalized.string("auto.savedCount", controller.copies.count, AutomaticBackupStore.capacity))
                        .numiBadge()
                        .accessibilityIdentifier("backup.auto.count")
                    Spacer()
                    if controller.busy { ProgressView() }
                    Toggle(NumiLocalized.string("auto.title"), isOn: Binding(
                        get: { controller.days > 0 },
                        set: { requested in
                            guard requested else { stopping = true; return }
                            switch membership.decision(for: .openEncryptedBackup) {
                            case .granted: requestBackup()
                            case .blocked(let context): paywall(context)
                            }
                        }
                    ))
                    .toggleStyle(NumiSwitchStyle(showsLabel: false))
                    .accessibilityIdentifier("backup.auto.toggle")
                }
                if controller.days > 0 {
                    scheduleControls
                }
                Text(NumiLocalized.string("auto.details"))
                    .foregroundStyle(NumiColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if controller.failed { failure }
            }
            .font(NumiFont.footnote)
            .padding(NumiSpacing.s4)
            .numiCard()
            if !controller.copies.isEmpty {
                SecureField(NumiLocalized.string("auto.original"), text: $restorePassword)
                    .textFieldStyle(NumiTextFieldStyle())
                    .font(NumiFont.body)
                    .accessibilityIdentifier("backup.auto.password")
                ForEach(controller.copies) { copy in copyRow(copy) }
            }
        }
        .foregroundStyle(NumiColor.textPrimary)
        .disabled(controller.busy)
        .animation(NumiMotion.panel(reduce: reduce), value: controller.copies)
        .animation(NumiMotion.panel(reduce: reduce), value: controller.days > 0)
        .onAppear { controller.refresh() }
        .numiPrompt(NumiLocalized.string("auto.rotate.title"), isPresented: $replacing,
                    message: rotationMessage,
                    confirm: NumiLocalized.string(controller.days > 0 ? "auto.now" : "auto.rotate.setup"),
                    icon: "restore", identifier: "backup.auto.rotate", action: performBackup)
        .numiSheet(isPresented: $setup, onDismiss: { password = ""; confirmation = "" }) { setupSheet }
        .numiPrompt(NumiLocalized.string("auto.stop"), isPresented: $stopping,
                    message: NumiLocalized.string("auto.stopInfo"), confirm: NumiLocalized.string("auto.disable"),
                    identifier: "backup.auto.stop", action: { Task { await controller.disable() } })
        .numiPrompt(NumiLocalized.string("auto.delete"), isPresented: Binding(
            get: { selectedForDeletion != nil },
            set: { if !$0 { selectedForDeletion = nil } }
        ), confirm: NumiLocalized.string("common.delete"), destructive: true, action: { [selectedForDeletion] in
            if let selectedForDeletion { controller.remove(selectedForDeletion) }
        })
    }

    private var rotationMessage: String {
        let dates = AutomaticBackupStore.retiringCopies(from: controller.copies).map {
            $0.date.numiFormatted(.dateTime.year().month().day().hour().minute().second())
        }
        return NumiLocalized.string("auto.rotate.message", dates.joined(separator: "、"))
    }

    private func requestBackup() {
        guard !controller.busy, controller.refresh() else { return }
        if controller.copies.count >= AutomaticBackupStore.capacity { replacing = true }
        else { performBackup() }
    }

    private func performBackup() {
        if controller.days == 0 {
            setup = true
        } else {
            Task {
                if await controller.backUpNow(export: export) { didCreate() }
            }
        }
    }

    @ViewBuilder private var scheduleControls: some View {
        switch controller.availability {
        case .checking:
            ProgressView()
        case .paused:
            Text(NumiLocalized.string("auto.paused"))
                .foregroundStyle(NumiColor.accentDeep)
                .accessibilityIdentifier("backup.auto.paused")
        case .migrating:
            Text(NumiLocalized.string("auto.migrating")).foregroundStyle(NumiColor.accentDeep)
        case .available:
            NumiTabs(selection: Binding(get: { controller.days }, set: { controller.changeInterval(to: $0) }),
                     values: AutomaticBackupStore.intervals, prefix: "backup.auto.interval.") {
                NumiLocalized.string("backup.reminder.interval.\($0)")
            }
            TimelineView(.everyMinute) { _ in
                if let schedule = AutomaticBackupStore.schedule(days: controller.days, copies: controller.copies) {
                    VStack(spacing: NumiSpacing.s2) {
                        if let last = schedule.latest {
                            scheduleRow("auto.latest", value: dateText(last))
                        }
                        scheduleRow("auto.next", value: schedule.isDue ? NumiLocalized.string("auto.due") : dateText(schedule.next))
                    }
                }
            }
            Button(NumiLocalized.string("auto.now"), action: requestBackup)
                .buttonStyle(NumiActionStyle(icon: "sticker19"))
                .accessibilityIdentifier("backup.auto.now")
        }
    }

    private func scheduleRow(_ key: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(NumiLocalized.string(key)).foregroundStyle(NumiColor.textSecondary)
            Spacer(minLength: NumiSpacing.s2)
            Text(value).multilineTextAlignment(.trailing)
        }
        .font(NumiFont.bodySmall)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("backup." + key)
    }

    private func dateText(_ date: Date) -> String {
        date.numiFormatted(.dateTime.year().month().day().hour().minute())
    }

    private var failure: some View {
        Text(NumiLocalized.string("auto.failed")).font(NumiFont.footnote).foregroundStyle(NumiColor.negativeText)
    }

    private var setupSheet: some View {
        NumiBottomSheet(title: NumiLocalized.string("auto.title"), onDismiss: { setup = false }) {
            VStack(alignment: .leading, spacing: NumiSpacing.s4) {
                Text(NumiLocalized.string("auto.keychain")).font(NumiFont.bodySmall)
                NumiTabs(selection: $interval, values: AutomaticBackupStore.intervals, prefix: "backup.auto.days.") {
                    NumiLocalized.string("backup.reminder.interval.\($0)")
                }
                SecureField(NumiLocalized.string("backup.set.password"), text: $password)
                    .accessibilityIdentifier("backup.auto.new")
                SecureField(NumiLocalized.string("auto.confirm"), text: $confirmation)
                    .accessibilityIdentifier("backup.auto.repeat")
                if controller.failed { failure }
                Button(NumiLocalized.string("auto.start")) {
                    Task {
                        await controller.enable(days: interval, password: password, export: export)
                        if controller.days > 0 { setup = false }
                    }
                }
                .buttonStyle(NumiActionStyle(icon: "sticker19"))
                .disabled(password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password != confirmation)
                .accessibilityIdentifier("backup.auto.start")
            }
            .font(NumiFont.body)
            .textFieldStyle(NumiTextFieldStyle())
            .padding(NumiSpacing.s4)
        }
        .disabled(controller.busy)
        .interactiveDismissDisabled(controller.busy)
        .presentationDetents([.height(460), .large])
    }

    private func copyRow(_ copy: AutomaticBackupStore.Copy) -> some View {
        VStack(spacing: NumiSpacing.s2) {
            HStack {
                NumiSymbol(systemName: "lock.doc", size: 22).numiIconTile()
                VStack(alignment: .leading, spacing: 3) {
                    Text(copy.date.numiFormatted(.dateTime.year().month().day().hour().minute().second()))
                        .font(NumiFont.bodyStrong)
                    Text(copy.byteCount.formatted(.byteCount(style: .file).locale(NumiLocalized.currentLocale)))
                        .font(NumiFont.footnote)
                        .foregroundStyle(NumiColor.textSecondary)
                        .accessibilityIdentifier("backup.auto.size")
                }
                Spacer()
                Button { selectedForDeletion = copy } label: {
                    NumiSymbol(systemName: "trash", size: 20).foregroundStyle(NumiColor.negativeText)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(NumiPressStyle())
                .accessibilityLabel(NumiLocalized.string("common.delete"))
                .accessibilityIdentifier("backup.auto.delete")
            }
            HStack {
                Button(NumiLocalized.string("auto.share")) { share(copy.url) }
                    .buttonStyle(NumiActionStyle(primary: false))
                    .accessibilityIdentifier("backup.auto.share")
                Button(NumiLocalized.string("auto.review")) {
                    restore(copy.url, restorePassword)
                    restorePassword = ""
                }
                    .buttonStyle(NumiActionStyle())
                    .disabled(restorePassword.isEmpty || copy.byteCount == 0)
                    .accessibilityIdentifier("backup.auto.review")
            }
        }
        .padding(NumiSpacing.s3)
        .numiCard()
    }
}
