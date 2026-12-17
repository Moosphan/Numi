import SwiftUI
import NumiCore

private struct MerchantKey: EnvironmentKey {
    static let defaultValue: [UUID: MerchantIndex] = [:]
}
private extension EnvironmentValues {
    var merchantBooks: [UUID: MerchantIndex] {
        get { self[MerchantKey.self] }
        set { self[MerchantKey.self] = newValue }
    }
}

private struct MerchantProvider: ViewModifier {
    @AppStorage(MerchantStorage.key) var data = Data()
    @State private var books: [UUID: MerchantIndex] = [:]
    func body(content: Content) -> some View {
        content.environment(\.merchantBooks, books).onChange(of: data, initial: true) { _, raw in
            let groups = Dictionary(grouping: (try? MerchantStorage.read(raw)) ?? [], by: \.ledgerID)
            books = Dictionary(uniqueKeysWithValues: groups.map { ($0.key, MerchantIndex($0.value, ledger: $0.key)) })
        }
    }
}

public extension View {
    func numiMerchantIcons() -> some View { modifier(MerchantProvider()) }
}

struct MerchantIcon: View {
    let record: NumiCore.Transaction
    let fallback: String
    let size: CGFloat
    @Environment(\.merchantBooks) private var books
    @AppStorage("merchant.icons") private var icons = true
    var body: some View {
        if icons, record.loanID == nil, record.type == .expense,
           let logo = MerchantStorage.logo(record.note, rule: books[record.ledgerID]?.rule(record.note, id: record.id)) {
            PlanSymbolBadge(iconName: fallback, logo: logo, size: size)
        } else { CategoryIconView(iconName: fallback, size: size) }
    }
}

struct MerchantEntry: View {
    let record: NumiCore.Transaction
    let records: [NumiCore.Transaction]
    let categories: [NumiCore.Category]
    @AppStorage(MerchantStorage.key) private var data = Data()
    @State private var show = false
    var body: some View {
        let rules = MerchantStorage.rules(data, ledger: record.ledgerID)
        let rule = MerchantIndex(rules, ledger: record.ledgerID).rule(record.note, id: record.id)
        Button { show = true } label: {
            NumiValueRow(title: NumiLocalized.string("merchant.title"), icon: "storefront") {
                Text(rule?.name ?? MerchantStorage.brand(record.note)?.displayName ??
                     (record.note.isEmpty ? NumiLocalized.string("merchant.assign") : record.note)).lineLimit(1)
                NumiSymbol(systemName: "chevron.right", size: 15)
            }.padding(.horizontal, 16)
        }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("merchant.open")
        .numiSheet(isPresented: $show) {
            NavigationStack {
                MerchantLibrary(ledger: record.ledgerID, record: record, snapshot: {
                    BookkeepingSnapshot(categories: categories, transactions: records)
                })
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(NumiLocalized.string("common.close")) { show = false }
                    }
                }
            }
        }
    }
}

struct MerchantLibrary: View {
    let ledger: UUID
    var record: NumiCore.Transaction? = nil
    let snapshot: () -> BookkeepingSnapshot
    @AppStorage(MerchantStorage.key) private var data = Data()
    @AppStorage("merchant.icons") private var icons = true
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @State private var editing: MerchantRule?
    @State private var loaded: BookkeepingSnapshot?
    @State private var report: [MerchantReport.Summary] = []
    private var rules: [MerchantRule] { MerchantStorage.rules(data, ledger: ledger) }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                Toggle(NumiLocalized.string("merchant.icons"), isOn: $icons)
                    .toggleStyle(NumiSwitchStyle()).padding(14).numiCard().accessibilityIdentifier("merchant.icons")
                if let record {
                    let current = MerchantIndex(rules, ledger: ledger).rule(record.note, id: record.id)
                    Button {
                        editing = current ?? MerchantRule(ledgerID: ledger, name: record.note,
                            recordIDs: record.note.isEmpty ? [record.id] : [])
                    } label: {
                        NumiValueRow(title: NumiLocalized.string("merchant.edit"), icon: "pencil") {
                            Text(current?.name ?? record.note).lineLimit(1)
                            NumiSymbol(systemName: "chevron.right", size: 15)
                        }.padding(.horizontal, 14).numiCard()
                    }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("merchant.edit")
                }
                HStack {
                    Text(NumiLocalized.string("merchant.rules")).numiSectionHeading()
                    Spacer()
                    Button { editing = MerchantRule(ledgerID: ledger, name: "") } label: {
                        NumiSymbol(systemName: "plus", size: 20).frame(width: 44, height: 44)
                    }.buttonStyle(NumiPressStyle()).accessibilityLabel(NumiLocalized.string("merchant.add"))
                }
                ForEach(rules) { rule in
                    Button { editing = rule } label: {
                        HStack {
                            PlanSymbolBadge(iconName: "tag.fill", logo: MerchantStorage.logo(rule.name, rule: rule))
                            Text(rule.name).font(NumiFont.bodyStrong)
                            Spacer()
                            Text(NumiLocalized.string("merchant.aliasCount", rule.aliases.count)).font(NumiFont.footnote)
                            NumiSymbol(systemName: "chevron.right", size: 16)
                        }.padding(14).numiCard()
                    }.buttonStyle(NumiPressStyle())
                }
                Text(NumiLocalized.string("merchant.rank")).numiSectionHeading()
                Text(NumiLocalized.string("merchant.method")).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                ForEach(privacy.isHidden ? report.sorted { $0.name < $1.name } : report) { item in
                    NavigationLink {
                        MerchantDetail(item: item)
                    } label: {
                        HStack {
                            PlanSymbolBadge(iconName: "tag.fill", logo: MerchantStorage.logo(item.name, rule: item.rule))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.name).font(NumiFont.bodyStrong).lineLimit(2)
                                Text(NumiLocalized.string("flow.items", item.purchases) + " · " + item.currency)
                                    .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                            }
                            Spacer()
                            Text(item.net.map { privacy.display($0) } ?? "—").font(NumiFont.bodyStrong)
                            NumiSymbol(systemName: "chevron.right", size: 15)
                        }.padding(14).numiCard()
                    }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("merchant.total")
                }
            }.padding(16).padding(.bottom, 90)
        }
        .foregroundStyle(NumiColor.textPrimary).background(NumiColor.surfacePage)
        .navigationTitle(NumiLocalized.string("merchant.library")).modifier(LargeTitleNavigationChrome())
        .task(id: data) {
            let source = loaded ?? snapshot()
            loaded = source
            let ledgerID = ledger, directory = rules
            let values = await Task.detached(priority: .userInitiated) {
                MerchantReport(ledger: ledgerID, records: source.transactions, rules: directory).rows
            }.value
            if !Task.isCancelled { report = values }
        }
        .numiSheet(item: $editing) { rule in
            if let loaded { MerchantEditor(initial: rule, source: loaded, data: $data) }
        }
    }
}

private struct MerchantDetail: View {
    let item: MerchantReport.Summary
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                NumiFormGroup {
                    NumiValueRow(title: NumiLocalized.string("merchant.net")) { Text(item.net.map { privacy.display($0) } ?? "—") }
                    NumiValueRow(title: NumiLocalized.string("merchant.average")) { Text(item.average.map { privacy.display($0) } ?? "—") }
                    NumiValueRow(title: NumiLocalized.string("merchant.times")) { Text(String(item.purchases)) }
                }
                ForEach((item.expenses + item.receipts).sorted { $0.occurredAt > $1.occurredAt }) { tx in
                    NumiRecordRow(transaction: tx, categoryName: NumiLocalized.string(tx.isRefundReceipt ? "merchant.return" : "record.expense"),
                                  iconName: "tag.fill", showsDate: true)
                }
            }.padding(16).padding(.bottom, 96)
        }.navigationTitle(item.name).background(NumiColor.surfacePage)
    }
}

private struct MerchantEditor: View {
    let source: BookkeepingSnapshot
    @Binding var data: Data
    @State private var rule: MerchantRule
    @State private var names: String
    @State private var deleting = false
    @State private var failed = false
    @Environment(\.dismiss) private var dismiss
    private let original: MerchantRule

    init(initial: MerchantRule, source: BookkeepingSnapshot, data: Binding<Data>) {
        original = initial
        self.source = source
        _data = data
        _rule = State(initialValue: initial)
        _names = State(initialValue: initial.aliases.joined(separator: ", "))
    }

    private var draft: MerchantRule {
        var copy = rule
        copy.name = rule.name.trimmingCharacters(in: .whitespacesAndNewlines)
        var keys = Set([MerchantRule.key(copy.name)])
        let aliases = names.components(separatedBy: CharacterSet(charactersIn: ",，、\n")) + [original.name]
        copy.aliases = aliases.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && keys.insert(MerchantRule.key($0)).inserted }
        return copy
    }

    var body: some View {
        let others = MerchantStorage.rules(data, ledger: rule.ledgerID)
        let current = draft
        let index = MerchantIndex(others.filter { $0.id != rule.id } + [current], ledger: rule.ledgerID)
        let choices = source.categories.filter { !$0.isHidden && $0.kind == .expense }
        NavigationStack {
            NumiEditorContent {
                NumiFormGroup {
                    NumiEntryRow(title: NumiLocalized.string("merchant.title"), text: $rule.name, id: "merchant.name")
                    Divider()
                    NumiEntryRow(title: NumiLocalized.string("merchant.alias"), text: $names, id: "merchant.alias")
                    Divider()
                    Toggle(NumiLocalized.string("merchant.category"), isOn: $rule.categoryIcon)
                        .toggleStyle(NumiSwitchStyle()).frame(minHeight: 48)
                    if !rule.categoryIcon {
                        PlanLogoField(logo: $rule.logo, fallback: "tag.fill",
                                      suggestion: MerchantStorage.brand(rule.name).map { .brand($0.id) })
                    }
                    Divider()
                    NumiMenuRow(title: NumiLocalized.string("merchant.mapping"), selection: $rule.categoryID,
                                values: [nil] + choices.map { Optional($0.id) }, id: "merchant.mapping") { id in
                        choices.first { $0.id == id }?.localizedDisplayName ?? NumiLocalized.string("merchant.none")
                    }
                }
                Text(NumiLocalized.string("merchant.tip")).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                if let name = index.conflict {
                    Text(NumiLocalized.string("merchant.conflict", name)).foregroundStyle(NumiColor.negativeText)
                } else if current.valid {
                    MerchantPreview(rule: current, records: source.transactions)
                }
                if failed { Text(NumiLocalized.string("nm.unavailable")).foregroundStyle(NumiColor.negativeText) }
                if others.contains(where: { $0.id == rule.id }) {
                    Button(NumiLocalized.string("common.delete")) { deleting = true }
                        .foregroundStyle(NumiColor.negativeText).frame(minHeight: 44)
                }
            }
            .navigationTitle(NumiLocalized.string("merchant.edit"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(NumiLocalized.string("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(NumiLocalized.string("common.save")) { save(current) }
                        .disabled(!current.valid || index.conflict != nil)
                        .accessibilityIdentifier("merchant.save")
                }
            }
            .numiPrompt(NumiLocalized.string("merchant.remove"), isPresented: $deleting, confirm: NumiLocalized.string("common.delete"),
                        destructive: true, action: { save(nil) })
        }
    }

    private func save(_ value: MerchantRule?) {
        do {
            var list = try MerchantStorage.read(data).filter { $0.id != rule.id }
            if let value { list.append(value) }
            guard MerchantIndex(list, ledger: rule.ledgerID).conflict == nil else { failed = true; return }
            data = try JSONEncoder().encode(list)
            dismiss()
        } catch { failed = true }
    }
}

private struct MerchantPreview: View {
    let rule: MerchantRule
    let records: [NumiCore.Transaction]
    @State private var matches: [String] = []
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(NumiLocalized.string("merchant.hits", matches.count)).font(NumiFont.bodyStrong)
            ForEach(Array(matches.prefix(3).enumerated()), id: \.offset) { _, note in Text(note).font(NumiFont.bodySmall) }
        }.frame(maxWidth: .infinity, alignment: .leading)
        .task(id: rule.keys) {
            let keys = rule.keys
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            let result = await Task.detached {
                records.compactMap { row in
                    row.loanID == nil && row.type == .expense && row.ledgerID == rule.ledgerID &&
                    (rule.recordIDs.contains(row.id) || keys.contains(MerchantRule.key(row.note))) ? row.note : nil
                }
            }.value
            if !Task.isCancelled { matches = result }
        }
    }
}
