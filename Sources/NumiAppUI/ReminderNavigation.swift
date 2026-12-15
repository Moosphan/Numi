/// Only the app's known local notifications can select a destination.
public enum ReminderDestination: Equatable, Sendable {
    case plan(PlanReminderID)
    case backup

    static let backupIdentifier = "backup-reminder"

    public init?(_ identifier: String) {
        if identifier == Self.backupIdentifier { self = .backup }
        else if let plan = PlanReminderID(identifier) { self = .plan(plan) }
        else { return nil }
    }
}

/// Keep only the latest tap. Once deferred, a tap requires an explicit user action.
public enum ReminderNavigation: Equatable, Sendable {
    case idle
    case waiting(ReminderDestination)
    case deferred(ReminderDestination)

    public init(_ destination: ReminderDestination, busy: Bool) {
        self = busy ? .deferred(destination) : .waiting(destination)
    }

    public mutating func takeIfReady(active: Bool, shielded: Bool, busy: Bool) -> ReminderDestination? {
        guard case .waiting(let destination) = self, active, !shielded else { return nil }
        if busy {
            self = .deferred(destination)
            return nil
        }
        self = .idle
        return destination
    }
}
