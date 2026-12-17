import Foundation
import SwiftData
import NumiCore

@Model
final class RecurringEntity {
    @Attribute(.unique) var id: UUID
    var payload: Data

    init(_ rule: RecurringRule) throws {
        id = rule.id
        payload = try PropertyListEncoder().encode(rule)
    }

    var rule: RecurringRule? {
        guard let value = try? PropertyListDecoder().decode(RecurringRule.self, from: payload),
              value.id == id, value.valid else { return nil }
        return value
    }
}
