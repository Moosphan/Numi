import Foundation
import ImageIO
import UniformTypeIdentifiers
import NumiCore

enum PlanLogoError: Error {
    case invalidLink, invalidImage, tooLarge, unavailable
}

enum PlanLogoImage {
    static let byteLimit = 12 * 1024 * 1024
    private static let formats: [UTType] = [.png, .jpeg, .heic, .heif, .webP, .gif, .ico, .tiff, .bmp]

    static func fromFile(_ url: URL) throws -> PlanLogo {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        return try normalize(handle.read(upToCount: byteLimit + 1) ?? Data())
    }

    static func normalize(_ data: Data) throws -> PlanLogo {
        guard data.count <= byteLimit else { throw PlanLogoError.tooLarge }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source) as String?,
              formats.contains(where: { $0.identifier == type }),
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int,
              let height = info[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0 else { throw PlanLogoError.invalidImage }
        guard width <= 16_384, height <= 16_384, width * height <= 64_000_000 else {
            throw PlanLogoError.tooLarge
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 144
        ]
        let png = NSMutableData()
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let output = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil)
        else { throw PlanLogoError.invalidImage }
        // Re-encode pixels only, without metadata such as the original file name or GPS.
        CGImageDestinationAddImage(output, image, nil)
        guard CGImageDestinationFinalize(output), png.length <= 192 * 1024 else { throw PlanLogoError.invalidImage }
        return .image(png as Data)
    }
}

enum PlanLogoLink {
    struct Response {
        let data: Data
        let url: URL
        let html: Bool
    }

    static func address(_ input: String) throws -> URL {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let text = value.contains("://") ? value : "https://" + value
        guard text.count < 4096, let url = URL(string: text), allowed(url) else {
            throw PlanLogoError.invalidLink
        }
        return url
    }

    static func allowed(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443, let host = url.host?.lowercased(),
              let suffix = host.split(separator: ".").last, host.contains("."),
              !host.hasSuffix("."), !host.contains(":"), suffix.first?.isLetter == true,
              !["localhost", "local", "internal", "lan", "home", "arpa"].contains(suffix)
        else { return false }
        return true
    }

    /// Read metadata only. No JavaScript, web view, third-party icon API, or persisted URL.
    static func candidates(in data: Data, base: URL) -> [URL] {
        let html = String(decoding: data.prefix(512 * 1024), as: UTF8.self)
        let tag = try! NSRegularExpression(pattern: #"(?i)<(?:link|meta)\s[^<>]{1,4096}>"#)
        let attribute = try! NSRegularExpression(pattern: #"(?i)\s([a-z:-]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))"#)
        var icons: [URL] = [], touch: [URL] = [], previews: [URL] = []
        for match in tag.matches(in: html, range: NSRange(html.startIndex..., in: html)).prefix(128) {
            var fields: [String: String] = [:]
            for part in attribute.matches(in: html, range: match.range) {
                guard let name = Range(part.range(at: 1), in: html),
                      let value = (2...4).compactMap({ Range(part.range(at: $0), in: html) }).first else { continue }
                fields[html[name].lowercased()] = String(html[value])
            }
            let rel = fields["rel"]?.lowercased().split(whereSeparator: \.isWhitespace) ?? []
            let isPreview = fields["property"]?.lowercased() == "og:image"
            guard let path = fields[isPreview ? "content" : "href"], !path.isEmpty,
                  let url = URL(string: path.replacingOccurrences(of: "&amp;", with: "&"), relativeTo: base)?.absoluteURL,
                  allowed(url), url != base, url.pathExtension.lowercased() != "svg" else { continue }
            if rel.contains("apple-touch-icon") || rel.contains("apple-touch-icon-precomposed") { touch.append(url) }
            else if rel.contains("icon") { icons.append(url) }
            else if isPreview { previews.append(url) }
        }
        var seen: Set<URL> = [base]
        let fallback = URL(string: "/favicon.ico", relativeTo: base)!.absoluteURL
        return (touch.prefix(2) + icons.prefix(2) + [fallback] + previews.prefix(1)).filter { seen.insert($0).inserted }
    }

    static func load(_ input: String, fetch: (URL) async throws -> Response = download) async throws -> PlanLogo {
        try Task.checkCancellation()
        let first = try await fetch(address(input))
        try Task.checkCancellation()
        if !first.html { return try PlanLogoImage.normalize(first.data) }
        for url in candidates(in: first.data, base: first.url) {
            try Task.checkCancellation()
            if let response = try? await fetch(url), !response.html,
               let image = try? PlanLogoImage.normalize(response.data) {
                try Task.checkCancellation()
                return image
            }
        }
        try Task.checkCancellation()
        throw PlanLogoError.unavailable
    }

    private static func download(_ url: URL) async throws -> Response {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 12
        let session = URLSession(configuration: config, delegate: LogoRedirects(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let final = http.url, allowed(final) else { throw PlanLogoError.unavailable }
        let html = ["text/html", "application/xhtml+xml"].contains(http.mimeType ?? "")
        let limit = html ? 512 * 1024 : 4 * 1024 * 1024
        if !html && http.expectedContentLength > limit { throw PlanLogoError.tooLarge }
        var data = Data()
        let headEnd = Data("</head>".utf8)
        for try await byte in bytes {
            if data.count == limit {
                if html { break }
                throw PlanLogoError.tooLarge
            }
            data.append(byte)
            if html && data.count.isMultiple(of: 4096) && data.suffix(4103).range(of: headEnd) != nil { break }
        }
        return Response(data: data, url: final, html: html)
    }
}

private final class LogoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(request.url.map(PlanLogoLink.allowed) == true ? request : nil)
    }
}
