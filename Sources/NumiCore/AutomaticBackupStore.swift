import Foundation

/// Only files created in the automatic backup directory participate in rotation.
public struct AutomaticBackupStore: Sendable {
    public struct Copy: Identifiable, Equatable, Sendable {
        public var id: URL { url }
        public let url: URL
        public let date: Date

        fileprivate init?(_ url: URL) {
            let parts = url.deletingPathExtension().lastPathComponent.split(separator: "_", omittingEmptySubsequences: false)
            guard url.pathExtension == "numibackup", parts.count == 3, parts[0] == "NumiAuto",
                  let milliseconds = Int64(parts[1]), milliseconds > 0,
                  UUID(uuidString: String(parts[2])) != nil else { return nil }
            self.url = url
            date = Date(timeIntervalSince1970: Double(milliseconds) / 1000)
        }
    }

    private let directory: URL
    public init(directory: URL) {
        self.directory = directory
    }

    public func copies() throws -> [Copy] {
        let manager = FileManager.default
        guard manager.fileExists(atPath: directory.path) else { return [] }
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey]
        return try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys))
            .compactMap { url -> Copy? in
                guard let copy = Copy(url) else { return nil }
                let metadata = try url.resourceValues(forKeys: keys)
                return metadata.isRegularFile == true && metadata.isSymbolicLink != true ? copy : nil
            }
            .sorted { $0.date > $1.date }
    }

    public static func isDue(days: Int, latest: Date?, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard [7, 14, 30].contains(days) else { return false }
        guard let latest else { return true }
        guard let next = calendar.date(byAdding: .day, value: days, to: latest) else { return false }
        return now >= next
    }

    public func create(_ snapshot: BookkeepingSnapshot, password: String, now: Date = Date()) throws -> [Copy] {
        try snapshot.validateForRestore()
        var folder = directory
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try folder.setResourceValues(flags)
        let previous = try copies()
        let milliseconds = Int64(now.timeIntervalSince1970 * 1000)
        let url = folder.appendingPathComponent("NumiAuto_\(milliseconds)_\(UUID().uuidString).numibackup")
        do {
            try BackupService.shared.protect(snapshot, password: password, at: url)
            guard case .success(let restored) = BackupService.shared.restoreBackup(from: url, password: password),
                  restored == snapshot else { throw BackupError.decryptionFailed }
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
        // Keep the new, verified file even if the device clock has moved backwards.
        for old in previous.dropFirst(2) { try remove(old) }
        return try copies()
    }

    public func remove(_ copy: Copy) throws {
        guard copy.url.deletingLastPathComponent().standardizedFileURL.path == directory.standardizedFileURL.path
        else { throw CocoaError(.fileWriteNoPermission) }
        try FileManager.default.removeItem(at: copy.url)
    }
}
