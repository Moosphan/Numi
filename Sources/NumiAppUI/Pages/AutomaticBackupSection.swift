import SwiftUI
import NumiCore

struct AutomaticBackupSection: View {
    let export: () -> BookkeepingSnapshot
    let share: (URL) -> Void
    let restore: (URL, String) -> Void
    let paywall: (MembershipPaywallContext) -> Void
    @State private var restorePassword = ""
    @ObservedObject private var controller = AutomaticBackupController.shared
    @ObservedObject private var membership = MembershipController.shared
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var setup = false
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
                    Text(NumiLocalized.string(controller.days == 0 ? "auto.local" : "backup.reminder.interval.\(controller.days)"))
                        .font(NumiFont.bodyStrong)
                    Spacer()
                    if controller.busy { ProgressView() }
                    Toggle(NumiLocalized.string("auto.title"), isOn: Binding(
                        get: { controller.days > 0 },
                        set: { requested in
                            guard requested else { stopping = true; return }
                            switch membership.decision(for: .openEncryptedBackup) {
                            case .granted: setup = true
                            case .blocked(let context): paywall(context)
                            }
                        }
                    ))
                    .toggleStyle(NumiSwitchStyle(showsLabel: false))
                    .accessibilityIdentifier("backup.auto.toggle")
                }
                Text(NumiLocalized.string("auto.details"))
                    .foregroundStyle(NumiColor.textSecondary)
                if controller.days > 0 && membership.hasResolvedStatus &&
                    membership.decision(for: .openEncryptedBackup) != .granted {
                    Text(NumiLocalized.string("auto.paused")).foregroundStyle(NumiColor.accentDeep)
                }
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
        .onAppear { controller.refresh() }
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

    private var failure: some View {
        Text(NumiLocalized.string("auto.failed")).font(NumiFont.footnote).foregroundStyle(NumiColor.negativeText)
    }

    private var setupSheet: some View {
        NumiBottomSheet(title: NumiLocalized.string("auto.title"), onDismiss: { setup = false }) {
            VStack(alignment: .leading, spacing: NumiSpacing.s4) {
                Text(NumiLocalized.string("auto.keychain")).font(NumiFont.bodySmall)
                NumiTabs(selection: $interval, values: [7, 14, 30], prefix: "backup.auto.days.") {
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
                Text(copy.date.formatted(.dateTime.year().month().day().hour().minute().locale(NumiLocalized.currentLocale)))
                    .font(NumiFont.bodyStrong)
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
                    .disabled(restorePassword.isEmpty)
                    .accessibilityIdentifier("backup.auto.review")
            }
        }
        .padding(NumiSpacing.s3)
        .numiCard()
    }
}
