import AppIntents
import NumiCore
import NumiPersistence
import UniformTypeIdentifiers

extension Notification.Name {
    static let numiReceiptReady = Notification.Name("numi.receiptReady")
}

/// Accept the image provided by a Shortcut. Never read the last photo or capture the screen implicitly.
struct ReadReceiptIntent: AppIntent {
    static var title: LocalizedStringResource = "scan.action"
    static var openAppWhenRun = true
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    @Parameter(title: "scan.image", supportedTypeIdentifiers: ["public.image"])
    var image: IntentFile

    private enum ScanError: Error, CustomLocalizedStringResourceConvertible {
        case unreadable, storage

        var localizedStringResource: LocalizedStringResource {
            switch self {
            case .unreadable: "scan.shortcut.retry"
            case .storage: "scan.shortcut.storage"
            }
        }
    }

    func perform() async throws -> some IntentResult {
        let capture: ReceiptCapture
        do {
            capture = try await ReceiptReader.scan(image.data)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw ScanError.unreadable
        }
        try Task.checkCancellation()
        do {
            try ReceiptInbox.enqueue(capture)
        } catch {
            throw ScanError.storage
        }
        await MainActor.run { NotificationCenter.default.post(name: .numiReceiptReady, object: nil) }
        return .result()
    }
}

/// A separate action preserves the original open-and-review behavior for existing shortcuts.
struct BookPaymentIntent: AppIntent {
    static var title: LocalizedStringResource = "receiptAction.title"
    static var description = IntentDescription("receiptAction.description")
    static var openAppWhenRun = false
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }

    @Parameter(title: "scan.image", supportedTypeIdentifiers: ["public.image"])
    var image: IntentFile

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let message: String
        do {
            let service = try RootShellView.receiptShortcut()
            let session = try service.session()
            let scan = try await ReceiptReader.shortcut(image.data)
            let outcome = try await service.process(scan, session: session) { row, account, category in
                let hidden = UserDefaults.standard.bool(forKey: "app.privacy.hideAmounts")
                let details = [session.ledger.localizedDisplayName, row.note, category.localizedDisplayName,
                               account.localizedDisplayName, hidden ? nil : row.amount.formatted()]
                    .compactMap { $0 }.joined(separator: " · ")
                let prompt = NumiLocalized.string("shortcut.confirm", details)
                try await requestConfirmation(result: .result(dialog: IntentDialog("\(prompt)")))
            }
            NotificationCenter.default.post(name: .receiptActivityChanged, object: nil)
            switch outcome {
            case .saved: message = NumiLocalized.string("receiptAction.saved")
            case .pending: message = NumiLocalized.string("receiptAction.pending")
            case .replay: message = NumiLocalized.string("receiptAction.replay")
            }
        } catch ReceiptBookingService.Failure.locked {
            message = NumiLocalized.string("shortcut.locked")
        } catch ReceiptBookingService.Failure.changed {
            message = NumiLocalized.string("shortcut.changed")
        } catch is ReceiptReader.Failure {
            message = NumiLocalized.string("scan.retry")
        }
        return .result(dialog: IntentDialog("\(message)"))
    }
}
