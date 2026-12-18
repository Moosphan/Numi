import Foundation
import AppIntents
import NumiCore
import NumiPersistence

private var shortcutsLocked: Bool {
    UserDefaults.standard.bool(forKey: "app.privacy.lockEnabled")
}

struct PinnedTemplateEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "templateIntent.item")
    static let defaultQuery = PinnedTemplateQuery()

    let id: UUID
    let title: String
    let subtitle: String
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: "\(subtitle)")
    }
}

struct PinnedTemplateQuery: EntityQuery {
    @MainActor func suggestedEntities() async throws -> [PinnedTemplateEntity] {
        guard !shortcutsLocked else { return [] }
        return RootShellView.shortcutService().templateChoices(locked: shortcutsLocked).map {
            let mode = NumiLocalized.string($0.fixed ? "templateIntent.fixed" : "templateIntent.ask")
            return PinnedTemplateEntity(id: $0.id, title: $0.name, subtitle: $0.ledger + " · " + mode)
        }
    }

    func entities(for identifiers: [UUID]) async throws -> [PinnedTemplateEntity] {
        let choices = try await suggestedEntities()
        return identifiers.compactMap { id in choices.first { $0.id == id } }
    }
}

struct RecordTemplateIntent: AppIntent {
    static var title: LocalizedStringResource = "templateIntent.title"
    static var description = IntentDescription("templateIntent.description")
    static var openAppWhenRun = false
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }

    @Parameter(title: "templateIntent.item") var template: PinnedTemplateEntity
    @Parameter(title: "templateIntent.price") var amount: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Record with \(\.$template)")
    }

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        guard !shortcutsLocked else {
            let message = NumiLocalized.string("shortcut.locked")
            return .result(dialog: IntentDialog("\(message)"))
        }
        let message = try await RootShellView.shortcutService().recordTemplate(
            id: template.id, locked: { shortcutsLocked },
            hideAmounts: { UserDefaults.standard.bool(forKey: "app.privacy.hideAmounts") },
            ask: { try await $amount.requestValue(IntentDialog(LocalizedStringResource("templateIntent.price"))) }
        ) { prompt in
            try await requestConfirmation(result: .result(dialog: IntentDialog("\(prompt)")))
        }
        return .result(dialog: IntentDialog("\(message)"))
    }
}
