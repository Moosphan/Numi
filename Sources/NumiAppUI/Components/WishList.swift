import SwiftUI
import NumiCore

struct Celebration: View {
    @AppStorage(NumiCompanion.enabledKey) private var enabled = true
    var body: some View {
        if enabled {
            HStack {
                NumiCompanion(.celebrate, size: 62)
                Text(NumiLocalized.string("moment.goal")).font(NumiFont.bodyStrong)
            }.foregroundStyle(NumiColor.accentDeep)
        }
    }
}

struct WishList: View {
    let ledger: Ledger
    let accounts: [Account]
    let categories: [NumiCore.Category]
    let purchase: (Wish, UUID, UUID) -> Bool
    @AppStorage private var data: Data
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @State private var selection: Wish?

    init(ledger: Ledger, accounts: [Account], categories: [NumiCore.Category],
         purchase: @escaping (Wish, UUID, UUID) -> Bool) {
        self.ledger = ledger
        self.accounts = accounts.filter { !$0.isHidden && $0.balance.currencyCode == ledger.currencyCode }
        self.categories = categories.filter { !$0.isHidden && $0.kind == .expense }
        self.purchase = purchase
        _data = AppStorage(wrappedValue: Data(), LedgerBackup.wishesKey(ledger.id))
    }

    private var wishes: [Wish]? {
        if data.isEmpty { return [] }
        guard let list = try? JSONDecoder().decode([Wish].self, from: data),
              list.allSatisfy({ $0.ledgerID == ledger.id && $0.amount.currencyCode == ledger.currencyCode && $0.valid })
        else { return nil }
        return list
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            if let wishes {
                Button {
                    selection = Wish(ledgerID: ledger.id, name: "", logo: nil,
                                     amount: .zero(currencyCode: ledger.currencyCode),
                                     deadline: Calendar.current.date(byAdding: .month, value: 3, to: Date()) ?? Date())
                } label: {
                    HStack {
                        PicnicIcon(name: "goldHeart", size: 32)
                        Text(NumiLocalized.string("wish.title")).font(NumiFont.bodyStrong)
                        Spacer()
                        NumiSymbol(systemName: "plus", size: 20)
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(NumiPressStyle()).disabled(privacy.isHidden)
                    .accessibilityLabel(NumiLocalized.string("wish.add")).accessibilityIdentifier("wish.add")
                if wishes.isEmpty || privacy.isHidden {
                    Text(NumiLocalized.string(privacy.isHidden ? "wish.private" : "wish.help"))
                        .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                }
                ForEach(wishes) { wish in
                    Button { selection = wish } label: {
                        WishSummary(wish: wish)
                    }.buttonStyle(NumiPressStyle()).disabled(privacy.isHidden)
                        .accessibilityIdentifier("wish.row." + wish.id.uuidString)
                }
            } else { Text(NumiLocalized.string("nm.unavailable")) }
        }.padding(NumiSpacing.s4).numiCard()
        .numiSheet(item: $selection) { initial in
            WishDetail(initial: initial, accounts: accounts, categories: categories) { old, replacement, payment in
                guard !privacy.isHidden, var list = wishes else { return false }
                if let index = list.firstIndex(where: { $0.id == old.id }) {
                    guard list[index] == old else { return false }
                    if let replacement { list[index] = replacement } else { list.remove(at: index) }
                } else if old.amount.minorUnits == 0, let replacement {
                    list.insert(replacement, at: 0)
                } else { return false }
                guard let encoded = try? JSONEncoder().encode(list) else { return false }
                if let payment, !purchase(old, payment.0, payment.1) { return false }
                data = encoded
                return true
            }
        }
    }
}

private struct WishSummary: View {
    let wish: Wish
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    var body: some View {
        HStack(spacing: 12) {
            PlanSymbolBadge(iconName: "bookmark", logo: wish.logo, size: 50)
                .overlay(alignment: .bottomTrailing) {
                    if !privacy.isHidden {
                        WishPlant(kind: GrowthDiary.plant(for: wish), phase: WishPlant.phase(wish), size: 26)
                            .offset(x: 6, y: 8)
                    }
                }
            VStack(alignment: .leading, spacing: 6) {
                Text(wish.name).font(NumiFont.bodyStrong).lineLimit(2)
                if wish.purchased {
                    Text(NumiLocalized.string("wish.done")).foregroundStyle(NumiColor.accentDeep)
                } else if let saved = wish.saved {
                    Text(privacy.display(saved) + " / " + privacy.display(wish.amount))
                        .font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                    if !privacy.isHidden {
                        NumiBudgetTrack(progress: Double(saved.minorUnits) / Double(wish.amount.minorUnits),
                                        color: NumiColor.accentPrimary, showMarker: false)
                        if saved == wish.amount {
                            Text(NumiLocalized.string("wish.ready")).foregroundStyle(NumiColor.accentDeep)
                        } else if let progress = wish.progress(today: Date(), calendar: .current) {
                            Text(NumiLocalized.string("nm.monthly", progress.monthly.formatted()))
                        }
                    }
                }
                if !wish.purchased {
                    Text(NumiLocalized.string("wish.by", wish.deadline.formatted(date: .numeric, time: .omitted)))
                        .foregroundStyle(NumiColor.textSecondary)
                }
            }.font(NumiFont.footnote).frame(maxWidth: .infinity, alignment: .leading)
        }.padding(12).background(NumiPaper(fill: NumiColor.surfaceCardSubtle, radius: NumiRadius.field))
            .accessibilityElement(children: .combine)
    }
}

private struct WishDetail: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var wish: Wish
    @State private var draft: Wish
    @State private var price: String
    @State private var editing: Bool
    @State private var amount = ""
    @State private var accountID: UUID?
    @State private var categoryID: UUID?
    @State private var confirming = false
    @State private var deleting = false
    @State private var failed = false
    @FocusState private var focused: Bool
    let accounts: [Account]
    let categories: [NumiCore.Category]
    let commit: (Wish, Wish?, (UUID, UUID)?) -> Bool

    init(initial: Wish, accounts: [Account], categories: [NumiCore.Category],
         commit: @escaping (Wish, Wish?, (UUID, UUID)?) -> Bool) {
        self.accounts = accounts
        self.categories = categories
        self.commit = commit
        _wish = State(initialValue: initial)
        _draft = State(initialValue: initial)
        _price = State(initialValue: initial.amount.minorUnits == 0 ? "" : AccountDraft.decimalText(for: initial.amount))
        _editing = State(initialValue: initial.amount.minorUnits == 0)
        _accountID = State(initialValue: accounts.first?.id)
        _categoryID = State(initialValue: (categories.first { $0.builtInKey == "category.default.expense.shopping" }
                                        ?? categories.first)?.id)
    }

    private var edited: Wish? {
        var copy = draft
        guard let money = try? Money(decimalString: price, currencyCode: wish.amount.currencyCode) else { return nil }
        copy.name = copy.name.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.amount = money
        return copy.valid ? copy : nil
    }

    private func changed(withdraw: Bool) -> Wish? {
        guard let value = try? Money(decimalString: amount, currencyCode: wish.amount.currencyCode),
              value.minorUnits > 0 else { return nil }
        return wish.applying(Money(minorUnits: withdraw ? -value.minorUnits : value.minorUnits,
                                   currencyCode: value.currencyCode))
    }

    private func save(_ next: Wish?, payment: (UUID, UUID)? = nil) {
        guard !privacy.isHidden, commit(wish, next, payment) else { failed = true; return }
        guard let next else { dismiss(); return }
        focused = false
        withAnimation(NumiMotion.feedback(reduce: reduce)) {
            wish = next
            draft = next
            amount = ""
            failed = false
            editing = false
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NumiSpacing.s4) {
                HStack {
                    Text(NumiLocalized.string(editing ? (wish.amount.minorUnits == 0 ? "wish.add" : "wish.edit") : "wish.title"))
                        .font(NumiFont.title)
                    Spacer()
                    Button { dismiss() } label: {
                        NumiSymbol(systemName: "xmark", size: 20).frame(width: 44, height: 44)
                    }.buttonStyle(NumiPressStyle()).accessibilityLabel(NumiLocalized.string("common.cancel"))
                        .accessibilityIdentifier("wish.close")
                }
                if privacy.isHidden { Text(NumiLocalized.string("wish.private")) }
                else if editing { editor }
                else { details }
                if failed { Text(NumiLocalized.string("error.record.save.failed")).foregroundStyle(NumiColor.negativeText) }
            }.padding(NumiSpacing.s5)
        }.background(NumiColor.surfacePage).scrollDismissesKeyboard(.interactively)
            .numiPrompt(NumiLocalized.string("common.delete"), isPresented: $deleting,
                        message: NumiLocalized.string("wish.delete"), confirm: NumiLocalized.string("common.delete"),
                        destructive: true, action: { save(nil) })
    }

    @ViewBuilder private var editor: some View {
        PlanLogoField(logo: $draft.logo, fallback: "bookmark", titleKey: "wish.picture")
        TextField(NumiLocalized.string("wish.name"), text: $draft.name)
            .textFieldStyle(NumiTextFieldStyle()).accessibilityIdentifier("wish.name")
        TextField(NumiLocalized.string("wish.price", wish.amount.currencyCode), text: $price)
            .textFieldStyle(NumiTextFieldStyle()).accessibilityIdentifier("wish.price")
        DatePicker(NumiLocalized.string("nm.date"), selection: $draft.deadline,
                   in: min(Calendar.current.startOfDay(for: Date()), wish.deadline)..., displayedComponents: .date)
        Text(NumiLocalized.string("wish.help")).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
        if !price.isEmpty && edited == nil && !draft.name.isEmpty {
            Text(NumiLocalized.string("wish.invalid")).font(NumiFont.footnote).foregroundStyle(NumiColor.negativeText)
        }
        Button(NumiLocalized.string("common.save")) { if let edited { save(edited) } }
            .buttonStyle(NumiActionStyle()).disabled(edited == nil).accessibilityIdentifier("wish.save")
    }

    @ViewBuilder private var details: some View {
        WishSummary(wish: wish)
        if !wish.purchased {
            if wish.saved == wish.amount {
                Celebration()
                checkout
            } else {
                let estimate = wish.progress(today: Date(), calendar: .current)?.estimate
                Text(estimate.map { NumiLocalized.string("wish.estimate", $0.formatted(date: .numeric, time: .omitted)) }
                    ?? NumiLocalized.string("wish.early")).font(NumiFont.bodySmall)
            }
            TextField(NumiLocalized.string("wish.change", wish.amount.currencyCode), text: $amount).focused($focused)
                .textFieldStyle(NumiTextFieldStyle()).accessibilityIdentifier("wish.change")
            HStack {
                if wish.saved != wish.amount {
                    Button(NumiLocalized.string("wish.in")) { if let next = changed(withdraw: false) { save(next) } }
                        .buttonStyle(NumiActionStyle()).disabled(changed(withdraw: false) == nil)
                        .accessibilityIdentifier("wish.in")
                }
                Button(NumiLocalized.string("wish.out")) { if let next = changed(withdraw: true) { save(next) } }
                    .buttonStyle(NumiActionStyle(primary: false)).disabled(changed(withdraw: true) == nil)
                    .accessibilityIdentifier("wish.out")
            }
            if !amount.isEmpty && changed(withdraw: true) == nil && changed(withdraw: false) == nil {
                Text(NumiLocalized.string("wish.limit")).foregroundStyle(NumiColor.negativeText).font(NumiFont.footnote)
            } else {
                Text(NumiLocalized.string("wish.help")).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
            }
        }
        HStack {
            if !wish.purchased {
                Button(NumiLocalized.string("wish.edit")) {
                    withAnimation(NumiMotion.panel(reduce: reduce)) { editing = true }
                }.buttonStyle(NumiPressStyle())
            }
            Spacer()
            Button(NumiLocalized.string("common.delete"), role: .destructive) { deleting = true }
                .buttonStyle(NumiPressStyle())
        }.frame(minHeight: 44)
        if !wish.entries.isEmpty {
            Text(NumiLocalized.string("wish.history")).numiSectionHeading()
            LazyVStack(spacing: 12) {
                ForEach(wish.entries.reversed()) { entry in
                    HStack {
                        Text(entry.date.formatted(date: .numeric, time: .shortened))
                        Spacer()
                        Text((entry.change.minorUnits > 0 ? "+" : "") + privacy.display(entry.change))
                    }
                }
            }.font(NumiFont.bodySmall)
        }
    }

    @ViewBuilder private var checkout: some View {
        if let account = accounts.first(where: { $0.id == accountID }),
           let category = categories.first(where: { $0.id == categoryID }) {
            VStack(spacing: 12) {
                LabeledContent(NumiLocalized.string("record.account")) {
                    Picker(NumiLocalized.string("record.account"), selection: $accountID) {
                        ForEach(accounts) { Text($0.localizedDisplayName).tag(Optional($0.id)) }
                    }.labelsHidden()
                }
                LabeledContent(NumiLocalized.string("record.category")) {
                    Picker(NumiLocalized.string("record.category"), selection: $categoryID) {
                        ForEach(categories) { Text($0.localizedDisplayName).tag(Optional($0.id)) }
                    }.labelsHidden()
                }
                Button(NumiLocalized.string("wish.buy")) { confirming = true }
                    .buttonStyle(NumiActionStyle()).accessibilityIdentifier("wish.buy")
            }.frame(maxWidth: .infinity).padding(16).numiCard()
                .numiPrompt(NumiLocalized.string("wish.buy"), isPresented: $confirming,
                            message: [account.localizedDisplayName, category.localizedDisplayName,
                                      privacy.display(wish.amount)].joined(separator: " · "),
                            confirm: NumiLocalized.string("wish.confirm"), identifier: "wish.confirm", action: {
                    if let next = wish.completed() { save(next, payment: (account.id, category.id)) }
                })
        } else { Text(NumiLocalized.string("wish.noAccount")) }
    }
}
