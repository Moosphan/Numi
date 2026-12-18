import SwiftUI
import NumiCore

struct ShortcutMerchantSettings: View {
    let ledger: Ledger
    let snapshot: (() -> BookkeepingSnapshot)?
    @AppStorage private var learning: Bool

    init(ledger: Ledger, snapshot: (() -> BookkeepingSnapshot)?) {
        self.ledger = ledger
        self.snapshot = snapshot
        _learning = AppStorage(wrappedValue: false, MerchantRule.learningKey(ledger.id))
    }

    var body: some View {
        NumiFormGroup {
            Toggle(NumiLocalized.string("quickSetup.learn"), isOn: $learning)
                .toggleStyle(NumiSwitchStyle()).accessibilityIdentifier("quickSetup.learn")
            Text(ledger.localizedDisplayName + " · " + NumiLocalized.string("quickSetup.learnHint"))
                .font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true).padding(.bottom, NumiSpacing.s2)
            if let snapshot {
                Divider()
                NavigationLink {
                    MerchantLibrary(ledger: ledger.id, snapshot: snapshot)
                } label: {
                    NumiValueRow(title: NumiLocalized.string("merchant.library"), icon: "storefront") {
                        NumiSymbol(systemName: "chevron.right", size: 15)
                    }
                }
                .buttonStyle(NumiPressStyle()).accessibilityIdentifier("quickSetup.merchants")
            }
        }
    }
}

struct ShortcutTemplateSettings: View {
    let ledger: Ledger
    let accounts: [Account]
    let categories: [NumiCore.Category]
    @AppStorage(QuickTemplate.storageKey) private var saved = QuickTemplates()
    @State private var editing: QuickTemplate?
    @Environment(\.privacyAmountDisplayPolicy) private var privacy

    var body: some View {
        let items = saved.values.filter { $0.record.ledgerID == ledger.id }
        let available = QuickTemplate.Availability(categories: categories, accounts: accounts)
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: NumiSpacing.s2) {
                Text(ledger.localizedDisplayName).numiSectionHeading()
                ForEach(items) { template in
                    let valid = available.canUse(template, in: ledger)
                    Button { editing = template } label: {
                        NumiValueRow(title: template.name, icon: "pin") {
                            if !valid {
                                Text(NumiLocalized.string("nm.invalid")).foregroundStyle(NumiColor.negativeText)
                            } else if template.fixed {
                                Text(privacy.display(template.record.amount))
                            } else {
                                Text(NumiLocalized.string("quickSetup.ask"))
                            }
                            NumiSymbol(systemName: "chevron.right", size: 15)
                        }.padding(.horizontal, NumiSpacing.s3).numiCard()
                    }
                    .disabled(!valid)
                    .buttonStyle(NumiPressStyle()).accessibilityIdentifier("quickSetup.template." + template.id.uuidString)
                }
            }
            .numiSheet(item: $editing) { original in
                TemplateEditor(template: original) { updated in
                    if let index = saved.values.firstIndex(of: original) { saved.values[index] = updated }
                    editing = nil
                }
            }
        }
    }
}
