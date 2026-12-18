#if os(iOS)
import Foundation
import ImageIO
import Vision
import CryptoKit

public enum ReceiptReader {
    public enum Failure: Error { case image, amount, storage }

    private static func recognize(_ data: Data) async throws -> [VNRecognizedText] {
        guard data.count <= 24 * 1024 * 1024,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 2000
              ] as CFDictionary) else { throw Failure.image }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["zh-Hans", "en-US", "zh-Hant", "ja-JP"]
        request.usesLanguageCorrection = false
        try Task.checkCancellation()
        try VNImageRequestHandler(cgImage: image).perform([request])
        try Task.checkCancellation()
        return (request.results ?? []).compactMap { $0.topCandidates(1).first }
    }

    public static func shortcut(_ data: Data) async throws -> ReceiptScan {
        let results = try await recognize(data)
        return ReceiptScan(lines: results.map(\.string), confident: results.allSatisfy { $0.confidence >= 0.9 },
                           fingerprint: Data(SHA256.hash(data: data)))
    }

    public static func scan(_ data: Data) async throws -> ReceiptCapture {
        let lines = try await recognize(data).map(\.string)
        guard let capture = ReceiptCapture(lines: lines) else { throw Failure.amount }
        return capture
    }
}

public enum ReceiptInbox {
    private static var folder: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.numi.shared")?
            .appendingPathComponent("ReceiptDrafts", isDirectory: true)
    }

    public static func enqueue(_ capture: ReceiptCapture) throws {
        guard var folder else { throw ReceiptReader.Failure.storage }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        try JSONEncoder().encode(capture).write(to: folder.appendingPathComponent(capture.id.uuidString),
                                               options: [.atomic, .completeFileProtection])
    }

    public static func pending() -> ReceiptCapture? {
        guard let folder, let files = try? FileManager.default.contentsOfDirectory(at: folder,
            includingPropertiesForKeys: [.creationDateKey], options: [.skipsHiddenFiles]) else { return nil }
        var oldest: (Date, ReceiptCapture)?
        for file in files {
            guard let id = UUID(uuidString: file.lastPathComponent),
                  let created = try? file.resourceValues(forKeys: [.creationDateKey]).creationDate else { continue }
            guard created.timeIntervalSinceNow > -86400 else {
                try? FileManager.default.removeItem(at: file)
                continue
            }
            guard created < (oldest?.0 ?? .distantFuture), let data = try? Data(contentsOf: file),
                  let item = try? JSONDecoder().decode(ReceiptCapture.self, from: data), item.id == id else { continue }
            oldest = (created, item)
        }
        return oldest?.1
    }

    public static func remove(_ capture: ReceiptCapture) {
        guard let folder else { return }
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(capture.id.uuidString))
    }
}
#endif
