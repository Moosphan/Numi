import SwiftUI
import NumiCore

struct SubscriptionCenter: View {
    let plans: [Subscription]
    let ledger: Ledger
    let revision: Int
    let records: () -> [NumiCore.Transaction]
    @Binding var filter: Subscription.Status?
    let add: (Subscription) -> Void
    @State private var review: SubscriptionReview?
    @AppStorage("renew.ignored") private var ignored = ""
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button {
                    let result = review == nil ? SubscriptionReview(ledger: ledger, subscriptions: plans, records: records()) : nil
                    withAnimation(NumiMotion.tab(reduce: reduce)) { review = result }
                } label: {
                    HStack {
                        NumiSymbol(systemName: "chart.bar", size: 21)
                        Text(NumiLocalized.string("renew.center")).font(NumiFont.bodyStrong)
                        NumiSymbol(systemName: "chevron.right", size: 14).rotationEffect(.degrees(review == nil ? 0 : 90))
                    }.frame(minHeight: 44)
                }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("renew.center")
                Spacer()
                Menu {
                    Picker(NumiLocalized.string("renew.state"), selection: $filter) {
                        Text(NumiLocalized.string("renew.all")).tag(Subscription.Status?.none)
                        ForEach(Subscription.Status.allCases, id: \.self) { state in
                            Text(NumiLocalized.string("renew." + state.rawValue)).tag(Optional(state))
                        }
                    }
                } label: {
                    Label(NumiLocalized.string("renew." + (filter?.rawValue ?? "all")), picnicSymbol: "line.3.horizontal.decrease.circle")
                        .font(NumiFont.bodySmall).frame(minHeight: 44)
                }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("renew.filter")
            }
            if let review {
                VStack(alignment: .leading, spacing: 6) {
                    metric("renew.year", review.annual)
                    metric("renew.month", review.monthly)
                    metric("renew.paid", review.actual)
                    Text(NumiLocalized.string("renew.method", ledger.currencyCode))
                        .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                }.accessibilityElement(children: .contain)
                ForEach(review.overlaps, id: \.first?.id) { group in
                    let key = group.map(\.id.uuidString).sorted().joined(separator: "-")
                    if !hidden(key) {
                        Divider()
                        hint("renew.overlap", group.map(\.name).joined(separator: " · "), key)
                    }
                }
                ForEach(review.suggestions) { item in
                    let key = item.id.uuidString
                    if !hidden(key) {
                        Divider()
                        hint("renew.repeat", item.name + " · " + privacy.display(item.amount), key)
                        Button(NumiLocalized.string("subscription.add")) { add(item) }
                            .buttonStyle(NumiPressStyle()).frame(minHeight: 44)
                    }
                }
                if ignored.contains(ledger.id.uuidString) {
                    Button(NumiLocalized.string("renew.reset")) {
                        ignored = ignored.split(separator: ",").filter { !$0.hasPrefix(ledger.id.uuidString) }.joined(separator: ",")
                    }.buttonStyle(NumiPressStyle()).frame(minHeight: 44)
                }
            }
        }
        .foregroundStyle(NumiColor.accentDeep)
        .padding(.horizontal, 16).padding(.vertical, 6).numiCard()
        .onChange(of: revision) { _, _ in
            if review != nil { review = SubscriptionReview(ledger: ledger, subscriptions: plans, records: records()) }
        }
    }

    private func hidden(_ key: String) -> Bool {
        ignored.split(separator: ",").contains(Substring(ledger.id.uuidString + "/" + key))
    }

    private func metric(_ title: String, _ amount: Money?) -> some View {
        HStack {
            Text(NumiLocalized.string(title)).font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
            Spacer()
            Text(amount.map { privacy.display($0) } ?? "—").font(NumiFont.bodyStrong)
                .foregroundStyle(NumiColor.textPrimary)
        }.accessibilityElement(children: .combine).accessibilityIdentifier(title)
    }

    private func hint(_ title: String, _ text: String, _ key: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(NumiLocalized.string(title)).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                Text(text).font(NumiFont.bodySmall).foregroundStyle(NumiColor.textPrimary)
            }
            Spacer()
            Button(NumiLocalized.string("renew.ignore")) {
                withAnimation(NumiMotion.feedback(reduce: reduce)) { ignored += "," + ledger.id.uuidString + "/" + key }
            }.buttonStyle(NumiPressStyle()).frame(minHeight: 44)
        }
    }
}

struct RenewalDetails: View {
    let plan: Subscription
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            let terms = plan.terms ?? SubscriptionTerms()
            Text(NumiLocalized.string("renew.mode")).numiSectionHeading()
            Text(NumiLocalized.string(terms.manual ? "renew.manual" : terms.trial ? "renew.trialNotice" : "renew.automatic"))
            if let day = terms.resumeOn, plan.status() == .paused { date("renew.resume", day) }
            if let day = terms.endsOn { date("renew.ends", day) }
            let increased = terms.changes.last.map { $0.current.minorUnits > $0.previous.minorUnits } ?? false
            if increased || plan.nextPrice.minorUnits > plan.amount.minorUnits {
                Text(NumiLocalized.string("renew.increase")).foregroundStyle(NumiColor.negativeText)
            }
            if !terms.changes.isEmpty {
                Divider()
                Text(NumiLocalized.string("renew.history")).font(NumiFont.bodyStrong)
                ForEach(terms.changes.indices.reversed(), id: \.self) { index in
                    let entry = terms.changes[index]
                    date(privacy.display(entry.previous) + " → " + privacy.display(entry.current), entry.date, literal: true)
                }
            }
            Divider()
            if let url = terms.managementURL.flatMap({ SubscriptionTerms.checkedLink($0.absoluteString) }) {
                Link(url.host ?? url.absoluteString, destination: url).frame(minHeight: 44)
            }
            if let store = URL(string: "https://apps.apple.com/account/subscriptions") {
                Link(NumiLocalized.string("renew.apple"), destination: store).frame(minHeight: 44)
            }
            Text(NumiLocalized.string("renew.local")).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
        }
        .font(NumiFont.bodySmall).foregroundStyle(NumiColor.textPrimary)
        .frame(maxWidth: .infinity, alignment: .leading).padding(16).numiCard()
    }

    private func date(_ title: String, _ day: Date, literal: Bool = false) -> some View {
        HStack {
            Text(literal ? title : NumiLocalized.string(title))
            Spacer()
            Text(day.numiFormatted(.dateTime.year().month().day())).foregroundStyle(NumiColor.textSecondary)
        }
    }
}
