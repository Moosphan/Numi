import Foundation

/// Only an offline catalog identifier or a small, normalized PNG travels with the plan.
public enum PlanLogo: Codable, Equatable, Hashable, Sendable {
    case brand(String)
    case image(Data)
}
