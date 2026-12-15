import Foundation

public struct BalanceCheck: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let date: Date
    public let before: Money
    public let after: Money
    public let reason: String

    public init(before: Money, after: Money, reason: String, date: Date = Date()) {
        self.id = UUID()
        self.date = date
        self.before = before
        self.after = after
        self.reason = reason
    }
}
