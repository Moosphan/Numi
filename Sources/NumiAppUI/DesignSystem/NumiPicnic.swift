import SwiftUI
import NumiCore
import ImageIO

enum PicnicArt {
    static let categories: [String: String] = [
        "acai-bowl":"sticker0", "articulated-bus":"sticker1", "bag-of-groceries":"sticker2",
        "apartment-building":"sticker3", "digital-billboard":"sticker24", "cell-phone-cleaning-kit":"phone",
        "medicine-capsule":"sticker13", "ab-bench":"sticker8", "book":"sticker11",
        "cinema-clapperboard":"movie", "airplane":"sticker7", "game-controller":"sticker6",
        "desktop-computer":"sticker10", "lipstick":"lipstick", "button-down-shirt":"sticker9",
        "barber":"cut", "gift-box":"sticker23", "baby":"baby", "cat":"sticker12",
        "armchair":"sticker14", "computer-technician":"repair", "desk":"sticker25",
        "insurance":"sticker19", "cash-register":"sticker24", "charity-ball":"heart",
        "digital-certificate":"sticker30", "black-car":"sticker1", "coins":"sticker15",
        "cash":"sticker22", "trophy":"cup", "digital-alarm-clock":"clock",
        "stock-trading-candlestick":"sticker29", "coin-jar":"sticker26", "farmhouse":"sticker3",
        "briefcase":"case", "calligraphy-practice-book":"sticker25", "accountant":"sticker11",
        "checkbook":"sticker24", "atm-cash-machine":"card", "health-insurance-card":"sticker13",
        "unboxing-gift":"sticker23", "bingo-ball":"sticker27", "coin-purse":"sticker22",
        "flea-market":"sticker2", "award-ceremony":"cup", "golden-heart":"heart", "money":"sticker26"
    ]

    static let symbols = [
        "arrow.left.arrow.right.circle.fill":"repeat", "arrow.left.arrow.right.circle":"repeat",
        "calendar.badge.clock":"sticker30", "book":"sticker28", "book.fill":"sticker28",
        "square.grid.2x2":"sticker16", "dollarsign.circle":"sticker26", "lock.doc":"sticker19",
        "brain":"sticker21", "mic.and.signal.meter":"music", "repeat":"repeat", "lock.fill":"sticker19",
        "eye.slash.circle":"hidden", "globe":"sticker7", "chevron.up.chevron.down":"down",
        "note.text":"pen", "delete.left":"erase", "arrow.clockwise":"again",
        "puzzlepiece.extension":"sticker16", "externaldrive":"sticker17", "lock.shield":"sticker19",
        "bell.badge":"sticker20", "plus":"add", "plus.circle.fill":"add", "xmark":"close", "xmark.circle.fill":"close",
        "magnifyingglass":"search", "slider.horizontal.3":"filter", "line.3.horizontal.decrease.circle":"filter",
        "eye":"eye", "eye.fill":"eye", "eye.slash":"hidden", "eye.slash.fill":"hidden",
        "checkmark":"check", "chevron.down":"down", "chevron.left":"back", "chevron.right":"right",
        "pencil":"pen", "square.and.pencil":"pen", "trash":"trash", "square.and.arrow.up":"share",
        "arrow.left.arrow.right":"repeat", "arrow.triangle.2.circlepath":"repeat",
        "wallet.bifold":"sticker22", "centsign.circle":"sticker15", "creditcard.trianglebadge.exclamationmark":"card",
        "building.2":"sticker3", "tray":"sticker17", "tray.full":"sticker17",
        "doc.text":"sticker28", "tablecells":"sticker24", "tablecells.badge.ellipsis":"sticker24",
        "square.and.arrow.down":"sticker17", "arrow.uturn.backward.circle":"again",
        "calendar":"sticker30", "book.closed":"sticker28", "wallet.pass":"sticker22",
        "creditcard":"card", "icloud":"cloud", "cloud":"cloud", "lock":"sticker19",
        "bell":"sticker20", "paintpalette":"sticker18", "sparkles":"sticker21",
        "chart.pie":"sticker29", "folder":"sticker17", "moon":"moon", "sun.max":"sun"
    ]

    private static let cache = NSCache<NSString, CGImage>()

    // SwiftPM copies loose PNGs into the resource bundle, outside Assets.car.
    static func bitmap(_ name: String) -> CGImage? {
        if let cached = cache.object(forKey: name as NSString) { return cached }
        guard let url = Bundle.module.url(forResource: "picnic-" + name, withExtension: "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        cache.setObject(image, forKey: name as NSString)
        return image
    }

    static func image(_ name: String) -> Image {
        guard let bitmap = bitmap(name) else { return Image(systemName: "questionmark.circle") }
        return Image(decorative: bitmap, scale: 3)
    }
}

public struct PicnicIcon: View {
    let name: String
    let size: CGFloat

    public init(name: String, size: CGFloat = 24) {
        self.name = name
        self.size = size
    }

    public var body: some View {
        PicnicArt.image(name)
            .renderingMode(["right", "back", "down", "check", "close", "repeat"].contains(name) ? .template : .original)
            .resizable().scaledToFit().frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct NumiSymbol: View {
    let systemName: String
    var size: CGFloat = 21
    var body: some View {
        if let asset = PicnicArt.symbols[systemName] {
            PicnicIcon(name: asset, size: size)
        } else {
            Image(systemName: systemName)
        }
    }
}

/// Keep the edges straight at every size. Ink texture belongs to the artwork.
struct NumiPaperShape: InsettableShape {
    var radius: CGFloat = NumiRadius.field
    private var insetAmount: CGFloat = 0

    init(radius: CGFloat = NumiRadius.field) {
        self.radius = radius
    }

    func inset(by amount: CGFloat) -> Self {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let bounds = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard bounds.width > 0, bounds.height > 0 else { return Path() }
        let corner = max(0, min(radius - insetAmount, min(bounds.width, bounds.height) * 0.34))
        return RoundedRectangle(cornerRadius: corner, style: .circular).path(in: bounds)
    }
}

struct NumiPaper: View {
    @ObservedObject private var theme = NumiThemeController.shared
    var fill: Color? = nil
    var radius: CGFloat = NumiRadius.field
    var strong = false
    var body: some View {
        let shape = NumiPaperShape(radius: radius)
        shape.fill(fill ?? NumiColor.surfaceCard)
            .overlay(shape.strokeBorder(strong ? NumiColor.strongStroke : NumiColor.paperStroke, lineWidth: strong ? 1.5 : 1))
            .allowsHitTesting(false)
    }
}

public enum NumiMotion {
    public static func press(reduce: Bool) -> Animation? {
        reduce ? nil : .easeOut(duration: 0.15)
    }

    public static func tab(reduce: Bool) -> Animation? {
        reduce ? nil : .easeInOut(duration: 0.22)
    }

    public static func orange(reduce: Bool) -> Animation? {
        reduce ? nil : .spring(duration: 0.25, bounce: 0.26)
    }

    public static func panel(reduce: Bool) -> Animation? {
        reduce ? nil : .easeInOut(duration: 0.28)
    }

    public static func palette(reduce: Bool) -> Animation? {
        reduce ? nil : .easeInOut(duration: 0.30)
    }

    public static func feedback(reduce: Bool) -> Animation? {
        panel(reduce: reduce)
    }
}

struct NumiPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.isEnabled) private var enabled
    var scale: CGFloat = 0.97
    var orange = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(enabled ? (configuration.isPressed ? 0.80 : 1) : 0.72)
            .scaleEffect(configuration.isPressed && !reduce ? scale : 1)
            .animation(orange ? NumiMotion.orange(reduce: reduce) : NumiMotion.press(reduce: reduce),
                       value: configuration.isPressed)
    }
}

struct NumiActionStyle: ButtonStyle {
    @ObservedObject private var theme = NumiThemeController.shared
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.isEnabled) private var enabled
    var primary = true
    var icon: String? = nil
    var destructive = false

    private var foreground: Color {
        guard enabled else { return NumiColor.textTertiary }
        if destructive { return NumiColor.negativeText }
        return primary ? NumiColor.onControlFillStrong : NumiColor.textPrimary
    }

    private var fill: Color {
        guard enabled else { return NumiColor.surfaceCardSubtle }
        if destructive { return NumiColor.negativeBackground }
        return primary ? NumiColor.controlFillStrong : NumiColor.surfaceCard
    }

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: NumiSpacing.s2) {
            if let icon { PicnicIcon(name: icon, size: 22).opacity(enabled ? 1 : 0.6) }
            configuration.label
        }
        .font(NumiFont.bodyStrong).lineLimit(2).minimumScaleFactor(0.8)
        .foregroundStyle(foreground)
        .padding(.horizontal, NumiSpacing.s3)
        .padding(.vertical, NumiSpacing.s2)
        .frame(maxWidth: .infinity, minHeight: 50)
        .background(NumiPaper(fill: fill, radius: NumiRadius.xl, strong: enabled))
        .contentShape(Rectangle())
        .opacity(configuration.isPressed ? 0.82 : 1)
        .scaleEffect(configuration.isPressed && !reduce ? 0.97 : 1)
        .animation(NumiMotion.press(reduce: reduce), value: configuration.isPressed)
    }
}

struct NumiTabs<Value: Hashable>: View {
    @Binding var selection: Value
    let values: [Value]
    var prefix: String = ""
    var title: (Value) -> String
    @ObservedObject private var theme = NumiThemeController.shared
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Namespace private var marker

    var body: some View {
        HStack(spacing: 2) {
            ForEach(values, id: \.self) { value in
                let selected = value == selection
                Button { selection = value } label: {
                    Text(title(value))
                        .font(NumiFont.rounded(size: 15, weight: selected ? .bold : .medium))
                        .lineLimit(1).minimumScaleFactor(0.68)
                        .foregroundStyle(selected ? NumiColor.textPrimary : NumiColor.textSecondary)
                        .padding(.horizontal, 5)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background {
                            if selected {
                                NumiPaper(fill: NumiColor.tabMark, radius: NumiRadius.tab, strong: true)
                                    .matchedGeometryEffect(id: "mark", in: marker)
                                    .padding(.vertical, 4)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(NumiPressStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier(prefix + String(describing: value))
            }
        }
        .padding(.horizontal, 4)
        .background(NumiPaper(radius: NumiRadius.rail))
        .animation(NumiMotion.tab(reduce: reduce), value: selection)
        .sensoryFeedback(.selection, trigger: selection) { _, _ in !reduce }
    }
}

struct NumiCheck: View {
    let selected: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        ZStack {
            NumiPaper(fill: selected ? NumiColor.controlFillStrong : NumiColor.surfaceCard, radius: 8)
            if selected {
                PicnicIcon(name: "check", size: 18).foregroundStyle(NumiColor.onControlFillStrong)
                    .transition(reduce ? .identity : .scale.combined(with: .opacity))
            }
        }
        .frame(width: 24, height: 24)
        .animation(NumiMotion.press(reduce: reduce), value: selected)
        .accessibilityHidden(true)
    }
}

struct NumiSwitchStyle: ToggleStyle {
    var showsLabel = true
    @Environment(\.accessibilityReduceMotion) private var reduce
    @ObservedObject private var theme = NumiThemeController.shared
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack {
                if showsLabel {
                    configuration.label
                    Spacer(minLength: 8)
                }
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    NumiPaper(fill: configuration.isOn ? NumiColor.controlFillStrong : NumiColor.surfaceCardSubtle, radius: 15)
                    PicnicIcon(name: "flower", size: 28)
                        .rotationEffect(.degrees(configuration.isOn && !reduce ? 20 : 0))
                        .padding(.horizontal, 3)
                }
                .frame(width: 55, height: 32)
                .animation(NumiMotion.tab(reduce: reduce), value: configuration.isOn)
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(NumiPressStyle())
        .sensoryFeedback(.selection, trigger: configuration.isOn) { _, _ in !reduce }
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
    }
}
