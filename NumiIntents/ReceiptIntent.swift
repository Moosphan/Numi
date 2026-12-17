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

    func perform() async throws -> some IntentResult {
        let capture = try await ReceiptReader.scan(image.data)
        try ReceiptInbox.enqueue(capture)
        await MainActor.run { NotificationCenter.default.post(name: .numiReceiptReady, object: nil) }
        return .result()
    }
}
