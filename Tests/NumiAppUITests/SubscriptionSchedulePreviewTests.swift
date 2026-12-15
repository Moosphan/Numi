import XCTest
import NumiCore
@testable import NumiAppUI

final class SubscriptionSchedulePreviewTests: XCTestCase {
    private let calendar = Calendar(identifier: .gregorian)
    private func date(_ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: 2027, month: month, day: day, hour: 8))!
    }

    private var subscription: Subscription {
        Subscription(ledgerID: UUID(), name: "Music", amount: .init(minorUnits: 900, currencyCode: "CNY"),
                     cycle: .monthly, accountID: UUID(), nextBillingDate: date(1, 31), note: "Family")
    }

    func testEditingClippedDatePreservesDayUnlessScheduleChanges() throws {
        let sub = try XCTUnwrap(subscription.advanced(calendar: calendar))
        let copy = sub.rescheduled(cycle: .monthly, interval: nil, selection: sub.nextBillingDate, calendar: calendar)
        XCTAssertEqual(copy, sub)
        XCTAssertEqual(copy.previewDates(calendar: calendar), [date(2, 28), date(3, 31), date(4, 30)])
        let edited = sub.rescheduled(cycle: .monthly, interval: nil, selection: date(2, 27), calendar: calendar)
        XCTAssertEqual(edited.previewDates(calendar: calendar), [date(2, 27), date(3, 27), date(4, 27)])
        XCTAssertEqual(edited.note, sub.note)
        XCTAssertEqual(edited.ledgerID, sub.ledgerID)
        XCTAssertEqual(edited.accountID, sub.accountID)
        let quarterly = sub.rescheduled(cycle: .quarterly, interval: nil, selection: date(2, 28), calendar: calendar)
        XCTAssertNil(quarterly.originalBillingDay)
        XCTAssertEqual(quarterly.previewDates(calendar: calendar), [date(2, 28), date(5, 28), date(8, 28)])
    }

    func testPreviewAgreesWithForecastForAllCyclesAndHonorsPause() {
        for cycle in SubscriptionCycle.allCases {
            var sub = subscription.rescheduled(cycle: cycle, interval: .init(value: 2, unit: .month),
                                               selection: date(1, 15), calendar: calendar)
            let dates = sub.previewDates(calendar: calendar)
            XCTAssertEqual(dates.count, 3)
            XCTAssertEqual(dates, sub.dueDates(through: dates.last!, calendar: calendar))
            sub.isEnabled = false
            XCTAssertTrue(sub.previewDates(calendar: calendar).isEmpty)
        }
    }

    func testScheduleCopyAndIntervalsInAllLanguages() {
        NumiAppUILocalization.registerBundle()
        for language in ["zh-Hans", "zh-Hant", "en", "ja"] {
            let locale = Locale(identifier: language)
            for key in ["preview", "firstWeekday", "weekdays", "automatic", "manual", "invalid", "start"] {
                let full = "billing." + key
                XCTAssertNotEqual(NumiLocalized.lookup(full, locale: locale), full)
            }
            for unit in SubscriptionIntervalUnit.allCases {
                let label = NumiLocalized.format("billing.every." + unit.rawValue, arguments: [13], locale: locale)
                XCTAssertTrue(label.contains("13"))
            }
            XCTAssertTrue(NumiLocalized.format("billing.shortMonth", arguments: [31], locale: locale).contains("31"))
        }
    }
}
