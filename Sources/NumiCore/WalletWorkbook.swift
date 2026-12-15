import Foundation
import ZIPFoundation

public enum WalletWorkbookError: Error {
    case unsupported, tooLarge, ambiguous, damaged
}

/// Read only wallet exports. Never unpack archive paths to disk or evaluate Excel formulas.
extension CSVImportDocument {
    public init(walletWorkbook data: Data) throws {
        guard data.count <= 20 * 1024 * 1024 else { throw WalletWorkbookError.tooLarge }
        let archive = try Archive(data: data, accessMode: .read)
        var remaining = 48 * 1024 * 1024
        var paths = Set<String>()
        for entry in archive {
            guard paths.count < 1024 else { throw WalletWorkbookError.tooLarge }
            guard paths.insert(entry.path).inserted else { throw WalletWorkbookError.damaged }
        }
        func read(_ path: String, using reader: WalletXML) throws {
            guard let entry = archive[path], entry.type == .file else { throw WalletWorkbookError.damaged }
            guard entry.uncompressedSize <= remaining else { throw WalletWorkbookError.tooLarge }
            var xml = Data()
            let crc = try archive.extract(entry) { chunk in
                guard chunk.count <= remaining else { throw WalletWorkbookError.tooLarge }
                remaining -= chunk.count
                xml.append(chunk)
            }
            guard crc == entry.checksum, xml.count == entry.uncompressedSize,
                  !xml.contains(0), xml.range(of: Data("<!DOCTYPE".utf8)) == nil else {
                throw WalletWorkbookError.damaged
            }
            let parser = XMLParser(data: xml)
            parser.shouldProcessNamespaces = true
            parser.shouldResolveExternalEntities = false
            parser.delegate = reader
            guard parser.parse(), parser.parserError == nil else { throw WalletWorkbookError.damaged }
        }

        let metadata = WalletXML()
        try read("xl/workbook.xml", using: metadata)
        if paths.contains("xl/sharedStrings.xml") { try read("xl/sharedStrings.xml", using: metadata) }
        var match: WalletCSV?
        for path in paths.sorted() where path.hasPrefix("xl/worksheets/sheet") && path.hasSuffix(".xml") {
            let sheet = WalletXML()
            sheet.strings = metadata.strings
            sheet.date1904 = metadata.date1904
            try read(path, using: sheet)
            guard let wallet = WalletCSV(sheet.rows) else { continue }
            guard match == nil else { throw WalletWorkbookError.ambiguous }
            match = wallet
        }
        guard let match else { throw WalletWorkbookError.unsupported }
        self.init(wallet: match)
    }
}

private final class WalletXML: NSObject, XMLParserDelegate {
    var strings: [String] = []
    var rows: [(lineNumber: Int, values: [String])] = []
    var date1904 = false
    private var row: [String] = []
    private var line = 0
    private var column = 0
    private var dateColumn: Int?
    private var orderColumn: Int?
    private var type = ""
    private var text = ""
    private var reading = false
    private var formula = false
    private var cellCount = 0
    private let formatter: DateFormatter = {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(secondsFromGMT: 0)
        format.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return format
    }()

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes attr: [String: String]) {
        switch name {
        case "workbookPr": date1904 = ["1", "true"].contains(attr["date1904"] ?? "")
        case "si": text = ""
        case "row":
            row = []
            let next = attr["r"].flatMap(Int.init) ?? line + 1
            guard next > line, next <= 1_048_576, rows.count < 50_000 else { return parser.abortParsing() }
            line = next
        case "c":
            cellCount += 1
            guard cellCount <= 600_000 else { return parser.abortParsing() }
            text = ""
            type = attr["t"] ?? "n"
            formula = false
            column = row.count
            if let ref = attr["r"] {
                let letters = ref.utf8.prefix { (65...90).contains($0) }
                guard (1...2).contains(letters.count) else { return parser.abortParsing() }
                column = letters.reduce(0) { $0 * 26 + Int($1) - 64 } - 1
            }
            guard column >= row.count, column < 64 else { return parser.abortParsing() }
        case "f": formula = true
        case "t", "v": reading = true
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard reading else { return }
        text += string
        if text.utf8.count > 32_768 { parser.abortParsing() }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        switch name {
        case "v", "t": reading = false
        case "si":
            guard strings.count < 500_000 else { return parser.abortParsing() }
            strings.append(text)
        case "c":
            guard column >= row.count, column < 64 else { return parser.abortParsing() }
            if formula || type == "e" {
                text = ""
            } else if type == "s" {
                guard let index = Int(text), strings.indices.contains(index) else { return parser.abortParsing() }
                text = strings[index]
            } else if type == "n" {
                if column == dateColumn, let serial = Double(text), (1...200_000).contains(serial) {
                    // Excel serials represent local wall time. WalletCSV subsequently assigns Asia/Shanghai.
                    let seconds = ((serial - (date1904 ? 24107 : 25569)) * 86400).rounded()
                    text = formatter.string(from: Date(timeIntervalSince1970: seconds))
                } else if column == orderColumn && (text.count > 15 || !text.allSatisfy(\.isNumber)) {
                    // Excel numeric cells lose precision after 15 digits. Never deduplicate with a rounded ID.
                    text = ""
                }
            }
            row.append(contentsOf: repeatElement("", count: column - row.count))
            row.append(text)
        case "row":
            guard !row.allSatisfy(\.isEmpty) else { return }
            if dateColumn == nil {
                let headers = row.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                if let order = headers.firstIndex(where: { ["交易单号", "交易订单号"].contains($0) }),
                   let time = headers.firstIndex(of: "交易时间") {
                    dateColumn = time
                    orderColumn = order
                }
            }
            rows.append((line, row))
        default: break
        }
    }
}
