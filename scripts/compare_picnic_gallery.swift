import Foundation
import CoreGraphics
import ImageIO

// Run on macOS with two exports from check_picnic_gallery.py on the same device.
struct Capture {
    let width: Int
    let height: Int
    let bytes: [UInt8]

    init(_ url: URL) throws {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [NSURLErrorKey: url])
        }
        width = image.width
        height = image.height
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue |
                                          CGBitmapInfo.byteOrder32Big.rawValue),
              let pixels = context.data else { throw CocoaError(.fileReadUnknown) }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        bytes = Array(UnsafeRawBufferPointer(start: pixels, count: width * height * 4))
    }

    func changedFraction(from other: Capture) -> Double? {
        guard width == other.width, height == other.height else { return nil }
        // Ignore the status bar clock. A small colour tolerance absorbs font antialiasing.
        let first = (height * 6 / 100) * width
        var changed = 0
        for pixel in first..<(width * height) {
            let i = pixel * 4
            for channel in i..<(i + 3) where abs(Int(bytes[channel]) - Int(other.bytes[channel])) > 18 {
                changed += 1
                break
            }
        }
        return Double(changed) / Double(width * height - first)
    }
}

guard CommandLine.arguments.count == 3 else {
    print("Usage: compare_picnic_gallery BASELINE CURRENT")
    exit(2)
}
let baseline = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let current = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
guard baseline.resolvingSymlinksInPath() != current.resolvingSymlinksInPath() else {
    print("Expected independent screenshot directories")
    exit(2)
}
var flagged = 0
var checked = 0
for theme in ["default", "brandWarm", "ocean", "iris"] {
    for mode in ["light", "dark"] {
        for screen in ["transactions", "insights", "plans", "settings", "categories", "editor"] {
            let name = "palette-\(theme)-\(mode)-\(screen).png"
            do {
                let original = try Capture(baseline.appendingPathComponent(name))
                let candidate = try Capture(current.appendingPathComponent(name))
                guard let fraction = candidate.changedFraction(from: original) else {
                    print("Dimensions differ: \(name)")
                    flagged += 1
                    continue
                }
                checked += 1
                if fraction > 0.005 {
                    print(String(format: "%.2f%% changed", fraction * 100), name)
                    flagged += 1
                }
            } catch {
                print("Unable to read", name, error)
                flagged += 1
            }
        }
    }
}
print("Compared \(checked) screenshots, \(flagged) require review")
exit(flagged == 0 ? 0 : 1)
