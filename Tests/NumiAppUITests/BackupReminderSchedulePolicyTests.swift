import XCTest
@testable import NumiAppUI

final class BackupReminderSchedulePolicyTests: XCTestCase {
    func testNextReminderUsesConfiguredIntervalAfterLastBackup() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let lastBackup = Date(timeIntervalSince1970: 1_700_000_000)

        XCTAssertEqual(
            BackupReminderSchedulePolicy.nextReminderDate(
                lastBackupAt: lastBackup,
                intervalDays: 14,
                now: lastBackup,
                calendar: calendar
            ),
            calendar.date(byAdding: .day, value: 14, to: lastBackup)
        )
    }

    func testNextReminderUsesTheNextMinuteWhenNoBackupExists() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let nextMinute = calendar.date(
            byAdding: .minute,
            value: 1,
            to: calendar.dateInterval(of: .minute, for: now)!.start
        )

        XCTAssertEqual(
            BackupReminderSchedulePolicy.nextReminderDate(
                lastBackupAt: nil,
                intervalDays: 7,
                now: now
            ),
            nextMinute
        )
    }

    func testNextReminderUsesTheNextMinuteWhenAChangedIntervalIsAlreadyDue() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let lastBackup = calendar.date(byAdding: .day, value: -14, to: now)!
        let nextMinute = calendar.date(
            byAdding: .minute,
            value: 1,
            to: calendar.dateInterval(of: .minute, for: now)!.start
        )

        XCTAssertEqual(
            BackupReminderSchedulePolicy.nextReminderDate(
                lastBackupAt: lastBackup,
                intervalDays: 7,
                now: now,
                calendar: calendar
            ),
            nextMinute
        )
    }

    func testOnlyPersistsAnEnabledReminderAfterSchedulingSucceeds() {
        XCTAssertFalse(
            BackupReminderPreferencePolicy.enabledValue(
                requestedEnabled: true,
                schedulingSucceeded: false
            )
        )
        XCTAssertTrue(
            BackupReminderPreferencePolicy.enabledValue(
                requestedEnabled: true,
                schedulingSucceeded: true
            )
        )
        XCTAssertFalse(
            BackupReminderPreferencePolicy.enabledValue(
                requestedEnabled: false,
                schedulingSucceeded: true
            )
        )
    }

    func testClockRollbackAndInvalidIntervalsDoNotSilentlyDelayReminder() {
        let now = Date(timeIntervalSince1970: 1_800_000_005)
        let future = now.addingTimeInterval(60 * 86400)
        XCTAssertEqual(BackupReminderSchedulePolicy.nextReminderDate(lastBackupAt: future, intervalDays: 14, now: now),
                       now.addingTimeInterval(55))
        for invalid in [-1, 0, 2, 31] {
            XCTAssertNil(BackupReminderSchedulePolicy.nextReminderDate(lastBackupAt: now, intervalDays: invalid, now: now))
        }
    }

    func testFutureDeadlineWithinThisMinuteCannotBeRoundedIntoThePast() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_005)
        let last = now.addingTimeInterval(10 - 7 * 86400)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let date = try XCTUnwrap(BackupReminderSchedulePolicy.nextReminderDate(
            lastBackupAt: last, intervalDays: 7, now: now, calendar: calendar))
        XCTAssertEqual(date, now.addingTimeInterval(10))
        let fire = BackupReminderSchedulePolicy.triggerDate(date)
        XCTAssertEqual(fire, now.addingTimeInterval(55))
        XCTAssertEqual(BackupReminderSchedulePolicy.triggerDate(fire), fire)
    }

    func testTomorrowAndCyclesUseLocalWallTimeAcrossDaylightSaving() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 9)))
        XCTAssertEqual(BackupReminderSchedulePolicy.tomorrow(from: now, calendar: calendar),
                       now.addingTimeInterval(23 * 3600))
        for days in [7, 14, 30] {
            let next = try XCTUnwrap(BackupReminderSchedulePolicy.nextReminderDate(
                lastBackupAt: now, intervalDays: days, now: now, calendar: calendar))
            XCTAssertEqual(calendar.component(.hour, from: next), 9)
            XCTAssertEqual(next.timeIntervalSince(now), Double((24 * days - 1) * 3600))
        }
    }

    func testTomorrowAtEndOfDayDoesNotSkipTheNextDay() throws {
        let calendar = Calendar(identifier: .gregorian)
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 23, minute: 59, second: 58)))
        let next = try XCTUnwrap(BackupReminderSchedulePolicy.tomorrow(from: now, calendar: calendar))
        XCTAssertEqual(calendar.component(.day, from: next), 1)
        XCTAssertEqual(calendar.component(.hour, from: next), 23)
        XCTAssertEqual(calendar.component(.minute, from: next), 59)
    }
}
