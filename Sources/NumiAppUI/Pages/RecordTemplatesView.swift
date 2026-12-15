import SwiftUI
import NumiCore

struct RecordTemplatesView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @AppStorage("record.templatePins") private var pins = RecordPins()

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
        let (pinned, recent) = availability.templates(in: loading ? [] : history, type: type, pins: pins)
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: NumiSpacing.s3) {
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
                        ForEach(pinned) { record in row(record, pinned: true) }
                    }
                    if !recent.isEmpty {
                        Text(NumiLocalized.string("record.templates.recent")).numiSectionHeading()
                        ForEach(recent) { record in row(record, pinned: false) }
                    }
                }
                .animation(NumiMotion.tab(reduce: reduceMotion), value: pins.ids)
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
        .tint(NumiColor.accentDeep)
    }

    private func row(_ record: NumiCore.Transaction, pinned: Bool) -> some View {
        let source = RuntimeLocalizedDisplay.accountName(for: record.accountID, accounts: accounts)
        let detail = RuntimeLocalizedDisplay.transferSubtitle(for: record, accounts: accounts, fallbackSubtitle: source)
        return HStack(spacing: NumiSpacing.s2) {
            Button {
                if let draft = RecordShortcut.draft(from: record, copyAmount: true, categories: categories, accounts: accounts) {
                    use(draft)
                }
            } label: {
                HStack(spacing: NumiSpacing.s2) {
                    CategoryIconView(iconName: RuntimeLocalizedDisplay.categoryIconName(for: record, categories: categories), size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(RuntimeLocalizedDisplay.categoryName(for: record, categories: categories))
                            .font(NumiFont.bodyStrong)
                        Text(detail ?? source)
                            .foregroundStyle(NumiColor.textSecondary)
                            .font(NumiFont.footnote)
                        Text(record.occurredAt.numiFormatted(.dateTime.month().day().hour().minute()))
                            .foregroundStyle(NumiColor.textTertiary)
                            .font(NumiFont.caption)
                    }
                    Spacer(minLength: 0)
                    Text(privacy.display(record.amount))
                        .font(NumiFont.bodyStrong)
                }
                .contentShape(Rectangle())
                .foregroundStyle(NumiColor.textPrimary)
            }
            .accessibilityIdentifier("action.useTemplate.\(record.id.uuidString)")
            Button { pins.toggle(record.id) } label: {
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
