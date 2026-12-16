import SwiftUI
import ImageIO
import NumiCore

struct PlanSymbolBadge: View {
    let iconName: String
    var logo: PlanLogo? = nil
    var tint = NumiColor.accentDeep
    var background = NumiColor.iconBackground
    var size: CGFloat = 36

    var body: some View {
        if let logo, let image = PlanLogoBitmap.image(for: logo) {
            Image(decorative: image, scale: 1)
                .resizable().scaledToFit()
                .clipShape(NumiPaperShape(radius: size * 0.12))
                .padding(size * 0.13)
                .frame(width: size, height: size)
                .background(NumiPaper(fill: NumiColor.pupCream, radius: size * 0.3))
        } else {
            NumiSymbol(systemName: iconName, size: size * 0.8)
                .numiIconTile(size: size, tint: tint, fill: background)
        }
    }
}

enum PlanLogoBitmap {
    private static let cache: NSCache<NSObject, CGImage> = {
        let result = NSCache<NSObject, CGImage>()
        result.totalCostLimit = 8 * 1024 * 1024
        return result
    }()

    static func image(for logo: PlanLogo) -> CGImage? {
        let key: NSObject
        switch logo {
        case .brand(let id): key = id as NSString
        case .image(let data):
            guard data.count <= 192 * 1024 else { return nil }
            key = data as NSData
        }
        if let image = cache.object(forKey: key) { return image }
        let source: CGImageSource?
        switch logo {
        case .brand(let id):
            guard let url = PlanLogoCatalog.byID[id]?.url else { return nil }
            source = CGImageSourceCreateWithURL(url as CFURL, nil)
        case .image(let data):
            source = CGImageSourceCreateWithData(data as CFData, nil)
        }
        // A restored archive may contain arbitrary image bytes.
        guard let source, CGImageSourceGetType(source) as String? == "public.png",
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, (1...144).contains(width),
              let height = properties[kCGImagePropertyPixelHeight] as? Int, (1...144).contains(height),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        cache.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }
}
