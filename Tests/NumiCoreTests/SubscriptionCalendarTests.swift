import Foundation
import XCTest
@testable import NumiCore

final class SubscriptionCalendarTests: XCTestCase {
    private var calendar: Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return result
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 9, minute: 15))!
    }

    private func plan(_ start: Date, _ cycle: SubscriptionCycle = .monthly, interval: SubscriptionInterval? = nil) -> Subscription {
        Subscription(name: "Music", amount: Money(minorUnits: 900, currencyCode: "CNY"), cycle: cycle,
                     customInterval: interval, nextBillingDate: start)
    }

    func testMonthlyReturnsToChosenDayAfterShortMonthsIncludingForecast() {
        for day in [28, 29, 30, 31] {
            let start = date(2027, 1, day)
            let sub = plan(start)
            let expected = [start, date(2027, 2, 28), date(2027, 3, day), date(2027, 4, min(day, 30)), date(2027, 5, day)]
            let end = date(2027, 5, 31)
            XCTAssertEqual(sub.dueDates(through: end, calendar: calendar), expected)
            let forecast = UpcomingPlanCashflowForecast.make(subscriptions: [sub], installmentPlans: [], installmentPeriods: [],
                from: start, through: end, currencyCode: "CNY", calendar: calendar)
            XCTAssertEqual(forecast.items.map(\.dueDate), expected)
            XCTAssertEqual(sub.nextBillingDate, start)
        }
    }

    func testLeapDayReturnsInLeapYear() {
        let start = date(2024, 2, 29)
        for sub in [plan(start, .yearly), plan(start, .custom, interval: .init(value: 2, unit: .year))] {
            XCTAssertEqual(sub.dueDates(through: date(2028, 2, 29), calendar: calendar).last, date(2028, 2, 29))
        }
    }

    func testQuarterlyAndCustomMonthlyUseOriginalDay() {
        let start = date(2027, 1, 31)
        for sub in [plan(start, .quarterly), plan(start, .custom, interval: .init(value: 3, unit: .month))] {
            XCTAssertEqual(sub.dueDates(through: date(2027, 7, 31), calendar: calendar),
                           [start, date(2027, 4, 30), date(2027, 7, 31)])
        }
    }

    func testFirstWeekdayNeverBackdatesNewSelection() {
        for (month, day, expectedMonth, expectedDay) in [(5, 1, 5, 3), (5, 3, 5, 3), (5, 4, 6, 1)] {
            let result = Subscription.firstBillingDate(onOrAfter: date(2027, month, day),
                                                       cycle: .monthlyFirstWeekday, calendar: calendar)
            XCTAssertTrue(calendar.isDate(result, inSameDayAs: date(2027, expectedMonth, expectedDay)))
        }
    }

    func testLegacyDateIsNotAssumedToBeMonthEndAndClippedDateRoundTrips() throws {
        let encoder = JSONEncoder()
        let legacy = try encoder.encode(plan(date(2027, 2, 28)))
        XCTAssertFalse(String(decoding: legacy, as: UTF8.self).contains("originalBillingDay"))
        let sub = try JSONDecoder().decode(Subscription.self, from: legacy)
        XCTAssertEqual(sub.advanced(calendar: calendar)?.nextBillingDate, date(2027, 3, 28))
        let clipped = try XCTUnwrap(plan(date(2027, 1, 30)).advanced(calendar: calendar))
        let restored = try JSONDecoder().decode(Subscription.self, from: encoder.encode(clipped))
        XCTAssertEqual(restored.originalBillingDay, 30)
        XCTAssertEqual(restored.advanced(calendar: calendar)?.nextBillingDate, date(2027, 3, 30))
        XCTAssertNil(restored.advanced(calendar: calendar)?.originalBillingDay)
    }
}
