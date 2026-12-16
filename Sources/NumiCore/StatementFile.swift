import Foundation

public enum StatementFileError: Error, Equatable {
    case empty, encoding, unreadable, unsupportedFormat
}

extension CSVImportDocument {
    /// Read a stable local copy while the file provider grants access. Call off the main thread.
    public init(statementURL url: URL) throws {
        guard url.isFileURL, let format = Format(rawValue: url.pathExtension.uppercased()) else {
            throw StatementFileError.unsupportedFormat
        }
        let data = try Self.readStatement(url, format: format)
        try self.init(statementData: data, format: format)
    }

    private static func readStatement(_ url: URL, format: Format) throws -> Data {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        var coordinationError: NSError?
        var result: Result<Data, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { localURL in
            result = Result {
                if format == .xlsx, let bytes = try localURL.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                   bytes > workbookByteLimit {
                    throw WalletWorkbookError.tooLarge
                }
                return try Data(contentsOf: localURL)
            }
        }
        guard coordinationError == nil, let result else { throw StatementFileError.unreadable }
        do { return try result.get() }
        catch let error as WalletWorkbookError { throw error }
        catch { throw StatementFileError.unreadable }
    }

    init(statementData data: Data, format: Format) throws {
        guard !data.isEmpty else { throw StatementFileError.empty }
        switch format {
        case .csv:
            let text = try Self.decodeStatement(data)
            guard text.contains(where: { !$0.isWhitespace }) else { throw StatementFileError.empty }
            try self.init(csv: text)
        case .xlsx:
            do { try self.init(walletWorkbook: data) }
            catch let error as WalletHeaderError { throw error }
            catch let error as WalletWorkbookError { throw error }
            catch { throw WalletWorkbookError.damaged }
        }
        // Keep all-skipped statements reviewable, including refunds and malformed rows.
        guard !rows.isEmpty || !skipped.isEmpty else { throw StatementFileError.empty }
    }

    private static func decodeStatement(_ data: Data) throws -> String {
        let text: String?
        // An explicit byte order mark is authoritative. Never retry damaged Unicode as GB18030.
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) {
            guard data.count.isMultiple(of: 2) else { throw StatementFileError.encoding }
            text = String(data: data.dropFirst(2), encoding: data.first == 0xFF ? .utf16LittleEndian : .utf16BigEndian)
        } else if data.starts(with: [0xEF, 0xBB, 0xBF]) {
            text = String(data: data.dropFirst(3), encoding: .utf8)
        } else {
            let gb = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
            text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: gb)
        }
        guard let text, !text.utf8.contains(0), !text.hasPrefix("%PDF-"),
              !data.starts(with: [0x50, 0x4B, 0x03, 0x04]) else { throw StatementFileError.encoding }
        return text
    }
}
