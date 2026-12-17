import Foundation
import ImageIO
import UniformTypeIdentifiers
import NumiCore

enum ProofImporter {
    private static let inputLimit = 20 * 1_048_576

    static func file(_ url: URL, slots: Int) async throws -> [Data] {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        return try await pages(file.read(upToCount: inputLimit + 1) ?? Data(), slots: slots)
    }

    static func pages(_ data: Data, slots: Int) async throws -> [Data] {
        guard data.count <= inputLimit, (1...RecordProof.maxPages).contains(slots) else {
            throw RecordProof.Failure.invalid
        }
        if data.starts(with: "%PDF-".utf8) {
            guard let provider = CGDataProvider(data: data as CFData), let pdf = CGPDFDocument(provider),
                  !pdf.isEncrypted, (1...slots).contains(pdf.numberOfPages) else { throw RecordProof.Failure.invalid }
            return try (1...pdf.numberOfPages).map { index in
                try Task.checkCancellation()
                guard let page = pdf.page(at: index) else { throw RecordProof.Failure.invalid }
                let box = page.getBoxRect(.cropBox)
                let rotated = page.rotationAngle % 180 != 0
                let scale = CGFloat(RecordProof.maxSide) / max(box.width, box.height)
                return try encode(width: (rotated ? box.height : box.width) * scale,
                                  height: (rotated ? box.width : box.height) * scale) { context, rect in
                    context.concatenate(page.getDrawingTransform(.cropBox, rect: rect, rotate: 0, preserveAspectRatio: true))
                    context.drawPDFPage(page)
                }
            }
        }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source) as String?, UTType(type)?.conforms(to: .image) == true,
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int, (1...16384).contains(w),
              let h = props[kCGImagePropertyPixelHeight] as? Int, (1...16384).contains(h),
              w * h <= 64_000_000 else { throw RecordProof.Failure.invalid }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: RecordProof.maxSide]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw RecordProof.Failure.invalid }
        return [try encode(width: CGFloat(image.width), height: CGFloat(image.height)) { $0.draw(image, in: $1) }]
    }

    // A fresh canvas flattens transparency and discards source metadata, paths and PDF actions.
    private static func encode(width: CGFloat, height: CGFloat, draw: (CGContext, CGRect) -> Void) throws -> Data {
        guard (1...CGFloat(RecordProof.maxSide)).contains(width.rounded()),
              (1...CGFloat(RecordProof.maxSide)).contains(height.rounded()),
              let canvas = CGContext(data: nil, width: Int(width.rounded()), height: Int(height.rounded()),
                                     bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw RecordProof.Failure.invalid }
        let rect = CGRect(x: 0, y: 0, width: canvas.width, height: canvas.height)
        canvas.setFillColor(gray: 1, alpha: 1)
        canvas.fill(rect)
        draw(canvas, rect)
        guard let image = canvas.makeImage() else { throw RecordProof.Failure.invalid }
        for quality in [0.84, 0.62, 0.42] {
            let bytes = NSMutableData()
            guard let target = CGImageDestinationCreateWithData(bytes, UTType.jpeg.identifier as CFString, 1, nil)
            else { throw RecordProof.Failure.invalid }
            CGImageDestinationAddImage(target, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            if CGImageDestinationFinalize(target), bytes.length <= RecordProof.maxBytes { return bytes as Data }
        }
        throw RecordProof.Failure.invalid
    }
}
