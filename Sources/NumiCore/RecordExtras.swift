import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum RecordTags {
    private static let separators = CharacterSet(charactersIn: "#＃,，、;；").union(.newlines)

    public static func parse(_ input: String) -> [String] {
        var seen = Set<String>()
        return input.components(separatedBy: separators).compactMap {
            let value = $0.trimmingCharacters(in: .whitespacesAndNewlines)
            return !value.isEmpty && seen.insert(value.lowercased()).inserted ? value : nil
        }
    }

    public static func valid(_ tags: [String]) -> Bool {
        tags.count <= 10 && tags.allSatisfy {
            $0.count <= 20 && $0.utf8.count <= 160 && $0.rangeOfCharacter(from: .controlCharacters) == nil
        } && parse(tags.joined(separator: ",")) == tags
    }

    public static func suggestions(_ records: [Transaction]) -> [String] {
        var seen = Set<String>()
        return records.flatMap { $0.tags ?? [] }.filter { seen.insert($0.lowercased()).inserted }
    }
}

/// Only normalized JPEG pages enter the ledger. Keep bytes out of list rows and ordinary exports.
public enum RecordProof {
    public enum Failure: Error { case invalid, conflict, capacity }
    public static let maxPages = 3
    public static let maxSide = 2048
    public static let maxBytes = 1_048_576
    // Whole-ledger backups encode to JSON in memory before encryption.
    public static let storageLimit = 48 * maxBytes

    public static func validate(_ pages: [Data]) throws {
        guard pages.count <= maxPages else { throw Failure.invalid }
        for data in pages {
            guard data.count <= maxBytes, data.suffix(2) == Data([0xff, 0xd9]),
                  let source = CGImageSourceCreateWithData(data as CFData, nil),
                  CGImageSourceGetType(source) == UTType.jpeg.identifier as CFString,
                  let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let width = props[kCGImagePropertyPixelWidth] as? Int, (1...maxSide).contains(width),
                  let height = props[kCGImagePropertyPixelHeight] as? Int, (1...maxSide).contains(height),
                  CGImageSourceCreateImageAtIndex(source, 0, nil) != nil,
                  CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete else { throw Failure.invalid }
        }
    }
}

extension BookkeepingSnapshot {
    var publicExport: Self {
        var copy = self
        copy.proofs = nil
        for index in copy.transactions.indices where copy.transactions[index].proofCount != nil {
            copy.transactions[index].proofCount = nil
        }
        return copy
    }

    func validateExtras() throws {
        let ledgerIDs = Set(ledgers.map(\.id))
        var count = 0, bytes = 0
        for row in transactions {
            if let tags = row.tags, tags.isEmpty || !RecordTags.valid(tags) { throw RecordProof.Failure.invalid }
            if let pages = proofs?[row.id] {
                guard ledgerIDs.contains(row.ledgerID), !pages.isEmpty, pages.count == row.proofCount else {
                    throw RecordProof.Failure.invalid
                }
                try RecordProof.validate(pages)
                bytes += pages.reduce(0) { $0 + $1.count }
                guard bytes <= RecordProof.storageLimit else { throw RecordProof.Failure.capacity }
                count += 1
            } else if row.proofCount != nil {
                throw RecordProof.Failure.invalid
            }
        }
        guard count == (proofs?.count ?? 0) else { throw RecordProof.Failure.invalid }
    }

    func writePrivateCopy(to url: URL) throws {
        try validateExtras()
        var options: Data.WritingOptions = .atomic
        #if os(iOS)
        options.insert(.completeFileProtection)
        #endif
        try JSONEncoder().encode(self).write(to: url, options: options)
    }
}
