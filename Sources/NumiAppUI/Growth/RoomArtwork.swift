import SwiftUI
import NumiCore

extension GrowthMood {
    var scene: PicnicScene {
        switch self {
        case .writing, .hello: .ledger
        case .reset, .morning: .analysis
        case .saving, .wish: .savings
        case .quiet, .breakfast, .picnic, .rest, .reunion: .rest
        }
    }

    var mark: String? {
        switch self {
        case .morning: "sun"
        case .breakfast: nil
        case .writing: "seal"
        case .saving: "orange"
        case .wish: "medal"
        case .picnic: "flower"
        case .rest: "moon"
        case .reunion: "heart"
        case .reset: "growth"
        case .quiet: "cloud"
        case .hello: "pen"
        }
    }
}

struct GrowthPortrait: View {
    let mood: GrowthMood
    var playing = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let scene = playing ? (mood.scene.rawValue + 1) % 4 : mood.scene.rawValue
        PicnicArt.image("scene\(scene)").resizable().scaledToFit()
            .overlay(alignment: .topLeading) {
                Group {
                    if let mark = playing ? "goldHeart" : mood.mark { PicnicIcon(name: mark, size: 25) }
                    else { PantrySticker.toast.frame(width: 25, height: 25) }
                }.rotationEffect(.degrees(playing ? 9 : -12))
            }
            .rotationEffect(.degrees(playing && !reduce ? -5 : 0))
            .offset(y: playing && !reduce ? -6 : 0)
            .animation(NumiMotion.feedback(reduce: reduce), value: playing)
            .animation(NumiMotion.feedback(reduce: reduce), value: mood)
            .accessibilityHidden(true)
    }
}

/// A shared miniature for the shelf and the room. The wall uses the user's
/// actual pinned badges and the hanging ornament changes with the calendar.
struct RoomArtwork: View {
    let item: RoomDecoration
    let diary: GrowthDiary
    let size: CGFloat

    private var seasonalIcon: String {
        switch diary.facts.calendar.component(.month, from: diary.facts.today) {
        case 3...5: "flower"
        case 6...8: "sun"
        case 9...11: "orange"
        default: "goldHeart"
        }
    }

    var body: some View {
        Group {
            switch item {
            case .plant: WishPlant(kind: 4, phase: 5, size: size)
            case .oranges:
                ZStack {
                    ForEach(0..<3, id: \.self) { i in
                        PantrySticker.orange.frame(width: size * 0.55, height: size * 0.55)
                            .offset(x: i == 0 ? 0 : (i == 1 ? -1 : 1) * size * 0.19, y: i == 0 ? -size * 0.18 : size * 0.1)
                    }
                }
            case .medals:
                let pins = diary.journal.pins
                let ids = pins.isEmpty ? GrowthBadge.all.map(\.id).filter { diary.journal.awards[$0] != nil }.prefix(3) : pins[...]
                HStack(spacing: 0) {
                    if ids.isEmpty { PicnicIcon(name: "medal", size: size * 0.58) }
                    ForEach(ids, id: \.self) { id in BadgeArt(id: id, size: size * 0.3) }
                }.padding(size * 0.04).background(NumiPaper(fill: NumiColor.pupCream, radius: 8))
            case .season:
                VStack(spacing: -3) {
                    Rectangle().fill(NumiColor.pupInk).frame(width: 2, height: size * 0.38)
                    if seasonalIcon == "orange" { PantrySticker.orange.frame(width: size * 0.64, height: size * 0.64) }
                    else { PicnicIcon(name: seasonalIcon, size: size * 0.64) }
                }
            case .blanket:
                Canvas { context, bounds in
                    let rect = CGRect(origin: .zero, size: bounds)
                    let shape = Path(roundedRect: rect.insetBy(dx: 1, dy: 1), cornerRadius: bounds.height / 2)
                    context.clip(to: shape)
                    context.fill(shape, with: .color(NumiColor.pupCream))
                    let stripe = bounds.height / 5
                    for x in stride(from: 0, to: bounds.width, by: stripe * 2) {
                        context.fill(Path(CGRect(x: x, y: 0, width: stripe, height: bounds.height)), with: .color(NumiColor.pupBlush.opacity(0.48)))
                    }
                    for y in [stripe, stripe * 3] {
                        context.fill(Path(CGRect(x: 0, y: y, width: bounds.width, height: stripe)), with: .color(NumiColor.pupBlush.opacity(0.48)))
                    }
                    context.stroke(shape, with: .color(NumiColor.pupInk), lineWidth: 2.5)
                }.frame(width: size, height: min(39, size * 0.52))
            case .lamp, .cushion:
                furniture.frame(width: size, height: size)
            }
        }.accessibilityHidden(true)
    }

    private var furniture: some View {
        Canvas { context, bounds in
            context.scaleBy(x: bounds.width / 60, y: bounds.height / 60)
            func paint(_ path: Path, _ fill: Color) {
                context.fill(path, with: .color(fill))
                context.stroke(path, with: .color(NumiColor.pupInk),
                               style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            if item == .lamp {
                paint(Path(roundedRect: CGRect(x: 27, y: 23, width: 6, height: 31), cornerRadius: 3), NumiColor.pupCream)
                paint(Path(ellipseIn: CGRect(x: 15, y: 50, width: 30, height: 7)), NumiColor.pupOrange)
                var shade = Path()
                shade.move(to: CGPoint(x: 18, y: 6))
                shade.addQuadCurve(to: CGPoint(x: 42, y: 6), control: CGPoint(x: 30, y: 2))
                shade.addLine(to: CGPoint(x: 51, y: 31))
                shade.addQuadCurve(to: CGPoint(x: 9, y: 31), control: CGPoint(x: 30, y: 36))
                shade.closeSubpath()
                paint(shade, NumiColor.passGold)
                context.fill(Path(ellipseIn: CGRect(x: 19, y: 11, width: 5, height: 12)), with: .color(NumiColor.pupCream))
            } else {
                var pillow = Path()
                pillow.move(to: CGPoint(x: 5, y: 11))
                for (tip, middle) in [(CGPoint(x: 55, y: 11), CGPoint(x: 30, y: 18)),
                                      (CGPoint(x: 55, y: 52), CGPoint(x: 47, y: 32)),
                                      (CGPoint(x: 5, y: 52), CGPoint(x: 30, y: 46)),
                                      (CGPoint(x: 5, y: 11), CGPoint(x: 13, y: 32))] {
                    pillow.addQuadCurve(to: tip, control: middle)
                }
                paint(pillow, NumiColor.pupBlush)
                paint(Path(ellipseIn: CGRect(x: 26, y: 27, width: 8, height: 8)), NumiColor.pupCream)
            }
        }.rotationEffect(.degrees(item == .lamp ? 0 : -12))
    }
}

enum PantrySticker: View {
    case toast, orange

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 36, y: size.height / 36)
            func paint(_ path: Path, _ color: Color) {
                context.fill(path, with: .color(color))
                context.stroke(path, with: .color(NumiColor.pupInk),
                               style: StrokeStyle(lineWidth: 2.1, lineJoin: .round))
            }
            switch self {
            case .orange:
                paint(Path(ellipseIn: CGRect(x: 3, y: 9, width: 30, height: 24)), NumiColor.pupOrange)
                var leaf = Path()
                leaf.move(to: CGPoint(x: 17, y: 12))
                leaf.addQuadCurve(to: CGPoint(x: 30, y: 3), control: CGPoint(x: 17, y: 2))
                leaf.addQuadCurve(to: CGPoint(x: 17, y: 12), control: CGPoint(x: 27, y: 14))
                paint(leaf, NumiColor.pupLeaf)
                context.fill(Path(ellipseIn: CGRect(x: 8, y: 15, width: 4, height: 6)), with: .color(NumiColor.pupCream))
            case .toast:
                var bread = Path()
                bread.move(to: CGPoint(x: 6, y: 15))
                bread.addCurve(to: CGPoint(x: 30, y: 15), control1: CGPoint(x: -11, y: -2), control2: CGPoint(x: 47, y: -2))
                bread.addLine(to: CGPoint(x: 29, y: 30))
                bread.addQuadCurve(to: CGPoint(x: 7, y: 30), control: CGPoint(x: 18, y: 34))
                bread.closeSubpath()
                paint(bread, NumiColor.pupCream)
                context.stroke(bread, with: .color(NumiColor.pupOrange.opacity(0.7)), lineWidth: 1)
                paint(Path(roundedRect: CGRect(x: 13, y: 12, width: 10, height: 9), cornerRadius: 3), NumiColor.passGold)
            }
        }.accessibilityHidden(true)
    }
}
