import XCTest
import NumiCore
@testable import NumiAppUI

final class PlanReminderScheduleTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }

    override func setUp() {
        super.setUp()
        NumiAppUILocalization.registerBundle()
    }

    func testLocalDayAndTimeAcrossDSTAndMonthBoundary() {
        for lead in [0, 1, 3, 7] {
            let result = ReminderSchedulePolicy.fireDate(due: date(10, 19, 42), days: lead, minute: 555,
                                                          calendar: calendar, now: date(1))
            XCTAssertEqual(result, date(10 - lead, 9, 15))
        }
        XCTAssertEqual(ReminderSchedulePolicy.fireDate(due: date(9), days: 1, minute: 150,
                                                        calendar: calendar, now: date(2)), date(8, 3))
        XCTAssertEqual(ReminderSchedulePolicy.fireDate(due: date(1), days: 1, minute: 540,
                                                        calendar: calendar, now: date(-2)), date(0, 9))
        XCTAssertNil(ReminderSchedulePolicy.fireDate(due: date(9), days: 1, minute: 540,
                                                      calendar: calendar, now: date(8, 9)))
        XCTAssertNil(ReminderSchedulePolicy.fireDate(due: date(9), days: 1, minute: 1440,
                                                      calendar: calendar, now: date(2)))
    }

    func testPrivateByDefaultAndLockOrHiddenAmountsOverridePreview() throws {
        var sub = Subscription(name: "Special Club", amount: .init(minorUnits: 12345, currencyCode: "USD"),
                               cycle: .monthly, nextBillingDate: date(10, 15))
        func schedule(_ options: PlanReminderOptions) -> PlanReminderSchedule {
            PlanReminderSchedule(subscriptions: [sub], plans: [], periods: [], options: options, now: date(1), calendar: calendar)
        }
        let id = PlanReminderID.subscription(sub.id)
        let basic = try XCTUnwrap(schedule(.init()).requests[id])
        XCTAssertFalse(basic.body.contains(sub.name))
        XCTAssertFalse(basic.body.contains("123"))
        XCTAssertEqual(schedule(.init(showDetails: true, locked: true)).requests[id], basic)
        XCTAssertEqual(schedule(.init(showDetails: true, hideAmounts: true)).requests[id], basic)
        let detailed = try XCTUnwrap(schedule(.init(subscriptionDays: 7, showDetails: true)).requests[id])
        XCTAssertTrue(detailed.body.contains(sub.name))
        XCTAssertTrue(detailed.body.contains(sub.amount.formatted()))
        XCTAssertEqual(detailed.fire, date(3, 9))
        XCTAssertFalse(detailed.body.contains("明天"))
        XCTAssertFalse(detailed.body.contains("tomorrow"))
        sub.isEnabled = false
        XCTAssertNil(schedule(.init()).requests[id])
        XCTAssertTrue(schedule(.init()).inventory.contains(id))
    }

    func testInstallmentsIgnoreSettledAndElapsedPeriodsAndUseFinalRemainder() throws {
        let plan = InstallmentPlan(name: "Phone", totalAmount: .init(minorUnits: 10000, currencyCode: "USD"),
                                   feePerPeriod: .zero(currencyCode: "USD"), periodCount: 3, firstPaymentDate: date(2))
        let id = PlanReminderID.installment(plan.id)
        var periods = [InstallmentPeriod(planID: plan.id, periodIndex: 2, dueDate: date(25)),
                       InstallmentPeriod(planID: plan.id, periodIndex: 1, dueDate: date(18), isSkipped: true),
                       InstallmentPeriod(planID: plan.id, periodIndex: 0, dueDate: date(2))]
        func schedule() -> PlanReminderSchedule {
            PlanReminderSchedule(subscriptions: [], plans: [plan], periods: periods,
                                 options: .init(installmentDays: 3, showDetails: true), now: date(10), calendar: calendar)
        }
        let request = try XCTUnwrap(schedule().requests[id])
        XCTAssertEqual(request.fire, date(22, 9))
        XCTAssertTrue(request.body.contains(Money(minorUnits: 3334, currencyCode: "USD").formatted()))
        periods[0].isPaid = true
        XCTAssertNil(schedule().requests[id])
    }

    func testOnlyOwnsExactNotificationIdentifiers() {
        let id = UUID()
        for key in [PlanReminderID.subscription(id), .installment(id)] {
            XCTAssertEqual(PlanReminderID(key.identifier), key)
            XCTAssertNil(PlanReminderID(key.identifier + "-other"))
        }
        XCTAssertNil(PlanReminderID("backup-reminder"))
        XCTAssertNil(PlanReminderID("subscription-reminder-unknown"))
    }
}
