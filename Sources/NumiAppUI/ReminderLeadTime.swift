import Foundation

public enum ReminderLeadTime {
    public static let supportedDays = [0, 1, 3, 7]

    public static func displayLocalizationKey(for days: Int) -> String {
        switch days {
        case 0: "setting.reminder.days.onDate"
        case 1: "setting.reminder.days.one"
        default: "setting.reminder.days.value"
        }
    }
}
