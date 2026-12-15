import XCTest
import NumiCore
@testable import NumiAppUI

final class ReminderNavigationTests: XCTestCase {
    func testBackupActionsAreLocalized() {
        NumiAppUILocalization.registerBundle()
        for language in ["zh-Hans", "zh-Hant", "en", "ja"] {
            for key in ["backup.route.pending", "backup.route.open"] {
                XCTAssertNotEqual(NumiLocalized.lookup(key, locale: Locale(identifier: language)), key)
            }
        }
    }

    func testOnlyExactLocalReminderIdentifiersAreAccepted() {
        let id = UUID()
        XCTAssertEqual(ReminderDestination("backup-reminder"), .backup)
        XCTAssertEqual(ReminderDestination("subscription-reminder-" + id.uuidString), .plan(.subscription(id)))
        XCTAssertEqual(ReminderDestination("installment-reminder-" + id.uuidString), .plan(.installment(id)))
        for invalid in ["", "Backup-reminder", "backup-reminder ", "backup-reminder-" + id.uuidString,
                        "subscription-reminder", "numi://backup", "backup-reminder\n"] {
            XCTAssertNil(ReminderDestination(invalid))
        }
        XCTAssertNil(PlanReminderID(ReminderDestination.backupIdentifier))
    }

    func testLaunchWaitsForActiveAndUnshieldedThenConsumesOnce() {
        var route = ReminderNavigation(.backup, busy: false)
        XCTAssertNil(route.takeIfReady(active: false, shielded: false, busy: false))
        XCTAssertNil(route.takeIfReady(active: true, shielded: true, busy: false))
        XCTAssertEqual(route.takeIfReady(active: true, shielded: false, busy: false), .backup)
        XCTAssertNil(route.takeIfReady(active: true, shielded: false, busy: false))
    }

    func testEditingNeedsExplicitResumeOrDismissalEvenAfterBecomingActive() {
        var route = ReminderNavigation(.backup, busy: true)
        XCTAssertEqual(route, .deferred(.backup))
        XCTAssertNil(route.takeIfReady(active: true, shielded: false, busy: false))
        route = .idle
        XCTAssertNil(route.takeIfReady(active: true, shielded: false, busy: false))
    }

    func testLatestTapSupersedesWaitingPlanAndRechecksPresentationAfterUnlock() {
        let plan = ReminderDestination.plan(.installment(UUID()))
        var route = ReminderNavigation(plan, busy: false)
        XCTAssertNil(route.takeIfReady(active: true, shielded: true, busy: false))
        route = ReminderNavigation(.backup, busy: false)
        XCTAssertNil(route.takeIfReady(active: true, shielded: false, busy: true))
        XCTAssertEqual(route, .deferred(.backup))
        route = ReminderNavigation(.backup, busy: false)
        XCTAssertEqual(route.takeIfReady(active: true, shielded: false, busy: false), .backup)
        XCTAssertEqual(route, .idle)
    }
}
