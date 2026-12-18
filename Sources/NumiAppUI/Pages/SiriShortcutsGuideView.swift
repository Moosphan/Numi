import SwiftUI
import NumiCore

/// Read-only rehearsal. This view has no write callback or network dependency.
public struct SiriShortcutsGuideView: View {
    @ObservedObject private var themeController = NumiThemeController.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var focused: Bool
    @State private var sampleKey: String? = "lunch"
    @State private var typedText = ""
    @State private var submitted = true
    @AppStorage(MerchantRule.storageKey) private var merchantData = Data()

    private var text: String {
        sampleKey.map { NumiLocalized.string("siri.try." + $0) } ?? typedText
    }

    private let ledger: Ledger?
    private let categories: [NumiCore.Category]
    private let accounts: [Account]

    public init(ledger: Ledger?, categories: [NumiCore.Category], accounts: [Account]) {
        self.ledger = ledger
        self.categories = categories
        self.accounts = accounts
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NumiSpacing.s4) {
                VStack(alignment: .leading, spacing: NumiSpacing.s3) {
                    HStack {
                        VStack(alignment: .leading, spacing: NumiSpacing.s1) {
                            Text(NumiLocalized.string("siri.try.title")).font(NumiFont.title)
                            Text(NumiLocalized.string("siri.try.privacy"))
                                .font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                        }
                        Spacer(minLength: 0)
                        NumiCompanion(.searching, size: 72)
                    }
                    let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout())
                    layout {
                        sample("lunch", icon: "cup", title: "shortcut.expense")
                        sample("salary", icon: "cash", title: "shortcut.income")
                        sample("transfer", icon: "transfer", title: "shortcut.transfer")
                    }
                    input
                    Button(NumiLocalized.string("siri.try.preview")) { preview() }
                        .buttonStyle(NumiActionStyle(icon: "search"))
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("shortcut.preview")
                }
                .padding(NumiSpacing.s4)
                .numiCard()
                if submitted {
                    result(for: text)
                        .id(text)
                        .transition(reduceMotion ? .identity : .opacity.combined(with: .scale(scale: 0.98)))
                }
                instructions
            }
            .foregroundStyle(NumiColor.textPrimary)
            .padding(NumiSpacing.s4)
            .padding(.bottom, 120)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollIndicators(.hidden)
        .accessibilityIdentifier("scroll.siriShortcutsGuide")
        .background(NumiColor.surfacePage)
        .navigationTitle(NumiLocalized.string("siri.shortcuts.title"))
        .modifier(LargeTitleNavigationChrome())
    }

    private func sample(_ key: String, icon: String, title: String) -> some View {
        let selected = sampleKey == key
        return Button { preview(sample: key) } label: {
            HStack(spacing: NumiSpacing.s1) {
                PicnicIcon(name: icon, size: 20)
                Text(NumiLocalized.string(title)).font(NumiFont.bodySmall).minimumScaleFactor(0.86)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(NumiPaper(fill: selected ? NumiColor.iconBackground : NumiColor.surfaceCard, strong: selected))
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("shortcut.sample." + key)
    }

    private var input: some View {
        let binding = Binding(get: { text }, set: {
            guard text != $0 else { return }
            sampleKey = nil
            typedText = $0
            submitted = false
        })
        let hint = NumiLocalized.string("siri.try.input")
        return HStack(spacing: NumiSpacing.s2) {
            Group {
                if privacy.isHidden {
                    SecureField(hint, text: binding)
                } else {
                    TextField(hint, text: binding)
                }
            }
            .textFieldStyle(.plain)
            .focused($focused)
            .submitLabel(.go)
            .onSubmit { preview() }
            .accessibilityIdentifier("shortcut.input")
            if !text.isEmpty { NumiClearFieldButton(text: binding) }
        }
        .padding(.horizontal, NumiSpacing.s3)
        .numiField(active: focused)
    }

    private func preview(sample: String? = nil) {
        focused = false
        withAnimation(NumiMotion.feedback(reduce: reduceMotion)) {
            if let sample {
                sampleKey = sample
                typedText = ""
            }
            submitted = true
        }
    }

    private func result(for phrase: String) -> some View {
        let draft: ShortcutDraft?
        let message: String
        do {
            let rules = try MerchantRule.decode(merchantData)
            let index = ledger.map { MerchantIndex(rules, ledger: $0.id) }
            guard index?.conflict == nil else { throw ShortcutRequest.Failure.ambiguous }
            if let ledger, let parsed = try ShortcutRequest(phrase, currencyCode: ledger.currencyCode,
                                                           categories: categories, merchants: index).local {
                draft = try ShortcutDraft(parsed: parsed, ledger: ledger, categories: categories, accounts: accounts)
                message = ""
            } else {
                draft = nil
                message = NumiLocalized.string(ledger == nil ? "error.transaction.no.ledger" : "shortcut.unknown")
            }
        } catch {
            draft = nil
            message = ShortcutRequest.feedback(for: error)
        }
        return VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            if let draft {
                HStack {
                    Text(draft.kindName).font(NumiFont.bodyStrong)
                    Spacer()
                    Text(privacy.display(draft.amount)).font(NumiFont.amount)
                        .foregroundStyle(NumiColor.accentDeep)
                        .accessibilityIdentifier("shortcut.amount")
                }
                Divider()
                detail("siri.try.ledger", draft.ledgerName)
                if let category = draft.categoryName { detail("siri.try.category", category) }
                detail(draft.targetName == nil ? "siri.try.account" : "siri.try.from", draft.accountName)
                if let target = draft.targetName { detail("siri.try.to", target) }
            } else {
                HStack {
                    PicnicIcon(name: "info", size: 22)
                    Text(message).font(NumiFont.body).accessibilityIdentifier("shortcut.feedback")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(NumiSpacing.s4)
        .numiCard()
    }

    private func detail(_ key: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(NumiLocalized.string(key)).foregroundStyle(NumiColor.textSecondary)
            Spacer(minLength: NumiSpacing.s3)
            Text(value).multilineTextAlignment(.trailing).accessibilityIdentifier(key)
        }.font(NumiFont.body)
    }

    private var instructions: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            HStack {
                PicnicIcon(name: "mic", size: 24)
                Text(NumiLocalized.string("siri.try.how")).font(NumiFont.bodyStrong)
            }
            Text(NumiLocalized.string("siri.shortcuts.step.open"))
            Text(NumiLocalized.string("siri.shortcuts.step.record"))
            Text(NumiLocalized.string("siri.shortcuts.step.setup")).foregroundStyle(NumiColor.textSecondary)
        }
        .font(NumiFont.bodySmall)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(NumiSpacing.s4)
        .numiCard()
    }
}
