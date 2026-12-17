import SwiftUI
import NumiCore

extension Subscription {
    /// Editing the name, account or price during a short month must keep the original billing day.
    func rescheduled(cycle: SubscriptionCycle, interval: SubscriptionInterval?, selection: Date,
                     calendar: Calendar = .current) -> Subscription {
        let interval = cycle == .custom ? interval : nil
        guard self.cycle != cycle || customInterval != interval ||
                !calendar.isDate(nextBillingDate, inSameDayAs: selection) else { return self }
        var updated = self
        updated.cycle = cycle
        updated.customInterval = interval
        updated.nextBillingDate = Self.firstBillingDate(onOrAfter: selection, cycle: cycle, calendar: calendar)
        updated.originalBillingDay = nil
        return updated
    }

    func previewDates(calendar: Calendar = .current) -> [Date] {
        guard scheduled(nextBillingDate, calendar: calendar) else { return [] }
        var dates = [nextBillingDate]
        var current = self
        for _ in 1..<3 {
            guard let next = current.advanced(calendar: calendar), next.scheduled(next.nextBillingDate, calendar: calendar) else { break }
            dates.append(next.nextBillingDate)
            current = next
        }
        return dates
    }

    var billingCycleLabel: String {
        guard cycle == .custom, let interval = customInterval else { return cycle.displayName }
        if interval.value == 1 {
            switch interval.unit {
            case .day: return SubscriptionCycle.daily.displayName
            case .week: return SubscriptionCycle.weekly.displayName
            case .month: return SubscriptionCycle.monthly.displayName
            case .year: return SubscriptionCycle.yearly.displayName
            }
        }
        return NumiLocalized.string("billing.every." + interval.unit.rawValue, interval.value)
    }
}

struct SubscriptionSchedulePreview: View {
    let subscription: Subscription
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private var layout: AnyLayout {
        typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 8))
    }

    private var hint: String? {
        switch subscription.cycle {
        case .monthlyFirstWeekday: return NumiLocalized.string("billing.firstWeekday")
        case .weekdays: return NumiLocalized.string("billing.weekdays")
        default:
            guard let day = subscription.billingDay(), day > 28 else { return nil }
            return NumiLocalized.string("billing.shortMonth", day)
        }
    }

    var body: some View {
        let dates = subscription.previewDates()
        VStack(alignment: .leading, spacing: NumiSpacing.s2) {
            HStack(spacing: NumiSpacing.s2) {
                NumiSymbol(systemName: "calendar.badge.clock", size: 22)
                    .accessibilityHidden(true)
                Text(NumiLocalized.string("billing.preview"))
                    .font(NumiFont.bodyStrong)
                    .foregroundStyle(NumiColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            }
            layout {
                ForEach(Array(dates.enumerated()), id: \.offset) { index, date in
                    VStack(spacing: 2) {
                        Text(date.numiFormatted(.dateTime.year()))
                            .font(NumiFont.caption)
                            .foregroundStyle(NumiColor.textSecondary)
                        Text(date.numiFormatted(.dateTime.month(.abbreviated).day()))
                            .font(NumiFont.bodyStrong)
                            .foregroundStyle(index == 0 ? NumiColor.accentDeep : NumiColor.textPrimary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, NumiSpacing.s2)
                    .background(NumiPaper(fill: index == 0 ? NumiColor.iconBackground : NumiColor.surfaceCardSubtle))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(date.numiFormatted(.dateTime.year().month().day()))
                    .accessibilityIdentifier("billing.date.\(index)")
                }
            }
            .accessibilityElement(children: .contain)
            .contentTransition(.opacity)
            .animation(NumiMotion.feedback(reduce: reduceMotion), value: dates)
            if let hint {
                Text(hint)
                    .font(NumiFont.footnote)
                    .foregroundStyle(NumiColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("billing.hint")
            }
        }
    }
}
