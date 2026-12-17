import SwiftUI
import NumiCore

struct SavedSearch: Identifiable, Codable {
    let id: UUID
    let name: String
    let filter: TransactionSearchFilter

    static func key(_ ledger: UUID) -> String { "search.saved.v1." + ledger.uuidString }

    func resolve(now: Date, hidden: Bool) -> TransactionSearchFilter? {
        var result = filter
        if hidden && (result.minimumAmount != nil || result.maximumAmount != nil) { return nil }
        if let period = result.shortcut { result.dateInterval = period.interval(now: now) }
        if result.netSpendingThrough != nil { result.netSpendingThrough = now }
        return result
    }
}

struct SavedSearchSheet: View {
    let categories: [NumiCore.Category]
    let accounts: [Account]
    let current: TransactionSearchFilter
    let apply: (TransactionSearchFilter) -> Void
    @AppStorage private var data: Data
    @State private var name = ""
    @State private var removing: SavedSearch?
    @State private var confirmRemoval = false
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dismiss) private var dismiss

    init(ledger: UUID, categories: [NumiCore.Category], accounts: [Account], current: TransactionSearchFilter, apply: @escaping (TransactionSearchFilter) -> Void) {
        _data = AppStorage(wrappedValue: Data(), SavedSearch.key(ledger))
        self.categories = categories
        self.accounts = accounts
        self.current = current
        self.apply = apply
    }

    private var saved: [SavedSearch] {
        (try? JSONDecoder().decode([SavedSearch].self, from: data)) ?? []
    }

    private var title: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func description(_ filter: TransactionSearchFilter) -> String {
        var parts = filter.tags.map { "#" + $0 }
        if !filter.query.isEmpty { parts.append(filter.query) }
        if filter.needsProof { parts.append(NumiLocalized.string("extras.only")) }
        if let type = filter.type {
            parts.append(NumiLocalized.string(filter.netSpendingThrough == nil ? "record." + type.rawValue : "search.netExpense"))
        }
        if let id = filter.categoryID {
            parts.append(categories.first { $0.id == id }?.localizedDisplayName ?? NumiLocalized.string("search.filter.category"))
        }
        if let id = filter.accountID {
            parts.append(accounts.first { $0.id == id }?.localizedDisplayName ?? NumiLocalized.string("search.filter.account"))
        }
        if let period = filter.shortcut {
            parts.append(NumiLocalized.string("search.period." + period.rawValue))
        } else if let range = filter.dateInterval {
            let first = range.start.numiFormatted(.dateTime.year().month().day())
            let last = range.end.addingTimeInterval(-1).numiFormatted(.dateTime.year().month().day())
            parts.append(first == last ? first : first + " – " + last)
        }
        if !privacy.isHidden {
            if let min = filter.minimumAmount { parts.append("≥ " + min.formatted()) }
            if let max = filter.maximumAmount { parts.append("≤ " + max.formatted()) }
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        let bookmarks = saved
        NavigationStack {
            NumiEditorContent {
                if current.hasActiveCriteria {
                    NumiFormGroup(heading: NumiLocalized.string("saved.current")) {
                        Text(description(current))
                            .font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8).lineLimit(3)
                        NumiEntryRow(title: NumiLocalized.string("saved.name"), text: $name, id: "saved.input")
                        Button(NumiLocalized.string("common.save")) {
                            update([SavedSearch(id: UUID(), name: title, filter: current)] + bookmarks)
                            name = ""
                        }
                        .buttonStyle(NumiActionStyle(icon: "bookmark"))
                        .disabled(title.isEmpty || title.count > 32 || bookmarks.contains { $0.name.lowercased() == title.lowercased() })
                        .accessibilityIdentifier("saved.add")
                        .padding(.bottom, 10)
                    }
                }
                if !bookmarks.isEmpty {
                    NumiFormGroup {
                        ForEach(bookmarks) { item in
                            let resolved = item.resolve(now: Date(), hidden: privacy.isHidden)
                            HStack {
                                Button {
                                    guard let resolved else { return }
                                    apply(resolved)
                                    dismiss()
                                } label: {
                                    HStack {
                                        PicnicIcon(name: "bookmark", size: 22)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(resolved == nil ? NumiLocalized.string("extras.hidden") : item.name)
                                                .font(NumiFont.bodyStrong)
                                            if let resolved {
                                                Text(description(resolved)).font(NumiFont.footnote)
                                                    .foregroundStyle(NumiColor.textSecondary).lineLimit(2)
                                            }
                                        }
                                        .multilineTextAlignment(.leading).padding(.vertical, 8)
                                        Spacer()
                                        PicnicIcon(name: "next", size: 16)
                                    }
                                    .frame(minHeight: 52).contentShape(Rectangle())
                                }
                                .disabled(resolved == nil).accessibilityIdentifier("saved.apply")
                                Button { removing = item; confirmRemoval = true } label: {
                                    PicnicIcon(name: "trash", size: 22).frame(width: 44, height: 44).contentShape(Rectangle())
                                }
                                .disabled(resolved == nil)
                                .accessibilityLabel(NumiLocalized.string("common.delete"))
                                .accessibilityIdentifier("saved.delete")
                            }
                            .buttonStyle(NumiPressStyle())
                            if bookmarks.last?.id != item.id { NumiInsetDivider() }
                        }
                    }
                }
                Text(NumiLocalized.string("saved.hint")).font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
            }
            .navigationTitle(NumiLocalized.string("saved.title"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NumiLocalized.string("common.close")) { dismiss() }.accessibilityIdentifier("saved.close")
                }
            }
        }
        .numiPrompt(NumiLocalized.string("saved.delete"), isPresented: $confirmRemoval,
                    confirm: NumiLocalized.string("common.delete"), destructive: true, action: {
            update(saved.filter { $0.id != removing?.id })
        })
    }

    private func update(_ values: [SavedSearch]) {
        guard let encoded = try? JSONEncoder().encode(values) else { return }
        withAnimation(NumiMotion.panel(reduce: reduce)) { data = encoded }
    }
}
