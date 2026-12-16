import XCTest
import ImageIO
import NumiCore
@testable import NumiAppUI

final class PlanLogoLoaderTests: XCTestCase {
    private func fixture() throws -> URL { try XCTUnwrap(PlanLogoCatalog.byID["spotify"]?.url) }

    func testFileBecomesBoundedPNG() throws {
        guard case .image(let data) = try PlanLogoImage.fromFile(fixture()) else { return XCTFail() }
        XCTAssertLessThanOrEqual(data.count, 192 * 1024)
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        XCTAssertEqual(CGImageSourceGetType(source) as String?, "public.png")
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        XCTAssertLessThanOrEqual(max(image.width, image.height), 144)
        XCTAssertThrowsError(try PlanLogoImage.normalize(Data("<svg/>".utf8)))
        XCTAssertThrowsError(try PlanLogoImage.normalize(Data(count: PlanLogoImage.byteLimit + 1))) {
            XCTAssertEqual($0 as? PlanLogoError, .tooLarge)
        }
    }

    func testAddresses() throws {
        XCTAssertEqual(try PlanLogoLink.address(" example.com/a \n").absoluteString, "https://example.com/a")
        for address in ["", "http://example.com", "file:///tmp/x", "https://user@host.com",
                        "https://host.com:8080", "localhost", "printer.local", "127.0.0.1", "[::1]", "0x7f.0x1"] {
            XCTAssertThrowsError(try PlanLogoLink.address(address), address)
        }
    }

    func testWebsitePrioritiesAndRelativeLinks() throws {
        let html = """
        <LINK href='../logo.png?a=1&amp;b=2' rel="shortcut icon">
        <link rel=icon href="http://bad.com/icon"><link rel=icon href="/vector.svg">
        <link rel='apple-touch-icon' href='//cdn.example.org/touch.png'>
        <link rel=icon href='../logo.png?a=1&amp;b=2'>
        <meta property="og:image" content="cover.png">
        """
        let urls = PlanLogoLink.candidates(in: Data(html.utf8), base: try PlanLogoLink.address("example.org/a/b"))
        XCTAssertEqual(urls.map(\.absoluteString), [
            "https://cdn.example.org/touch.png", "https://example.org/logo.png?a=1&b=2",
            "https://example.org/favicon.ico", "https://example.org/a/cover.png"
        ])
    }

    func testDirectAndFallback() async throws {
        let data = try Data(contentsOf: fixture())
        let direct = try await PlanLogoLink.load("example.com/icon.png") { .init(data: data, url: $0, html: false) }
        var paths: [String] = []
        let fallback = try await PlanLogoLink.load("example.com/page") { url in
            paths.append(url.path)
            switch url.path {
            case "/page": return .init(data: Data("<link rel=icon href='/missing'>".utf8), url: url, html: true)
            case "/favicon.ico": return .init(data: data, url: url, html: false)
            default: throw PlanLogoError.unavailable
            }
        }
        XCTAssertEqual(paths, ["/page", "/missing", "/favicon.ico"])
        XCTAssertEqual(direct, fallback)
        XCTAssertEqual(direct, try PlanLogoImage.normalize(data))
    }

    func testFailureAndCancellationStopLookup() async {
        do {
            _ = try await PlanLogoLink.load("example.com") { .init(data: Data(), url: $0, html: true) }
            XCTFail()
        } catch { XCTAssertEqual(error as? PlanLogoError, .unavailable) }
        let task = Task {
            try await PlanLogoLink.load("example.com") { url in
                withUnsafeCurrentTask { $0?.cancel() }
                return .init(data: Data(), url: url, html: true)
            }
        }
        do { _ = try await task.value; XCTFail() } catch { XCTAssertTrue(error is CancellationError) }
    }
}
