import SwiftUI
import NumiCore
import ImageIO

enum PicnicArt {
    static let categories: [String: String] = [
        "acai-bowl":"sticker0", "articulated-bus":"bus", "bag-of-groceries":"sticker2",
        "apartment-building":"sticker3", "digital-billboard":"sticker24", "cell-phone-cleaning-kit":"phone",
        "medicine-capsule":"sticker13", "ab-bench":"sticker8", "book":"sticker11",
        "cinema-clapperboard":"movie", "airplane":"sticker7", "game-controller":"sticker6",
        "desktop-computer":"sticker10", "lipstick":"lipstick", "button-down-shirt":"sticker9",
        "barber":"cut", "gift-box":"sticker23", "baby":"baby", "cat":"sticker12",
        "armchair":"sticker14", "computer-technician":"repair", "desk":"sticker25",
        "insurance":"sticker19", "cash-register":"tax", "charity-ball":"heart",
        "digital-certificate":"sticker30", "black-car":"sticker1", "coins":"sticker15",
        "cash":"sticker22", "trophy":"cup", "digital-alarm-clock":"clock",
        "stock-trading-candlestick":"sticker29", "coin-jar":"growth", "farmhouse":"key",
        "briefcase":"case", "calligraphy-practice-book":"sticker18", "accountant":"chat",
        "checkbook":"receipt", "atm-cash-machine":"card", "health-insurance-card":"claim",
        "unboxing-gift":"packet", "bingo-ball":"sticker27", "coin-purse":"cash",
        "flea-market":"tag", "award-ceremony":"medal", "golden-heart":"goldHeart", "money":"sticker26"
    ]

    // Use existing category slugs on disk. The picker starts with the current default icon.
    private static let builtIns = NumiBuiltInCatalog.defaultExpenseCategories + NumiBuiltInCatalog.defaultIncomeCategories
    static let defaultCategoryIcon = "money"
    static let categoryChoices = [defaultCategoryIcon] + builtIns.map(\.icon).filter { $0 != defaultCategoryIcon }

    static func categoryLabel(_ slug: String) -> String {
        guard let item = builtIns.first(where: { $0.icon == slug }) else {
            return slug.replacingOccurrences(of: "-", with: " ")
        }
        return NumiLocalized.string(item.key)
    }

    static let symbols = [
        "link":"claim", "storefront":"sticker2",
        "arrow.left.arrow.right.circle.fill":"transfer", "arrow.left.arrow.right.circle":"transfer",
        "calendar.badge.clock":"sticker30", "book":"sticker28", "book.fill":"sticker28",
        "square.grid.2x2":"grid", "dollarsign.circle":"sticker26", "lock.doc":"sticker19",
        "brain":"sticker21", "mic.and.signal.meter":"mic", "repeat":"repeat", "lock.fill":"sticker19",
        "eye.slash.circle":"hidden", "globe":"globe", "chevron.up.chevron.down":"expand",
        "note.text":"pen", "delete.left":"erase", "arrow.clockwise":"refresh", "record.again":"again",
        "puzzlepiece.extension":"sticker16", "externaldrive":"sticker17", "lock.shield":"sticker19",
        "bell.badge":"sticker20", "plus":"add", "plus.circle.fill":"add", "xmark":"close", "xmark.circle.fill":"close",
        "magnifyingglass":"search", "slider.horizontal.3":"filter", "line.3.horizontal.decrease.circle":"filter",
        "eye":"eye", "eye.fill":"eye", "eye.slash":"hidden", "eye.slash.fill":"hidden",
        "checkmark":"check", "chevron.down":"expand", "chevron.left":"prev", "chevron.right":"next",
        "pencil":"pen", "square.and.pencil":"pen", "trash":"trash", "square.and.arrow.up":"share",
        "arrow.left.arrow.right":"transfer", "arrow.triangle.2.circlepath":"repeat",
        "wallet.bifold":"sticker22", "centsign.circle":"sticker15", "creditcard.trianglebadge.exclamationmark":"credit",
        "building.2":"sticker3", "tray":"sticker17", "tray.full":"sticker17",
        "doc.text":"sticker28", "tablecells":"sticker24", "tablecells.badge.ellipsis":"sticker24",
        "square.and.arrow.down":"sticker17", "arrow.uturn.backward.circle":"restore",
        "calendar":"sticker30", "book.closed":"sticker28", "wallet.pass":"sticker22",
        "creditcard":"card", "icloud":"cloud", "cloud":"cloud", "lock":"sticker19",
        "bell":"sticker20", "paintpalette":"sticker18", "sparkles":"sticker21",
        "chart.pie":"sticker29", "folder":"sticker17", "moon":"moon", "sun.max":"sun",
        "list.bullet.rectangle":"sticker28", "chart.bar":"sticker29", "person.crop.circle":"sticker31",
        "checkmark.circle":"done", "checkmark.circle.fill":"done", "checkmark.seal":"seal", "checkmark.seal.fill":"seal",
        "circle":"radio", "minus.circle":"missing", "minus.circle.fill":"missing", "ellipsis.circle":"more",
        "info.circle":"info", "exclamationmark.circle":"alert", "exclamationmark.circle.fill":"alert",
        "exclamationmark.triangle":"alert", "exclamationmark.triangle.fill":"alert",
        "pause.circle":"pause", "play.circle":"play", "forward.end":"skip", "arrow.turn.down.right":"turn",
        "tag.fill":"tag", "pin":"pin", "pin.fill":"pinActive", "bookmark":"bookmark", "doc.on.doc":"duplicate", "checklist":"batch",
        "rectangle.3.group":"grid", "chart.bar.doc.horizontal":"sticker29", "clock":"clock",
        "banknote":"cash", "message":"chat", "qrcode":"qr", "text.bubble":"chat",
        "key":"key", "key.fill":"key", "faceid":"face", "touchid":"finger", "checkmark.shield":"shield",
        "wifi":"signal", "wifi.slash":"offline", "antenna.radiowaves.left.and.right":"cellular",
        "checkmark.icloud":"cloudDone", "icloud.slash":"cloudOff", "icloud.and.arrow.up":"cloud",
        "arrow.clockwise.circle":"refresh", "clock.arrow.circlepath":"clock",
        "infinity":"infinite", "calendar.badge.checkmark":"sticker30", "globe.americas.fill":"globe", "paintpalette.fill":"sticker18"
    ]

    // Line drawings inherit the current label colour, including destructive and disabled states.
    static let templateNames: Set<String> = [
        "check", "close", "repeat", "stepLeft", "stepRight", "prev", "next", "expand",
        "more", "radio", "done", "missing", "info", "alert", "pause", "play", "skip",
        "turn", "again", "hidden", "refresh", "restore", "infinite", "seal", "signal", "offline", "cellular", "finger"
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

    static func image(_ name: String, size: CGFloat? = nil) -> Image {
        guard let bitmap = bitmap(name) ?? bitmap("more") else { return Image(systemName: "questionmark.circle") }
        let scale = size.map { CGFloat(max(bitmap.width, bitmap.height)) / max($0, 1) } ?? 3
        return Image(decorative: bitmap, scale: scale)
            .renderingMode(templateNames.contains(name) ? .template : .original)
    }

    // "book" means education in the category catalog and ledger in the UI.
    static func artwork(for key: String, category: Bool = false) -> String? {
        category ? categories[key] ?? symbols[key] : symbols[key] ?? categories[key]
    }

    static func symbol(_ key: String, size: CGFloat) -> Image {
        if let name = artwork(for: key) { return image(name, size: size) }
        return Image(systemName: key)
    }
}

// Native context menus extract the Image directly and ignore SwiftUI frame modifiers.
extension Label where Title == Text, Icon == Image {
    init(category: NumiCore.Category) {
        self.init { Text(category.localizedDisplayName) } icon: {
            CategoryIconView(category: category, size: 20).menuImage
        }
    }

    init(_ title: String, picnicSymbol key: String) {
        self.init { Text(title) } icon: { PicnicArt.symbol(key, size: 20) }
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
        PicnicArt.image(name, size: size)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct NumiLedgerIcon: View {
    let current: Bool

    var body: some View {
        NumiSymbol(systemName: current ? "book.fill" : "book", size: 22)
            .numiIconTile(tint: current ? NumiColor.accentDeep : NumiColor.textTertiary,
                          fill: current ? NumiColor.tabMark : NumiColor.surfaceCardSubtle)
    }
}

struct NumiSymbol: View {
    let systemName: String
    var size: CGFloat = 21

    var body: some View {
        PicnicArt.symbol(systemName, size: size)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct NumiPinIcon: View {
    let pinned: Bool
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        NumiSymbol(systemName: pinned ? "pin.fill" : "pin", size: size)
            .rotationEffect(.degrees(pinned ? -20 : 0))
            .animation(NumiMotion.orange(reduce: reduce), value: pinned)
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
    var scrollable = false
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
        .background {
            if !scrollable { NumiPaper(radius: NumiRadius.rail) }
        }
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
                NumiSwitchTrack(isOn: configuration.isOn)
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(NumiPressStyle(scale: 0.99))
        .sensoryFeedback(.selection, trigger: configuration.isOn) { _, _ in !reduce }
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
    }
}

/// The track stays still while the picnic pup slides between its two resting positions.
private struct NumiSwitchTrack: View {
    let isOn: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        ZStack {
            Capsule()
                .fill(isOn ? NumiColor.controlFillStrong : NumiColor.switchRest)
                .overlay(Capsule().strokeBorder(NumiColor.strongStroke, lineWidth: 1.3))
            if isOn {
                PicnicIcon(name: "check", size: 14)
                    .foregroundStyle(NumiColor.onControlFillStrong)
                    .offset(x: direction == .rightToLeft ? 12 : -12)
                    .transition(reduce ? .identity : .opacity)
            }
            NumiSwitchPup(awake: isOn)
                .frame(width: 30, height: 30)
                .offset(x: (isOn == (direction == .leftToRight)) ? 11 : -11)
        }
        .frame(width: 52, height: 28)
        .animation(NumiMotion.orange(reduce: reduce), value: isOn)
        .accessibilityHidden(true)
    }
}

private struct NumiSwitchPup: View {
    let awake: Bool

    var body: some View {
        ZStack {
            Canvas { context, _ in
                let ink = NumiColor.pupInk
                let stroke = StrokeStyle(lineWidth: 1.45, lineCap: .round, lineJoin: .round)
                var head = Path()
                head.move(to: CGPoint(x: 3, y: 16))
                head.addCurve(to: CGPoint(x: 15, y: 3), control1: CGPoint(x: 3, y: 8), control2: CGPoint(x: 8, y: 3))
                head.addCurve(to: CGPoint(x: 27, y: 16), control1: CGPoint(x: 22, y: 3), control2: CGPoint(x: 27, y: 9))
                head.addCurve(to: CGPoint(x: 15, y: 27), control1: CGPoint(x: 28, y: 24), control2: CGPoint(x: 22, y: 27))
                head.addCurve(to: CGPoint(x: 3, y: 16), control1: CGPoint(x: 7, y: 27), control2: CGPoint(x: 2, y: 24))
                context.fill(head, with: .color(NumiColor.pupCream))
                context.stroke(head, with: .color(ink), style: stroke)

                for side: CGFloat in [-1, 1] {
                    var part = context
                    part.translateBy(x: 15, y: 0)
                    part.scaleBy(x: side, y: 1)
                    var ear = Path()
                    ear.move(to: CGPoint(x: 6, y: 5))
                    ear.addCurve(to: CGPoint(x: 13.5, y: 15), control1: CGPoint(x: 11, y: 5), control2: CGPoint(x: 15, y: 11))
                    ear.addQuadCurve(to: CGPoint(x: 8, y: 10), control: CGPoint(x: 10, y: 18))
                    part.fill(ear, with: .color(NumiColor.pupCream))
                    part.stroke(ear, with: .color(ink), style: stroke)
                    part.fill(Path(ellipseIn: CGRect(x: 5, y: 17, width: 4, height: 3)), with: .color(NumiColor.pupBlush))
                    if awake {
                        part.fill(Path(ellipseIn: CGRect(x: 3, y: 13.3, width: 2.4, height: 3.1)), with: .color(ink))
                    } else {
                        var eye = Path()
                        eye.move(to: CGPoint(x: 2.6, y: 15))
                        eye.addQuadCurve(to: CGPoint(x: 6.1, y: 15), control: CGPoint(x: 4.4, y: 17))
                        part.stroke(eye, with: .color(ink), style: stroke)
                    }
                    var smile = Path()
                    smile.move(to: CGPoint(x: 0, y: 18))
                    smile.addQuadCurve(to: CGPoint(x: 2.1, y: 18), control: CGPoint(x: 1, y: 20.5))
                    part.stroke(smile, with: .color(ink), style: stroke)
                }
            }
            if awake {
                ZStack {
                    Ellipse().fill(NumiColor.pupOrange)
                        .overlay(Ellipse().stroke(NumiColor.pupInk, lineWidth: 1))
                        .frame(width: 10, height: 7)
                    Ellipse().fill(NumiColor.pupLeaf)
                        .overlay(Ellipse().stroke(NumiColor.pupInk, lineWidth: 0.9))
                        .frame(width: 5, height: 3)
                        .rotationEffect(.degrees(-32))
                        .offset(x: 2, y: -4)
                }
                .offset(y: -12)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
    }
}
