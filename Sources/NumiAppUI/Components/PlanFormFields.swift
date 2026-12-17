import SwiftUI
import NumiCore

struct PlanIdentityFields: View {
    let installment: Bool
    let currency: String
    @Binding var name: String
    @Binding var amount: String
    @Binding var logo: PlanLogo?
    @Binding var note: String

    var body: some View {
        let prefix = installment ? "installment" : "subscription"
        NumiFormGroup {
            NumiEntryRow(title: NumiLocalized.string(prefix + ".name"), text: $name,
                         id: "input." + prefix + "Name", hint: NumiLocalized.string("plan.required"))
            Divider()
            NumiEntryRow(title: NumiLocalized.string(installment ? "installment.total" : "subscription.amount"),
                         text: $amount, id: installment ? "input.installmentTotal" : "input.subscriptionAmount",
                         currency: currency)
            Divider()
            PlanLogoField(logo: $logo, fallback: installment ? "creditcard" : "repeat")
            Divider()
            NumiEntryRow(title: NumiLocalized.string("record.note"), text: $note,
                         id: "input." + prefix + "Note", hint: NumiLocalized.string("plan.optional"))
        }
    }
}

struct PlanAccountField: View {
    let accounts: [Account]
    @Binding var selection: UUID?
    let id: String

    var body: some View {
        let account = accounts.first { $0.id == selection }
        NumiMenuRow(title: NumiLocalized.string("record.account"), icon: (account?.type ?? .other).picnicSymbol,
                    selection: $selection, values: accounts.map { Optional($0.id) }, id: id) { value in
            accounts.first { $0.id == value }?.localizedDisplayName ?? NumiLocalized.string("goal.relink")
        }
        .disabled(accounts.isEmpty)
        if account == nil {
            Text(NumiLocalized.string(accounts.isEmpty ? "plan.noAccount" : "plan.reselect"))
                .font(NumiFont.footnote).foregroundStyle(NumiColor.negativeText)
                .fixedSize(horizontal: false, vertical: true).padding(.bottom, 8)
        }
    }
}

struct InstallmentPreview: View {
    let payment: PlanPaymentDraft
    let plan: InstallmentPlan
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let first = plan.amountPerPeriod
        let last = plan.amount(for: plan.periodCount - 1)
        VStack(alignment: .leading, spacing: 6) {
            Text(NumiLocalized.string("installment.per.period", privacy.display(first)))
                .font(NumiFont.bodyStrong).accessibilityIdentifier("payment.regular")
            if last != first && !privacy.isHidden {
                Text(NumiLocalized.string("plan.last", privacy.display(last)))
            }
            Text(NumiLocalized.string("plan.repayment", privacy.display(payment.repayment), privacy.display(payment.fees)))
                .accessibilityIdentifier("payment.repayment")
        }
        .font(NumiFont.bodySmall)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(NumiPaper(fill: NumiColor.sky, radius: NumiRadius.card))
        .contentTransition(reduce ? .identity : .numericText())
        .animation(NumiMotion.press(reduce: reduce), value: payment.repayment)
    }
}

struct PlanCategoryField: View {
    let categories: [NumiCore.Category]
    let suggestion: UUID?
    @Binding var selection: UUID?
    let id: String

    var body: some View {
        let selected = selection ?? suggestion
        let choices = categories.filter { !$0.isHidden && $0.kind == .expense }
        NumiMenuRow(title: NumiLocalized.string("record.category"), icon: "square.grid.2x2",
                    selection: $selection, values: (suggestion == nil ? [] : [nil]) + choices.map { Optional($0.id) },
                    id: id) { value in
            guard let category = choices.first(where: { $0.id == (value ?? suggestion) }) else {
                return NumiLocalized.string("goal.relink")
            }
            return value == nil ? NumiLocalized.string("plan.suggested", category.localizedDisplayName)
                                : category.localizedDisplayName
        }
        if !choices.contains(where: { $0.id == selected }) {
            Text(NumiLocalized.string("plan.category")).font(NumiFont.footnote)
                .foregroundStyle(NumiColor.negativeText)
        }
    }
}

enum BillingPreference: CaseIterable, Hashable {
    case inherited, automatic, confirmation
    init(_ value: Bool?) {
        self = value.map { $0 ? .confirmation : .automatic } ?? .inherited
    }
    var overrideValue: Bool? {
        switch self {
        case .inherited: nil
        case .automatic: false
        case .confirmation: true
        }
    }
    func label(global: Bool) -> String {
        let mode = NumiLocalized.string((overrideValue ?? global) ? "plan.confirm" : "plan.auto")
        return self == .inherited ? NumiLocalized.string("plan.inherit", mode) : mode
    }
}
