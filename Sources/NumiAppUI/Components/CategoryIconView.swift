import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
import NumiCore

/// Built-in categories use the picnic drawings. Preserve other asset names and SF Symbols
/// so previously customized categories can still display their original artwork.
public struct CategoryIconView: View {
    private let iconName: String
    private let size: CGFloat
    private let iconScale: CGFloat

    /// - Parameters:
    ///   - iconName: The icon name stored in `Category.icon`. SF Symbol names contain dots; asset names contain hyphens.
    ///   - size: The total frame size (width and height) for the icon container.
    ///   - iconScale: Ratio of icon visual size to frame size. Default 0.6 for asset icons, 0.55 for SF Symbols.
    public init(iconName: String, size: CGFloat, iconScale: CGFloat? = nil) {
        self.iconName = iconName
        self.size = size
        self.iconScale = iconScale ?? 0.6
    }

    // A native menu extracts the Image and ignores SwiftUI frame and resizable modifiers.
    var menuImage: Image {
        if let name = PicnicArt.artwork(for: iconName, category: true) {
            return PicnicArt.image(name, size: size)
        }
        if isSystemIcon { return Image(systemName: iconName) }
        #if canImport(UIKit)
        let bitmap = loadPlatformImage()?.cgImage
        #elseif canImport(AppKit)
        let bitmap = loadPlatformImage()?.cgImage(forProposedRect: nil, context: nil, hints: nil)
        #else
        let bitmap: CGImage? = nil
        #endif
        guard let bitmap else { return PicnicArt.image("more", size: size) }
        return Image(decorative: bitmap, scale: CGFloat(max(bitmap.width, bitmap.height)) / max(1, size))
            .renderingMode(.original)
    }

    public var body: some View {
        Group {
            if let name = PicnicArt.artwork(for: iconName, category: true) {
                let scale: CGFloat = PicnicArt.categories[iconName] == nil ? 0.68 : 0.86
                PicnicIcon(name: name, size: size * scale)
                    .frame(width: size, height: size)
            } else if isSystemIcon {
                Image(systemName: iconName)
                    .font(NumiFont.rounded(size: size * 0.5, weight: .medium))
                    .frame(width: size, height: size)
            } else if let image = loadPlatformImage() {
                platformImage(image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: size * iconScale, height: size * iconScale)
                    .frame(width: size, height: size)
            } else {
                PicnicIcon(name: "more", size: size * 0.6)
                    .foregroundStyle(NumiColor.textSecondary)
                    .frame(width: size, height: size)
            }
        }
    }

    #if canImport(UIKit)
    @ViewBuilder
    private func platformImage(_ image: UIImage) -> Image {
        Image(uiImage: image)
    }
    #elseif canImport(AppKit)
    @ViewBuilder
    private func platformImage(_ image: NSImage) -> Image {
        Image(nsImage: image)
    }
    #else
    @ViewBuilder
    private func platformImage(_ image: Any) -> some View {
        PicnicArt.image("more")
    }
    #endif

    private var isSystemIcon: Bool {
        iconName.contains(".")
    }

    #if canImport(UIKit)
    private typealias PlatformImage = UIImage
    #elseif canImport(AppKit)
    private typealias PlatformImage = NSImage
    #endif

    #if canImport(UIKit) || canImport(AppKit)
    private func loadPlatformImage() -> PlatformImage? {
        // 优先从 bundle 的 Icons 目录加载（SPM .copy 资源）
        if let url = Bundle.module.url(forResource: iconName, withExtension: "png", subdirectory: "Icons"),
           let data = try? Data(contentsOf: url) {
            #if canImport(UIKit)
            return UIImage(data: data)
            #elseif canImport(AppKit)
            return NSImage(data: data)
            #endif
        }
        // 回退到 asset catalog
        #if canImport(UIKit)
        return UIImage(named: iconName, in: Bundle.module, compatibleWith: nil)
        #elseif canImport(AppKit)
        return Bundle.module.image(forResource: iconName)
        #endif
    }
    #else
    private func loadPlatformImage() -> Any? {
        return nil
    }
    #endif
}

// MARK: - Convenience initializers

extension CategoryIconView {
    /// Create from a `Category` model.
    public init(category: NumiCore.Category, size: CGFloat) {
        self.init(iconName: category.icon, size: size)
    }
}

struct NumiCategoryGrid: View {
    let categories: [NumiCore.Category]
    var selectedID: UUID? = nil
    var pinnedIDs: Set<UUID> = []
    var editingPins = false
    var compact = false
    @Environment(\.dynamicTypeSize) private var typeSize
    let select: (NumiCore.Category) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: compact ? 6 : NumiSpacing.s3),
                                  count: compact && typeSize.isAccessibilitySize ? 2 : 4),
                  spacing: compact ? 6 : NumiSpacing.s4) {
            ForEach(categories) { category in
                let pinned = pinnedIDs.contains(category.id)
                let selected = editingPins ? pinned : selectedID == category.id
                Button { select(category) } label: {
                    VStack(spacing: NumiSpacing.s2) {
                        CategoryIconView(category: category, size: compact ? 40 : 53)
                            .overlay(alignment: .topTrailing) {
                                if pinned || editingPins {
                                    NumiPinIcon(pinned: pinned, size: 16)
                                        .padding(4)
                                        .background(NumiColor.surfacePage, in: Circle())
                                        .accessibilityHidden(true)
                                }
                            }
                        Text(category.localizedDisplayName)
                            .font(NumiFont.footnote)
                            .foregroundStyle(NumiColor.textPrimary)
                    }
                    .frame(maxWidth: .infinity, minHeight: compact ? 78 : nil)
                    .background {
                        if selected { NumiPaper(fill: NumiColor.tabMark, strong: compact).padding(compact ? 0 : -4) }
                    }
                    .overlay(alignment: .topTrailing) {
                        if compact && selected {
                            PicnicIcon(name: "check", size: 12)
                                .padding(3).background(NumiColor.controlFillStrong, in: Circle())
                                .padding(4).accessibilityHidden(true)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(NumiPressStyle())
                .accessibilityValue(pinned ? NumiLocalized.string("record.templates.pinned") : "")
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("category.\(category.id.uuidString)")
            }
        }
    }
}
