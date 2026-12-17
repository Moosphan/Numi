import SwiftUI
import NumiCore

struct RecordModePicker: View {
    enum Mode: String, CaseIterable {
        case manual, templates, receipt, ai

        var title: String {
            switch self {
            case .manual: "entry.manual"
            case .templates: "record.templates.title"
            case .receipt: "split.scan"
            case .ai: "ai.quickRecord.title"
            }
        }
        var icon: String {
            switch self {
            case .manual: "pen"
            case .templates: "sticker28"
            case .receipt: "receipt"
            case .ai: "sticker21"
            }
        }
        var identifier: String {
            switch self {
            case .manual: "entry.manual"
            case .templates: "action.recordTemplates"
            case .receipt: "scan.photo"
            case .ai: "action.aiQuickRecord"
            }
        }
    }

    let receipt: Bool
    let ai: Bool
    let choose: (Mode) -> Void

    var body: some View {
        VStack(spacing: 2) {
            ForEach(Mode.allCases, id: \.self) { mode in
                if (mode != .receipt || receipt) && (mode != .ai || ai) {
                    Button { choose(mode) } label: {
                        HStack(spacing: 12) {
                            PicnicIcon(name: mode.icon, size: 27)
                            Text(NumiLocalized.string(mode.title)).font(NumiFont.rounded(size: 16, weight: .bold))
                            Spacer(minLength: 0)
                            if mode == .manual { PicnicIcon(name: "check", size: 17) }
                        }
                        .padding(.horizontal, 13).frame(maxWidth: .infinity, minHeight: 52)
                        .background {
                            if mode == .manual { NumiPaper(fill: NumiColor.tabMark, radius: 14) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(NumiPressStyle())
                    .accessibilityIdentifier(mode.identifier)
                    .accessibilityAddTraits(mode == .manual ? .isSelected : [])
                }
            }
        }
        .foregroundStyle(NumiColor.textPrimary).padding(7).frame(maxWidth: 260)
        .background(NumiPaper(fill: NumiColor.surfacePage, radius: 20))
        .shadow(color: NumiColor.floatingShadow, radius: 14, y: 6)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { choose(.manual) }
    }
}

struct RecordCategoryPicker: View {
    let categories: [NumiCore.Category]
    let selectedID: UUID?
    let editingPins: Bool
    @Binding var pins: RecordPins
    let choose: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var query = ""
    @FocusState private var searching: Bool

    var body: some View {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let results = text.isEmpty ? categories : categories.filter { $0.localizedDisplayName.localizedStandardContains(text) }
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                search
                if editingPins {
                    Text(NumiLocalized.string("record.category.pinHint"))
                        .font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                }
                ScrollView {
                    if results.isEmpty {
                        Text(NumiLocalized.string("record.category.noMatch"))
                            .foregroundStyle(NumiColor.textSecondary).frame(maxWidth: .infinity)
                    }
                    NumiCategoryGrid(categories: results, selectedID: selectedID, pinnedIDs: Set(pins.ids),
                                     editingPins: editingPins) { category in
                        searching = false
                        if editingPins {
                            withAnimation(NumiMotion.tab(reduce: reduce)) { pins.toggle(category.id) }
                        } else {
                            choose(category.id)
                            dismiss()
                        }
                    }.padding(.vertical, 10).padding(.horizontal, 5)
                }.scrollDismissesKeyboard(.interactively)
            }
            .padding(.horizontal, 16).padding(.top, 10)
            .background(NumiColor.surfacePage)
            .navigationTitle(NumiLocalized.string(editingPins ? "record.category.pins" : "entry.all"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(NumiLocalized.string(editingPins ? "common.done" : "common.close")) { dismiss() }
                        .accessibilityIdentifier(editingPins ? "action.finishCategoryPins" : "entry.closeCategories")
                }
            }
        }
    }

    private var search: some View {
        HStack(spacing: 8) {
            NumiSymbol(systemName: "magnifyingglass", size: 21)
            TextField(NumiLocalized.string("record.category.search"), text: $query)
                .focused($searching).autocorrectionDisabled().submitLabel(.search)
                .accessibilityIdentifier("input.categorySearch")
            if !query.isEmpty {
                NumiClearFieldButton(text: $query).accessibilityIdentifier("action.clearCategorySearch")
            }
        }
        .padding(.horizontal, 12).frame(minHeight: 44).numiField(active: searching)
    }
}
