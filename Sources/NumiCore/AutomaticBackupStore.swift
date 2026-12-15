import Foundation

/// Only files created in the automatic backup directory participate in rotation.
public struct AutomaticBackupStore: Sendable {
    public static let intervals = [7, 14, 30]
    public static let capacity = 3

    public struct Schedule: Equatable, Sendable {
        public let latest: Date?
        public let next: Date
        public let isDue: Bool
    }

    public struct Copy: Identifiable, Equatable, Sendable {
        public var id: URL { url }
        public let url: URL
        public let date: Date

        public let byteCount: Int

        fileprivate init?(_ url: URL, byteCount: Int) {
            let parts = url.deletingPathExtension().lastPathComponent.split(separator: "_", omittingEmptySubsequences: false)
            guard url.pathExtension == "numibackup", parts.count == 3, parts[0] == "NumiAuto",
                  let milliseconds = Int64(parts[1]), milliseconds > 0,
                  UUID(uuidString: String(parts[2])) != nil else { return nil }
            self.url = url
            self.byteCount = byteCount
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
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
        return try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys))
            .compactMap { url -> Copy? in
                guard url.pathExtension == "numibackup" else { return nil }
                let metadata = try url.resourceValues(forKeys: keys)
                guard metadata.isRegularFile == true, metadata.isSymbolicLink != true,
                      let size = metadata.fileSize else { return nil }
                return Copy(url, byteCount: size)
            }
            .sorted { $0.date == $1.date ? $0.url.lastPathComponent > $1.url.lastPathComponent : $0.date > $1.date }
    }

    public static func isDue(days: Int, latest: Date?, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        schedule(days: days, latest: latest, now: now, calendar: calendar)?.isDue == true
    }

    /// A clock correction can leave future-dated files on disk. Use the most recent
    /// nonempty copy up to now, including any new copy made after the correction.
    public static func schedule(days: Int, copies: [Copy], now: Date = Date(),
                                calendar: Calendar = .current) -> Schedule? {
        let latest = copies.lazy.filter { $0.byteCount > 0 && $0.date <= now }.map(\.date).max()
        return schedule(days: days, latest: latest, now: now, calendar: calendar)
    }

    private static func schedule(days: Int, latest: Date?, now: Date, calendar: Calendar) -> Schedule? {
        guard intervals.contains(days) else { return nil }
        guard let latest, latest <= now else { return Schedule(latest: nil, next: now, isDue: true) }
        guard let next = calendar.date(byAdding: .day, value: days, to: latest) else { return nil }
        return Schedule(latest: latest, next: next, isDue: now >= next)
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
        for old in Self.retiringCopies(from: previous, now: now) { try remove(old) }
        return try copies()
    }

    /// Input is the newest-first listing returned by copies(). Show the same files in the confirmation.
    public static func retiringCopies(from previous: [Copy], now: Date = Date()) -> [Copy] {
        let regular = previous.filter { $0.date <= now && $0.byteCount > 0 }
        let other = previous.filter { $0.date > now || $0.byteCount == 0 }
        return Array((regular + other).dropFirst(capacity - 1))
    }

    public func remove(_ copy: Copy) throws {
        guard copy.url.deletingLastPathComponent().standardizedFileURL.path == directory.standardizedFileURL.path
        else { throw CocoaError(.fileWriteNoPermission) }
        try FileManager.default.removeItem(at: copy.url)
    }
}
