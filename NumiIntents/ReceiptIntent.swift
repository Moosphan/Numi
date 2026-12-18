import AppIntents
import NumiCore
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
