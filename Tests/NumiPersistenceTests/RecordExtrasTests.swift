import XCTest
import ImageIO
import UniformTypeIdentifiers
import NumiCore
import NumiPersistence

final class RecordExtrasTests: XCTestCase {
    private func jpeg() throws -> Data {
        let bytes = NSMutableData()
        let canvas = try XCTUnwrap(CGContext(data: nil, width: 100, height: 100, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let output = try XCTUnwrap(CGImageDestinationCreateWithData(bytes, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(output, try XCTUnwrap(canvas.makeImage()), nil)
        XCTAssertTrue(CGImageDestinationFinalize(output))
        return bytes as Data
    }

    @MainActor func testEvidenceBackupUndoPlainExportsAndRemoval() throws {
        let store = try SwiftDataBookkeepingStore(inMemory: true)
        try DemoDataSeeder.seed(profile: .foreignExpense, into: store, resetBeforeSeeding: false)
        let original = try XCTUnwrap(store.visibleTransactions.first)
        let balances = store.accounts
        let pages = [try jpeg(), try jpeg()]
        let tags = RecordTags.parse(" #Work，Paris、work; ＃差旅 ")
        XCTAssertEqual(tags, ["Work", "Paris", "差旅"])
        try store.saveExtras(for: original, original: [], tags: tags, pages: pages)
        let tagged = try XCTUnwrap(store.visibleTransaction(id: original.id))
        XCTAssertEqual(tagged.tags, tags)
        XCTAssertEqual(tagged.proofCount, 2)
        XCTAssertNil(QuickTemplate(record: tagged, name: "Trip").record.proofCount)
        XCTAssertEqual(try store.proofPages(for: tagged), pages)
        XCTAssertEqual(balances, store.accounts)
        XCTAssertThrowsError(try store.saveExtras(for: original, original: [], tags: [], pages: []))
        XCTAssertThrowsError(try store.saveExtras(for: tagged, original: [pages[0]], tags: [], pages: []))
        let snapshot = store.exportSnapshot()
        let plain = try NumiJSONExporter.importSnapshot(from: NumiJSONExporter.exportSnapshot(from: snapshot))
        XCTAssertNil(plain.proofs)
        XCTAssertNil(plain.transactions.first?.proofCount)
        XCTAssertEqual(plain.transactions.first?.tags, tags)
        try plain.validateForRestore()
        let service = BackupService.shared
        guard case .success(let url) = service.exportJSON(snapshot: snapshot) else { return XCTFail("JSON export") }
        defer { try? FileManager.default.removeItem(at: url) }
        let json = try service.importJSON(from: url)
        XCTAssertNil(json.proofs)
        XCTAssertNil(json.transactions.first?.proofCount)
        let csv = NumiCSVExporter.exportTransactions([tagged])
        XCTAssertFalse(csv.contains(pages[0].base64EncodedString()))
        let document = try CSVImportDocument(csv: csv)
        let preview = NumiCSVImporter.preview(document: document, mapping: CSVImportMapping(headers: document.headers),
            context: CSVImportContext(ledger: store.ledgers[0], categories: store.categories, accounts: store.accounts))
        XCTAssertEqual(preview.transactions.first?.tags, tags)
        XCTAssertNil(preview.transactions.first?.proofCount)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let archive = dir.appendingPathComponent("test.numibackup")
        try service.protect(snapshot, password: "secret", at: archive)
        XCTAssertEqual(service.restoreBackup(from: archive, password: "wrong"), .failure(.restoreBackup))
        guard case .success(let restored) = service.restoreBackup(from: archive, password: "secret") else { return XCTFail() }
        let recovery = ImportRecoveryPointService(directory: dir)
        try recovery.save(restored)
        try store.softDeleteTransaction(id: tagged.id)
        XCTAssertNil(store.exportSnapshot().proofs)
        XCTAssertThrowsError(try store.proofPages(for: tagged))
        try store.restoreTransaction(id: tagged.id)
        XCTAssertEqual(try store.proofPages(for: tagged), pages)
        try store.importSnapshot(recovery.load())
        XCTAssertEqual(try store.proofPages(for: tagged), pages)
        try store.saveExtras(for: tagged, original: pages, tags: [], pages: [])
        XCTAssertEqual(store.visibleTransactions.first, original)
        XCTAssertNil(store.exportSnapshot().proofs)
        XCTAssertEqual(try store.proofPages(for: original), [])
    }

    @MainActor func testInvalidPagesAndTagsCannotReplaceLedger() throws {
        let store = try SwiftDataBookkeepingStore(inMemory: true)
        try DemoDataSeeder.seed(profile: .foreignExpense, into: store, resetBeforeSeeding: false)
        let row = try XCTUnwrap(store.visibleTransactions.first)
        let jpeg = try jpeg()
        for tags in [["a", "A"], ["a,b"], [String(repeating: "a", count: 21)], [""], (0...10).map(String.init)] {
            XCTAssertThrowsError(try store.saveExtras(for: row, original: [], tags: tags, pages: []))
        }
        for pages in [[Data()], [jpeg.dropLast(4)], Array(repeating: jpeg, count: 4)] {
            XCTAssertThrowsError(try store.saveExtras(for: row, original: [], tags: [], pages: pages))
        }
        var invalid = store.exportSnapshot()
        invalid.proofs = [UUID(): [jpeg]]
        XCTAssertThrowsError(try store.importSnapshot(invalid))
        invalid.transactions[0].proofCount = 1
        invalid.proofs = [row.id: [Data()]]
        XCTAssertThrowsError(try store.importSnapshot(invalid))
        invalid.proofs = nil
        XCTAssertThrowsError(try store.importSnapshot(invalid))
        invalid.proofs = [row.id: [jpeg]]
        invalid.ledgers = []
        XCTAssertThrowsError(try store.importSnapshot(invalid))
        XCTAssertEqual(store.visibleTransactions.first, row)
    }
}
