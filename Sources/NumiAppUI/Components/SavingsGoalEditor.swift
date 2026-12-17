import SwiftUI
import NumiCore

struct SavingsGoalEditor: View {
    let target: SavingsTarget?
    let accounts: [Account]
    let onCommit: (SavingsTarget?) -> Void

    private enum Field { case amount, saved }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var draft: SavingsGoalDraft
    @State private var choosingDate = false
    @State private var choosingSource = false
    @State private var deleting = false
    @ScaledMetric(relativeTo: .body) private var sheetHeight: CGFloat = 510
    @FocusState private var focus: Field?

    init(target: SavingsTarget?, currencyCode: String, accounts: [Account], onCommit: @escaping (SavingsTarget?) -> Void) {
        self.target = target
        self.accounts = accounts
        self.onCommit = onCommit
        _draft = State(initialValue: SavingsGoalDraft(target: target, currencyCode: currencyCode))
    }

    private var linked: Account? {
        guard let id = draft.accountID else { return nil }
        return draft.eligibleAccounts(accounts).first { $0.id == id }
    }

    private var symbol: String {
        CurrencyDefinition.find(draft.currencyCode)?.symbol ?? draft.currencyCode
    }

    var body: some View {
        let result = draft.validated(accounts: accounts)
        let value = try? result.get()
        NumiBottomSheet(
            title: NumiLocalized.string("nm.goal"), contentMode: .fit, accessibilityPrefix: "goal",
            confirmAccessibilitySuffix: "requestDelete", dismissTitle: NumiLocalized.string("common.cancel"),
            confirmTitle: target == nil ? nil : NumiLocalized.string("common.delete"),
            onDismiss: { dismiss() }, onConfirm: { focus = nil; deleting = true }
        ) {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: NumiSpacing.s3) {
                        amountCard(result)
                        details
                        Text(NumiLocalized.string(draft.accountID == nil ? "goal.manualHint" : "goal.linkHint"))
                            .font(NumiFont.footnote)
                            .foregroundStyle(NumiColor.textSecondary)
                            .padding(.horizontal, NumiSpacing.s2)
                    }
                    .padding(.horizontal, NumiSpacing.s4)
                    .padding(.vertical, NumiSpacing.s1)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
                Button(NumiLocalized.string("common.save")) {
                    if let value { onCommit(value) }
                }
                .buttonStyle(NumiActionStyle())
                .disabled(value == nil)
                .accessibilityIdentifier("goal.save")
                .padding(.horizontal, NumiSpacing.s4)
                .padding(.vertical, NumiSpacing.s3)
            }
        }
        .foregroundStyle(NumiColor.textPrimary)
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.height(max(510, sheetHeight)), .large])
        .numiSheet(isPresented: $choosingSource) { sourceSheet }
        .numiSheet(isPresented: $choosingDate) {
            NumiDaySheet(title: NumiLocalized.string("nm.date"), initial: draft.date, shortcuts: true,
                         prefix: "goal.calendar") { draft.date = $0 }
        }
        .numiPrompt(
            NumiLocalized.string("goal.delete"), isPresented: $deleting,
            message: NumiLocalized.string("goal.deleteHint"), confirm: NumiLocalized.string("common.delete"),
            destructive: true, identifier: "goal.delete", action: { onCommit(nil) }
        )
    }

    private func amountCard(_ result: Result<SavingsTarget, SavingsGoalDraft.Issue>) -> some View {
        HStack(spacing: NumiSpacing.s2) {
            VStack(alignment: .leading, spacing: NumiSpacing.s1) {
                Text(NumiLocalized.string("nm.amount")).font(NumiFont.bodyStrong)
                HStack(spacing: NumiSpacing.s1) {
                    Text(symbol).font(NumiFont.title)
                    input(.amount, text: $draft.total)
                        .font(NumiFont.amountLarge)
                    if focus == .amount && !draft.total.isEmpty {
                        NumiClearFieldButton(text: $draft.total)
                    }
                }
                .overlay(alignment: .bottom) {
                    Rectangle().fill(focus == .amount ? NumiColor.accentDeep : NumiColor.strongStroke)
                        .frame(height: 1)
                }
                preview(result)
                    .font(NumiFont.bodySmall)
                    .foregroundStyle(NumiColor.textSecondary)
                    .padding(.top, NumiSpacing.s1)
            }
            if !typeSize.isAccessibilitySize && draft.total.count < (focus == .amount ? 7 : 10) {
                PicnicArt.image("scene2").resizable().scaledToFit().frame(width: 114)
                    .accessibilityHidden(true)
            }
        }
        .padding(NumiSpacing.s4)
        .background(NumiPaper(fill: NumiColor.sky, radius: NumiRadius.card))
        .contentShape(Rectangle())
        .onTapGesture { focus = .amount }
        .animation(NumiMotion.press(reduce: reduceMotion), value: focus)
    }

    @ViewBuilder
    private func preview(_ result: Result<SavingsTarget, SavingsGoalDraft.Issue>) -> some View {
        switch result {
        case .failure(.amount) where draft.total.isEmpty:
            Text(NumiLocalized.string("goal.preview"))
        case .failure(let issue):
            Text(NumiLocalized.string(issue.rawValue)).foregroundStyle(NumiColor.negativeText)
        case .success(let goal):
            if let status = goal.progress(accounts: accounts, today: Date(), calendar: .current) {
                Text(!privacy.isHidden && status.monthly.minorUnits == 0
                     ? NumiLocalized.string("goal.reached")
                     : NumiLocalized.string("nm.monthly", privacy.display(status.monthly)))
                    .fontWeight(.bold)
                    .contentTransition(reduceMotion ? .identity : .numericText())
                    .animation(NumiMotion.press(reduce: reduceMotion), value: status.monthly)
                    .accessibilityIdentifier("goal.preview")
            }
        }
    }

    private func input(_ field: Field, text: Binding<String>) -> some View {
        let label = NumiLocalized.string(field == .amount ? "nm.amount" : "nm.saved")
        let prompt = Text(Money.fractionDigits(for: draft.currencyCode) == 0 ? "0" : "0.00")
            .foregroundColor(NumiColor.textTertiary)
        return Group {
            if privacy.isHidden {
                SecureField(label, text: text, prompt: prompt)
            } else {
                TextField(label, text: text, prompt: prompt)
            }
        }
        .textFieldStyle(.plain)
        #if os(iOS)
        .keyboardType(Money.fractionDigits(for: draft.currencyCode) == 0 ? .numberPad : .decimalPad)
        #endif
        .focused($focus, equals: field)
        .frame(minHeight: 44)
        .accessibilityLabel(label)
        .accessibilityIdentifier(field == .amount ? "goal.amount" : "goal.saved")
    }

    private var details: some View {
        VStack(spacing: 0) {
            choice("nm.date", icon: "calendar", value: draft.date.numiFormatted(.dateTime.year().month().day()),
                   id: "goal.date") { choosingDate = true }
            separator
            choice("goal.source", icon: "arrow.triangle.2.circlepath",
                   value: draft.accountID == nil ? NumiLocalized.string("nm.manual") :
                    (linked.map { NumiLocalized.string("goal.tracking", $0.localizedDisplayName) } ?? NumiLocalized.string("goal.relink")),
                   id: "goal.source") { choosingSource = true }
            separator
            row("nm.saved", icon: "banknote") {
                if draft.accountID == nil {
                    HStack(spacing: NumiSpacing.s1) {
                        input(.saved, text: $draft.manual)
                            .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                        if focus == .saved && !draft.manual.isEmpty {
                            NumiClearFieldButton(text: $draft.manual)
                        } else {
                            PicnicIcon(name: "pen", size: 17)
                        }
                    }
                    .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 150, alignment: .trailing)
                    .contentShape(Rectangle())
                    .onTapGesture { focus = .saved }
                } else {
                    Text(linked.map { privacy.display($0.balance) } ?? "—")
                        .accessibilityIdentifier("goal.balance")
                }
            }
        }
        .padding(.horizontal, NumiSpacing.s4)
        .numiCard()
        .animation(NumiMotion.tab(reduce: reduceMotion), value: draft.accountID)
    }

    private var separator: some View {
        Rectangle().fill(NumiColor.separator).frame(height: 1).padding(.leading, 34)
    }

    private func choice(_ title: String, icon: String, value: String, id: String, action: @escaping () -> Void) -> some View {
        Button {
            focus = nil
            action()
        } label: {
            row(title, icon: icon) {
                HStack(spacing: NumiSpacing.s2) {
                    Text(value).multilineTextAlignment(.trailing)
                    NumiSymbol(systemName: "chevron.right", size: 16).foregroundStyle(NumiColor.textSecondary)
                }
            }
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityLabel(NumiLocalized.string(title))
        .accessibilityValue(value)
        .accessibilityIdentifier(id)
    }

    private func row<Content: View>(_ title: String, icon: String, @ViewBuilder value: () -> Content) -> some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            HStack(spacing: 10) {
                NumiSymbol(systemName: icon, size: 23).frame(width: 24)
                Text(NumiLocalized.string(title)).font(NumiFont.body)
            }
            .layoutPriority(1)
            if !stacked { Spacer(minLength: 0) }
            value().font(NumiFont.rounded(size: 16, weight: .bold))
                .padding(.leading, stacked ? 34 : 0)
        }
        .padding(.vertical, NumiSpacing.s1)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var sourceSheet: some View {
        let manual = NumiOptionItem(id: "manual", icon: "pencil", title: NumiLocalized.string("nm.manual"),
                                    subtitle: NumiLocalized.string("goal.manualHint"))
        let sources = draft.eligibleAccounts(accounts).map {
            NumiOptionItem(id: $0.id.uuidString, icon: $0.type.picnicSymbol, title: $0.localizedDisplayName,
                           subtitle: NumiLocalized.string("goal.balance", privacy.display($0.balance)))
        }
        return NumiOptionSheet(
            title: NumiLocalized.string("goal.source"), options: [manual] + sources,
            selectedID: draft.accountID?.uuidString ?? manual.id,
            onSelect: { option in
                draft.accountID = UUID(uuidString: option.id)
                choosingSource = false
            }, onDismiss: { choosingSource = false }
        )
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.height(min(550, 170 + CGFloat(sources.count) * 68)), .large])
    }
}
