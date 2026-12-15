import AppIntents

struct NumiShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: RecordTransactionIntent(),
            phrases: [
                "Record with \(.applicationName)",
            ],
            shortTitle: "intent.shortTitle",
            systemImageName: "plus.circle.fill"
        )
    }
}
