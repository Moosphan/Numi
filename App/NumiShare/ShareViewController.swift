import UIKit
import UniformTypeIdentifiers
import NumiCore

final class ShareViewController: UIViewController {
    private let status = UILabel()
    private let done = UIButton(type: .system)
    private var work: Task<Void, Never>?

    override func viewDidLoad() {
        super.viewDidLoad()
        status.numberOfLines = 0
        status.textAlignment = .center
        status.font = .preferredFont(forTextStyle: .headline)
        status.text = NumiLocalized.string("scan.sharing")
        done.setTitle(NumiLocalized.string("scan.finish"), for: .normal)
        done.addTarget(self, action: #selector(finish), for: .touchUpInside)
        done.isHidden = true
        let panel = UIStackView(arrangedSubviews: [status, done])
        panel.axis = .vertical
        panel.spacing = 12
        panel.backgroundColor = .secondarySystemBackground
        panel.layer.cornerRadius = 22
        panel.layoutMargins = UIEdgeInsets(top: 24, left: 20, bottom: 18, right: 20)
        panel.isLayoutMarginsRelativeArrangement = true
        panel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(panel)
        NSLayoutConstraint.activate([
            panel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            panel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            panel.widthAnchor.constraint(equalTo: view.safeAreaLayoutGuide.widthAnchor, multiplier: 0.84),
            done.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
        work = Task {
            do {
                guard let item = extensionContext?.inputItems.first as? NSExtensionItem,
                      let provider = item.attachments?.first, provider.hasItemConformingToTypeIdentifier(UTType.image.identifier)
                else { throw ReceiptReader.Failure.image }
                let data: Data = try await withCheckedThrowingContinuation { continuation in
                    provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, error in
                        if let data { continuation.resume(returning: data) }
                        else { continuation.resume(throwing: error ?? ReceiptReader.Failure.image) }
                    }
                }
                let receipt = try await ReceiptReader.scan(data)
                try Task.checkCancellation()
                try ReceiptInbox.enqueue(receipt)
                status.text = NumiLocalized.string("scan.shared")
            } catch { status.text = NumiLocalized.string("scan.unreadable") }
            done.isHidden = false
        }
    }

    @objc private func finish() { extensionContext?.completeRequest(returningItems: nil) }
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        work?.cancel()
    }
}
