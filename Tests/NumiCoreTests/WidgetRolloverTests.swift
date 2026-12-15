import XCTest
@testable import NumiCore

final class WidgetRolloverTests: XCTestCase {
    private var calendar: Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = TimeZone(identifier: "America/New_York")!
        return result
    }

    private func start(_ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day))!
    }

    private func snapshot(_ day: Date) -> WidgetSnapshot {
        let values = WidgetSnapshot.Metrics(today: "38", available: "500", monthly: "210", weekly: "125",
            changeDirection: .down, changeAmount: "8", leadingCategory: "Food", leadingAmount: "45",
            dailyAmounts: [1, 2, 3, 4, 5, 6, 7], nextName: "Music", nextDate: day, nextAmount: "99")
        return WidgetSnapshot(day: day, locale: "en", metrics: values, capturedAt: day.addingTimeInterval(3600))
    }

    func testOnlyHistoricalSpendingSurvivesOneLocalMidnight() throws {
        let first = start(1, 31)
        let snapshot = snapshot(first)
        XCTAssertEqual(snapshot.display(at: start(2, 1).addingTimeInterval(-1), calendar: calendar),
                       .current(try XCTUnwrap(snapshot.metrics)))
        guard case .yesterday(let time, let values) = snapshot.display(at: start(2, 1), calendar: calendar) else {
            return XCTFail("Expected yesterday's spending")
        }
        XCTAssertEqual(time, first.addingTimeInterval(3600))
        XCTAssertEqual(values, WidgetSnapshot.Metrics(today: "38", weekly: "125", changeDirection: .down,
            changeAmount: "8", dailyAmounts: [1, 2, 3, 4, 5, 6, 7]))
        XCTAssertEqual(snapshot.display(at: start(2, 2), calendar: calendar), .stale)
        XCTAssertNil(snapshot.validMetrics(at: start(2, 1), calendar: calendar))
    }

    func testSpringAndAutumnBoundariesFollowLocalDays() {
        for (month, day, hours) in [(3, 8, 23), (11, 1, 25)] {
            let first = start(month, day)
            let midnight = start(month, day + 1)
            let wrapped = snapshot(first)
            XCTAssertEqual(midnight.timeIntervalSince(first), Double(hours * 3600))
            XCTAssertEqual(wrapped.timelineDates(from: first.addingTimeInterval(7200), calendar: calendar),
                [first.addingTimeInterval(7200), midnight, start(month, day + 2)])
            guard case .yesterday = wrapped.display(at: midnight, calendar: calendar) else {
                return XCTFail("Wrong day at DST boundary")
            }
            XCTAssertEqual(wrapped.timelineDates(from: midnight, calendar: calendar), [midnight, start(month, day + 2)])
        }
    }

    func testTimeZoneChangeClockRollbackAndLegacySnapshotFailClosed() throws {
        let first = start(1, 31)
        let saved = snapshot(first)
        var other = calendar
        other.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        XCTAssertEqual(saved.display(at: first.addingTimeInterval(7200), calendar: other), .stale)
        XCTAssertEqual(saved.display(at: first.addingTimeInterval(120), calendar: calendar), .stale)
        let old = WidgetSnapshot(day: first, locale: "en", metrics: saved.metrics)
        let legacy = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(old))
        XCTAssertEqual(legacy.validMetrics(at: first.addingTimeInterval(60), calendar: calendar), saved.metrics)
        XCTAssertEqual(legacy.display(at: start(2, 1), calendar: calendar), .stale)
    }

    func testPrivacyOverridesAgeAndRedactsSharedFile() throws {
        let first = start(1, 31)
        var locked = snapshot(first)
        locked.protected = true
        let hidden = WidgetSnapshot(day: first, locale: "en", metrics: nil)
        for date in [first, start(2, 1), start(2, 2)] {
            XCTAssertEqual(locked.display(at: date, calendar: calendar), .protected)
            XCTAssertEqual(hidden.display(at: date, calendar: calendar), .hidden)
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertTrue(try locked.publish(to: url))
        let data = try Data(contentsOf: url)
        XCTAssertNil(try JSONDecoder().decode(WidgetSnapshot.self, from: data).metrics)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("Music"))
    }
}
