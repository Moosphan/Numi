import SwiftUI
import NumiCore

struct BatchEditPage: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var typeSize
    @ObservedObject private var theme = NumiThemeController.shared
    @State private var draft: BatchEditDraft
    @State private var choosing = false
    @State private var committed = false
    @GestureState private var pull: CGFloat = 0
    private let categories: [NumiCore.Category]
    private let apply: (Set<UUID>, UUID) -> Bool

    init(draft: BatchEditDraft, categories: [NumiCore.Category], apply: @escaping (Set<UUID>, UUID) -> Bool) {
        _draft = State(initialValue: draft)
        self.categories = categories.filter { $0.kind == draft.kind && !$0.isHidden }
        self.apply = apply
    }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        scope
                        ForEach(draft.days) { day in
                            dayHeader(day)
                            dayCard(day)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 6)
                    .padding(.bottom, 16)
                }
                .accessibilityIdentifier("scroll.batchEdit")
                .onAppear {
                    if let day = draft.days.first(where: { $0.rows.contains { $0.id == draft.id } }),
                       day.id != draft.days.first?.id || day.rows.prefix(4).allSatisfy({ $0.id != draft.id }) {
                        proxy.scrollTo(draft.id, anchor: .center)
                    }
                }
            }
            footer
        }
        .background(NumiColor.surfacePage.ignoresSafeArea())
        .foregroundStyle(NumiColor.textPrimary)
        .offset(y: reduce ? 0 : pull)
        .accessibilityAction(.escape) { dismiss() }
        .numiSheet(isPresented: $choosing, onDismiss: {
            if committed { dismiss() }
        }) {
            BatchCategoryPicker(draft: draft, categories: categories) { ids, category in
                guard !committed, apply(ids, category) else { return false }
                committed = true
                return true
            }
        }
    }

    private var closeGesture: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .updating($pull) { value, state, _ in
                state = max(0, value.translation.height)
            }
            .onEnded { value in
                if value.translation.height > 75 && value.translation.height > abs(value.translation.width) {
                    dismiss()
                }
            }
    }

    private var toolbar: some View {
        HStack(spacing: 6) {
            Button { dismiss() } label: {
                HStack(spacing: 5) {
                    PicnicIcon(name: "close", size: 16).accessibilityHidden(true)
                    Text(NumiLocalized.string("common.cancel"))
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityIdentifier("action.finishBatchEdit")
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(NumiLocalized.string("batch.edit"))
                .font(NumiFont.rounded(size: 20, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .multilineTextAlignment(.center)
                .background(alignment: .bottom) {
                    NumiPaperShape(radius: 3).fill(NumiColor.tabMark)
                        .frame(height: 8).padding(.horizontal, -3).rotationEffect(.degrees(-2))
                }
                .accessibilityAddTraits(.isHeader)
            Button { draft.toggleAll() } label: {
                Text(NumiLocalized.string(draft.allSelected ? "batch.clear" : "batch.all"))
                    .foregroundStyle(NumiColor.accentDeep)
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing).contentShape(Rectangle())
            }
            .accessibilityIdentifier("batch.all")
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .font(NumiFont.bodyStrong)
        .lineLimit(2).minimumScaleFactor(0.75)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .buttonStyle(NumiPressStyle())
        .padding(.horizontal, 20)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .simultaneousGesture(closeGesture)
    }

    private var scope: some View {
        NumiPicnicHeader(scene: .ledger, compact: true) {
            VStack(alignment: .leading, spacing: 5) {
                Text(draft.period + " · " + NumiLocalized.string(draft.kind == .expense ? "record.expense" : "record.income"))
                    .font(NumiFont.rounded(size: 21, weight: .bold))
                    .minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true)
                Text(NumiLocalized.string("batch.scope", draft.ledger.localizedDisplayName, draft.count))
                    .font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("batch.scope")
    }

    private func dayHeader(_ day: BatchEditDraft.Day) -> some View {
        HStack(spacing: 8) {
            Text(day.title).font(NumiFont.bodyStrong).accessibilityAddTraits(.isHeader)
            if (day.id == "today" || day.id == "yesterday"), !typeSize.isAccessibilitySize,
               let date = day.rows.first?.transaction.occurredAt {
                Text(date.numiFormatted(.dateTime.month().day()))
                    .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
            }
            Spacer(minLength: 0)
            Button { draft.toggleDay(day) } label: {
                Text(NumiLocalized.string(draft.allSelected(in: day) ? "batch.clearDay" : "batch.day"))
                    .font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(NumiPressStyle())
            .accessibilityIdentifier("batch.day." + day.id)
        }
        .padding(.horizontal, 4).frame(minHeight: 50)
    }

    private func dayCard(_ day: BatchEditDraft.Day) -> some View {
        VStack(spacing: 0) {
            ForEach(day.rows) { row in
                if row.id != day.rows.first?.id { NumiInsetDivider(leadingInset: 14, trailingInset: 14) }
                rowButton(row).id(row.id)
            }
        }
        .background(NumiColor.surfaceCard)
        .clipShape(NumiPaperShape(radius: 20))
        .overlay(NumiPaperShape(radius: 20).strokeBorder(NumiColor.paperStroke).allowsHitTesting(false))
    }

    private func rowButton(_ row: TransactionHomeRow) -> some View {
        let selected = draft.selected.contains(row.id)
        return Button { draft.toggle(row.id) } label: {
            HStack(spacing: 12) {
                NumiCheck(selected: selected)
                NumiRecordRow(transaction: row.transaction,
                              categoryName: RuntimeLocalizedDisplay.categoryName(for: row.transaction,
                                  categories: categories, fallbackCategoryName: row.fallbackCategoryName),
                              iconName: RuntimeLocalizedDisplay.categoryIconName(for: row.transaction,
                                  categories: categories, fallbackCategoryIcon: row.fallbackIconName),
                              style: .batch)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? NumiColor.controlFillStrong.opacity(0.15) : Color.clear)
            .contentShape(Rectangle())
            .animation(NumiMotion.press(reduce: reduce), value: selected)
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityIdentifier("batch.edit.record." + row.id.uuidString)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var totalText: String {
        if privacy.isHidden { return PrivacyAmountDisplayPolicy.placeholder }
        guard let amount = draft.total else { return NumiLocalized.string("batch.unknown") }
        return privacy.display(amount)
    }

    private var footer: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                             : AnyLayout(HStackLayout(spacing: 12))
        return VStack(spacing: 6) {
            if categories.isEmpty {
                Text(NumiLocalized.string("batch.noCategories")).font(NumiFont.bodySmall)
            }
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(NumiLocalized.string("batch.edit.selected", draft.selected.count))
                        .font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                        .accessibilityIdentifier("batch.count")
                    Text(totalText)
                        .font(NumiFont.rounded(size: 21, weight: .bold))
                        .lineLimit(1).minimumScaleFactor(0.55)
                        .accessibilityIdentifier("batch.amount")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button { choosing = true } label: {
                    HStack(spacing: 8) {
                        Text(NumiLocalized.string("batch.edit.apply"))
                        PicnicIcon(name: "right", size: 16).accessibilityHidden(true)
                    }
                }
                .buttonStyle(NumiActionStyle())
                .disabled(draft.selected.isEmpty || categories.isEmpty || committed)
                .accessibilityIdentifier("action.applyBatchCategory")
            }
        }
        .padding(.horizontal, 19).padding(.top, 14).padding(.bottom, 8)
        .background(NumiColor.surfaceCard.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Divider() }
    }
}

private struct BatchCategoryPicker: View {
    let draft: BatchEditDraft
    let categories: [NumiCore.Category]
    let apply: (Set<UUID>, UUID) -> Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var target: NumiCore.Category?
    @State private var failed = false

    var body: some View {
        let changed = target.map { draft.changes(to: $0) } ?? []
        NumiBottomSheet(title: NumiLocalized.string("batch.edit.choose.category"),
                        contentMode: .fit, accessibilityPrefix: "batch.picker",
                        dismissTitle: NumiLocalized.string("common.back"), onDismiss: { dismiss() }) {
            VStack(spacing: 0) {
                ScrollView {
                    NumiCategoryGrid(categories: categories, selectedID: target?.id, compact: true) { item in
                        withAnimation(NumiMotion.feedback(reduce: reduce)) {
                            target = item
                            failed = false
                        }
                    }
                    .padding(.horizontal, 18).padding(.vertical, 4)
                }
                VStack(spacing: 13) {
                    NumiInsetDivider(leadingInset: 0, trailingInset: 0)
                    Text(message(count: changed.count))
                        .font(NumiFont.body)
                        .foregroundStyle(failed ? NumiColor.negativeText : NumiColor.textPrimary)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("batch.preview")
                    Button(NumiLocalized.string("batch.edit.preview.apply")) {
                        guard let target, !changed.isEmpty else { return }
                        if apply(changed, target.id) { dismiss() }
                        else { failed = true }
                    }
                    .buttonStyle(NumiActionStyle())
                    .disabled(changed.isEmpty)
                    .accessibilityIdentifier("action.confirmBatchCategory")
                }
                .padding(.horizontal, 18).padding(.top, 9).padding(.bottom, 8)
            }
        }
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.height(442), .large])
    }

    private func message(count: Int) -> String {
        if failed { return NumiLocalized.string("batch.failed") }
        guard let target else { return NumiLocalized.string("batch.edit.selected", draft.selected.count) }
        if count == 0 { return NumiLocalized.string("batch.unchanged") }
        return NumiLocalized.string("batch.edit.preview.message", count, target.localizedDisplayName)
    }
}
