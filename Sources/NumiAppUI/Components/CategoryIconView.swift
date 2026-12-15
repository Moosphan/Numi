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

    public var body: some View {
        Group {
            if let name = PicnicArt.categories[iconName] {
                PicnicIcon(name: name, size: size * 0.86)
                    .frame(width: size, height: size)
            } else if let name = PicnicArt.symbols[iconName] {
                PicnicIcon(name: name, size: size * 0.68)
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
                // 回退：显示系统图标
                Image(systemName: "questionmark.circle")
                    .font(NumiFont.rounded(size: size * 0.4, weight: .medium))
                    .foregroundStyle(.secondary)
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
        Image(systemName: "questionmark.circle")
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
    let select: (NumiCore.Category) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: NumiSpacing.s3), count: 4),
                  spacing: NumiSpacing.s4) {
            ForEach(categories) { category in
                let pinned = pinnedIDs.contains(category.id)
                let selected = editingPins ? pinned : selectedID == category.id
                Button { select(category) } label: {
                    VStack(spacing: NumiSpacing.s2) {
                        CategoryIconView(category: category, size: 53)
                            .overlay(alignment: .topTrailing) {
                                if pinned || editingPins {
                                    Image(systemName: pinned ? "pin.fill" : "pin")
                                        .font(.caption.bold())
                                        .foregroundStyle(NumiColor.accentDeep)
                                        .padding(4)
                                        .background(NumiColor.surfacePage, in: Circle())
                                        .accessibilityHidden(true)
                                }
                            }
                        Text(category.localizedDisplayName)
                            .font(NumiFont.footnote)
                            .foregroundStyle(NumiColor.textPrimary)
                    }
                    .frame(maxWidth: .infinity)
                    .background {
                        if selected { NumiPaper(fill: NumiColor.tabMark).padding(-4) }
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
