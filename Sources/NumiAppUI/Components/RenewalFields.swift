import SwiftUI
import NumiCore

struct RenewalDraft {
    enum Mode: String, CaseIterable { case automatic, manual, trial }
    enum State: String, CaseIterable { case active, paused, timed, cancelled }
    var mode: Mode = .automatic
    var state: State = .active
    var price = ""
    var site = ""
    var resume = Date()
    var ends = false
    var end = Date()
    var expanded = false

    init(_ plan: Subscription?) {
        guard let plan else { return }
        let terms = plan.terms ?? SubscriptionTerms()
        mode = terms.trial ? .trial : terms.manual ? .manual : .automatic
        state = terms.cancelled ? .cancelled : !plan.isEnabled ? .paused : plan.status() == .paused ? .timed : .active
        price = terms.nextPrice.map { AccountDraft.decimalText(for: $0) } ?? ""
        site = terms.managementURL?.absoluteString ?? ""
        resume = terms.resumeOn ?? Date()
        ends = terms.endsOn != nil
        end = terms.endsOn ?? plan.nextBillingDate
        expanded = plan.terms != nil || !plan.isEnabled
    }

    func valid(currency: String) -> Bool {
        (site.isEmpty || SubscriptionTerms.checkedLink(site) != nil) &&
        (price.isEmpty || (PlanPaymentDraft.parse(price, currency: currency)?.minorUnits ?? 0) > 0) &&
        (state != .timed || !ends || Calendar.current.startOfDay(for: resume) < Calendar.current.startOfDay(for: end))
    }

    func apply(to plan: inout Subscription) {
        var terms = plan.terms ?? SubscriptionTerms()
        terms.manual = mode == .manual
        terms.trial = mode == .trial
        terms.cancelled = state == .cancelled
        terms.endsOn = ends ? end : nil
        terms.resumeOn = state == .timed ? resume : nil
        terms.managementURL = SubscriptionTerms.checkedLink(site)
        terms.nextPrice = PlanPaymentDraft.parse(price, currency: plan.amount.currencyCode)
        let paused = !plan.isEnabled || plan.status() == .paused
        plan.terms = terms == SubscriptionTerms() ? nil : terms
        plan.isEnabled = state == .active || state == .timed
        if plan.isEnabled && (paused || state == .timed) {
            plan.resume(on: state == .timed ? resume : Date())
        }
    }
}

struct RenewalFields: View {
    @Binding var draft: RenewalDraft
    let currency: String
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        NumiFormGroup {
            Button {
                withAnimation(NumiMotion.tab(reduce: reduce)) { draft.expanded.toggle() }
            } label: {
                NumiValueRow(title: NumiLocalized.string("renew.options"), icon: "repeat") {
                    if !draft.expanded { Text(NumiLocalized.string("renew." + draft.mode.rawValue)) }
                    NumiSymbol(systemName: "chevron.right", size: 15)
                        .rotationEffect(.degrees(draft.expanded ? 90 : 0))
                }
            }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("renew.expand")
            if draft.expanded {
                Divider()
                NumiMenuRow(title: NumiLocalized.string("renew.mode"), selection: $draft.mode,
                            values: RenewalDraft.Mode.allCases, id: "renew.mode") { NumiLocalized.string("renew." + $0.rawValue) }
                if draft.mode != .automatic {
                    hint(draft.mode == .trial ? "renew.trialHint" : "renew.manualHint")
                }
                Divider()
                NumiEntryRow(title: NumiLocalized.string("renew.once"), text: $draft.price,
                             id: "renew.once", currency: currency, hint: NumiLocalized.string("plan.optional"))
                Divider()
                NumiMenuRow(title: NumiLocalized.string("renew.state"), selection: $draft.state,
                            values: RenewalDraft.State.allCases, id: "renew.state") { NumiLocalized.string("renew." + $0.rawValue) }
                if draft.state == .timed {
                    NumiDayRow(title: NumiLocalized.string("renew.resume"), date: $draft.resume,
                               earliest: Calendar.current.startOfDay(for: Date()))
                }
                Divider()
                Toggle(NumiLocalized.string("renew.limit"), isOn: $draft.ends).font(NumiFont.bodySmall)
                    .toggleStyle(NumiSwitchStyle()).frame(minHeight: 48)
                if draft.ends { NumiDayRow(title: NumiLocalized.string("renew.ends"), date: $draft.end) }
                Divider()
                NumiEntryRow(title: NumiLocalized.string("renew.site"), text: $draft.site, id: "renew.site", hint: "https://")
                    .autocorrectionDisabled()
                hint(draft.valid(currency: currency) ? "renew.local" : "renew.invalid")
            }
        }
        .animation(NumiMotion.tab(reduce: reduce), value: draft.state)
        .animation(NumiMotion.tab(reduce: reduce), value: draft.ends)
    }

    private func hint(_ key: String) -> some View {
        Text(NumiLocalized.string(key)).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
