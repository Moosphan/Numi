import SwiftUI
import NumiCore

struct RecordTemplatesView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @AppStorage(LedgerBackup.pinsKey) private var pins = RecordPins()

    @AppStorage("widget.showAmounts") private var showWidgetAmounts = false
    @AppStorage(LedgerBackup.templatesKey) private var saved = QuickTemplates()
    @State private var editing: QuickTemplate?
    let ledgerID: UUID?
    let type: TransactionType
    let history: [NumiCore.Transaction]
    let categories: [NumiCore.Category]
    let accounts: [Account]
    let loading: Bool
    let failed: Bool
    let use: (TransactionDraft) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let availability = RecordShortcut.Availability(categories: categories, accounts: accounts)
        let (legacy, recent) = availability.templates(in: loading ? [] : history, type: type, pins: pins)
        let pinned = saved.values.filter { $0.record.ledgerID == (ledgerID ?? history.first?.ledgerID) && $0.record.type == type }
        let ids = Set(pinned.map(\.id))
        let others = recent.filter { !ids.contains($0.id) }
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: NumiSpacing.s3) {
                    Toggle(NumiLocalized.string("nm.widget"), isOn: $showWidgetAmounts)
                        .toggleStyle(NumiSwitchStyle()).font(NumiFont.footnote)
                    if failed {
                        Text(NumiLocalized.string("search.load.failed")).frame(maxWidth: .infinity)
                    } else if loading {
                        ProgressView().frame(maxWidth: .infinity)
                    } else if pinned.isEmpty && recent.isEmpty {
                        Text(NumiLocalized.string("record.templates.empty"))
                            .foregroundStyle(NumiColor.textSecondary)
                            .frame(maxWidth: .infinity)
                    }
                    if !pinned.isEmpty {
                        Text(NumiLocalized.string("record.templates.pinned")).numiSectionHeading()
                        ForEach(pinned) { template in row(template.record, template: template) }
                    }
                    if !others.isEmpty {
                        Text(NumiLocalized.string("record.templates.recent")).numiSectionHeading()
                        ForEach(others) { record in row(record, template: nil) }
                    }
                }
                .animation(NumiMotion.tab(reduce: reduceMotion), value: saved.values)
                .padding(NumiSpacing.s4)
            }
            .background(NumiColor.surfacePage)
            .navigationTitle(NumiLocalized.string("record.templates.title"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NumiLocalized.string("common.cancel")) { dismiss() }
                }
            }
        }
        .task(id: legacy.map(\.id)) {
            for record in legacy.reversed() {
                saved.save(record, name: RuntimeLocalizedDisplay.categoryName(for: record, categories: categories))
                if pins.ids.contains(record.id) { pins.toggle(record.id) }
            }
        }
        .numiSheet(item: $editing) { template in
            TemplateEditor(template: template) { updated in
                if let index = saved.values.firstIndex(where: { $0.id == updated.id }) {
                    saved.values[index] = updated
                }
                editing = nil
            }
        }
        .tint(NumiColor.accentDeep)
    }

    private func row(_ record: NumiCore.Transaction, template: QuickTemplate?) -> some View {
        let pinned = template != nil
        let name = template?.name ?? RuntimeLocalizedDisplay.categoryName(for: record, categories: categories)
        let item = template ?? QuickTemplate(record: record, name: name)
        let draft = item.draft(categories: categories, accounts: accounts)
        let source = RuntimeLocalizedDisplay.accountName(for: record.accountID, accounts: accounts)
        let detail = RuntimeLocalizedDisplay.transferSubtitle(for: record, accounts: accounts, fallbackSubtitle: source)
        return HStack(spacing: NumiSpacing.s2) {
            Button {
                if let draft {
                    use(draft)
                }
            } label: {
                HStack(spacing: NumiSpacing.s2) {
                    CategoryIconView(iconName: RuntimeLocalizedDisplay.categoryIconName(for: record, categories: categories), size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name)
                            .font(NumiFont.bodyStrong)
                        Text(draft == nil ? NumiLocalized.string("nm.invalid") : detail ?? source)
                            .foregroundStyle(NumiColor.textSecondary)
                            .font(NumiFont.footnote)
                        Text(record.occurredAt.numiFormatted(.dateTime.month().day().hour().minute()))
                            .foregroundStyle(NumiColor.textTertiary)
                            .font(NumiFont.caption)
                    }
                    Spacer(minLength: 0)
                    Text(item.fixed ? privacy.display(record.amount) : "—")
                        .font(NumiFont.bodyStrong)
                }
                .contentShape(Rectangle())
                .foregroundStyle(NumiColor.textPrimary)
            }
            .accessibilityIdentifier("action.useTemplate.\(record.id.uuidString)")
            .disabled(draft == nil)
            if pinned {
                Menu {
                    Button(NumiLocalized.string("common.edit")) { editing = item }
                    Button(NumiLocalized.string("nm.top")) {
                        saved.values.removeAll { $0.id == item.id }
                        saved.values.insert(item, at: 0)
                    }
                } label: { NumiSymbol(systemName: "ellipsis.circle", size: 20).frame(width: 36, height: 44) }
            }
            Button {
                if pinned { saved.values.removeAll { $0.id == record.id } }
                else { saved.save(record, name: name) }
            } label: {
                NumiPinIcon(pinned: pinned, size: 23)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(NumiLocalized.string(pinned ? "record.templates.unpin" : "record.templates.pin"))
            .accessibilityIdentifier("action.pinTemplate.\(record.id.uuidString)")
        }
        .buttonStyle(NumiPressStyle())
        .padding(NumiSpacing.s3)
        .numiCard()
    }
}

struct TemplateEditor: View {
    @State var template: QuickTemplate
    let save: (QuickTemplate) -> Void

    var body: some View {
        VStack(spacing: NumiSpacing.s4) {
            Text(NumiLocalized.string("record.templates.title")).numiSectionHeading()
            TextField(NumiLocalized.string("nm.name"), text: $template.name).textFieldStyle(NumiTextFieldStyle())
            Toggle(NumiLocalized.string("nm.fixed"), isOn: $template.fixed).toggleStyle(NumiSwitchStyle())
                .accessibilityIdentifier("quickSetup.fixed")
            Text(NumiLocalized.string("quickSetup.amountHint")).font(NumiFont.footnote)
                .foregroundStyle(NumiColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            Button(NumiLocalized.string("common.save")) { save(template) }
                .buttonStyle(NumiActionStyle()).accessibilityIdentifier("quickSetup.saveTemplate").disabled(template.name.trimmingCharacters(in: .whitespaces).isEmpty)
        }.padding(NumiSpacing.s5).presentationDetents([.medium])
    }
}
