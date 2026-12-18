import XCTest
import NumiCore
@testable import NumiAppUI

final class RoomMotionTests: XCTestCase {
    func testReducedMotionHasNoIdleHeartAndOnlyStaticTouchFeedback() {
        for mood in GrowthMood.allCases {
            let idle = RoomMotion(mood: mood, time: 0, touchAge: nil, reduced: true)
            XCTAssertEqual(idle.heart, 1)
            XCTAssertEqual(idle, RoomMotion(mood: mood, time: 1.23, touchAge: nil, reduced: true))
            let greeting = RoomMotion(mood: mood, time: 10, touchAge: 0, reduced: true)
            XCTAssertLessThan(greeting.heart, 1)
            XCTAssertEqual(greeting, RoomMotion(mood: mood, time: 12, touchAge: 2, reduced: true))
            XCTAssertEqual(greeting.greeting, 0)
            XCTAssertEqual(greeting.breath, 0)
        }
    }

    func testOnlyVisibleForegroundRoomsAnimate() {
        XCTAssertTrue(RoomMotion.runs(active: true, visible: true, covered: false, reduced: false))
        XCTAssertFalse(RoomMotion.runs(active: false, visible: true, covered: false, reduced: false))
        XCTAssertFalse(RoomMotion.runs(active: true, visible: false, covered: false, reduced: false))
        XCTAssertFalse(RoomMotion.runs(active: true, visible: true, covered: true, reduced: false))
        XCTAssertFalse(RoomMotion.runs(active: true, visible: true, covered: false, reduced: true))
    }

    func testNaturalRhythmsAndSleep() {
        let times = stride(from: 0.0, to: 8, by: 1.0 / 24)
        let writing = times.map { RoomMotion(mood: .writing, time: $0, touchAge: nil, reduced: false) }
        XCTAssertTrue(writing.contains { $0.eyes == 0 })
        XCTAssertTrue(writing.contains { $0.eyes == 1 })
        XCTAssertTrue(writing.contains { $0.scribble > 0.7 })
        XCTAssertTrue(writing.contains { $0.scribble < -0.7 })
        XCTAssertTrue(writing.contains { $0.hop > 6 })
        let sleeping = times.map { RoomMotion(mood: .rest, time: $0, touchAge: nil, reduced: false) }
        XCTAssertTrue(sleeping.allSatisfy { $0.hop == 0 && $0.eyes == 0 })
        XCTAssertTrue(sleeping.contains { $0.dream > 0.8 })
        XCTAssertTrue(sleeping.contains { $0.breath > 2 })
        XCTAssertTrue(sleeping.contains { $0.breath < -2 })
    }

    func testGreetingSettlesBackIntoLivePose() {
        for mood in GrowthMood.allCases {
            let time = 813_275_564.78
            let baseline = RoomMotion(mood: mood, time: time, touchAge: nil, reduced: false)
            let greeting = RoomMotion(mood: mood, time: time, touchAge: 0.25, reduced: false)
            XCTAssertGreaterThan(greeting.greeting, 0.9)
            XCTAssertGreaterThan(greeting.ears, baseline.ears)
            XCTAssertLessThan(greeting.heart, 1)
            XCTAssertEqual(RoomMotion(mood: mood, time: time, touchAge: 2, reduced: false), baseline)
        }
    }
}
