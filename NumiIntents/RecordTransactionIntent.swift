import Foundation
import AppIntents
import NumiCore
import NumiPersistence

struct RecordTransactionIntent: AppIntent {
    static var title: LocalizedStringResource = "intent.record.title"
    static var description = IntentDescription("intent.record.description")
    static var openAppWhenRun: Bool = false

    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }

    @Parameter(title: "intent.param.content")
    var text: String

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let locked = { UserDefaults.standard.bool(forKey: "app.privacy.lockEnabled") }
        guard !locked() else {
            let message = NumiLocalized.string("shortcut.locked")
            return .result(dialog: IntentDialog("\(message)"))
        }
        let service = RootShellView.shortcutService()
        guard service.isAvailable else {
            let message = NumiLocalized.string("error.transaction.initialization.failed")
            return .result(dialog: IntentDialog("\(message)"))
        }
        let categories = service.availableCategoryNames()

        switch SiriQuickRecordReadinessPolicy.state(
            hasCategories: !categories.isEmpty,
            storageMode: service.storageMode
        ) {
        case .ready:
            break
        case .setUpCategories:
            return .result(dialog: IntentDialog(LocalizedStringResource("intent.error.no.categories")))
        case .waitForCloudData:
            return .result(dialog: IntentDialog(LocalizedStringResource("intent.error.icloud.preparing")))
        }

        let message = try await service.recordShortcut(
            text, external: Config.transactionParser, locked: locked,
            hideAmounts: { UserDefaults.standard.bool(forKey: "app.privacy.hideAmounts") }
        ) { prompt in
            try await requestConfirmation(result: .result(dialog: IntentDialog("\(prompt)")))
        }
        return .result(dialog: IntentDialog("\(message)"))
    }
}
