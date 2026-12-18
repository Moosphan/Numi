import SwiftUI

/// The floor, book and jar stay in place. Each moving part pivots in a local
/// coordinate system so the head, ears, paws and chick can move independently.
struct RoomDrawing {
    let pose: RoomMotion
    private let ink = NumiColor.pupInk
    private let fur = NumiColor.pupCream
    private let blush = NumiColor.pupBlush
    private let gold = NumiColor.passGold
    private let orange = NumiColor.pupOrange
    private var resting: Bool { pose.activity == .resting }

    func draw(in base: GraphicsContext) {
        var c = base
        oval(&c, 98, 135, 79, 8, ink.opacity(0.13), line: 0)
        oval(&c, 42, 113, 17, 15, fur)
        oval(&c, 73, 107 - pose.breath, 39, 26 + pose.breath, fur)
        oval(&c, 51, 125, 15, 9, fur)
        head(c)
        chick(c)
        switch pose.activity {
        case .writing: journal(c)
        case .saving: piggy(c)
        case .watching: magnifier(c)
        case .resting:
            oval(&c, 61, 124, 13, 9, fur)
            oval(&c, 105, 124, 13, 9, fur)
        }
        if pose.heart < 1 {
            var love = c
            love.opacity = min(1, (1 - pose.heart) * 3)
            love.translateBy(x: 157 + sin(pose.heart * 6) * 5, y: 60 - 42 * pose.heart)
            love.rotate(by: .degrees(12))
            shape(&love, Path { p in
                p.move(to: .init(x: 0, y: 9))
                p.addCurve(to: .init(x: 0, y: -5), control1: .init(x: -21, y: -3), control2: .init(x: -8, y: -16))
                p.addCurve(to: .init(x: 0, y: 9), control1: .init(x: 8, y: -16), control2: .init(x: 21, y: -3))
            }, blush, line: 2)
        } else if pose.dream > 0 {
            c.opacity = sin(pose.dream * .pi)
            c.translateBy(x: 147 + 6 * sin(2 * .pi * pose.dream), y: 68 - 38 * pose.dream)
            stroke(&c, [(-5,-6), (5,-6), (-5,6), (5,6)])
        }
    }

    private func head(_ base: GraphicsContext) {
        var c = base
        c.translateBy(x: 83, y: (resting ? 86 : 77) - pose.breath - 10 * pose.greeting)
        c.rotate(by: .degrees(pose.tilt))
        let face = Path { p in
            p.move(to: .init(x: -49, y: 1))
            p.addCurve(to: .init(x: 49, y: 3), control1: .init(x: -48, y: -49), control2: .init(x: 47, y: -48))
            p.addCurve(to: .init(x: -49, y: 1), control1: .init(x: 52, y: 48), control2: .init(x: -54, y: 47))
        }
        shape(&c, face, fur)
        for side in [-1.0, 1.0] {
            var ear = c
            ear.scaleBy(x: side, y: 1)
            ear.translateBy(x: 30, y: -27)
            ear.rotate(by: .degrees(-pose.ears))
            shape(&ear, Path { p in
                p.move(to: .init(x: -4, y: -2))
                p.addCurve(to: .init(x: 40, y: 28), control1: .init(x: 12, y: -1), control2: .init(x: 40, y: 10))
                p.addCurve(to: .init(x: 4, y: 9), control1: .init(x: 39, y: 49), control2: .init(x: 19, y: 36))
            }, fur)
        }
        fruit(c)
        c.translateBy(x: resting ? 2 : 9, y: 6)
        for side in [-1.0, 1.0] {
            let x = side * 12
            oval(&c, 25 * side, 7, 9, 8, blush.opacity(0.78), line: 0)
            for i in [-3.0, 1, 5] {
                let start = side * 25 + i
                stroke(&c, [(start - 2, 10), (start, 5)], color: fur.opacity(0.6), width: 1.3)
            }
            if pose.eyes > 0.25 {
                oval(&c, x, 0, 2.5, 3.1 * pose.eyes, ink, line: 0)
            } else {
                curve(&c, (x - 4, 0), (x, pose.eyes < 0 ? -5 : 5), (x + 4, 0))
            }
        }
        curve(&c, (-5, 3), (-4, 8), (0, 4), width: 2.1)
        curve(&c, (0, 4), (4, 8), (5, 3), width: 2.1)
    }

    private func fruit(_ base: GraphicsContext) {
        var c = base
        c.translateBy(x: 0, y: -34)
        c.rotate(by: .degrees(-8 + pose.ears * 0.45))
        oval(&c, 0, 0, 17, 11, orange)
        for x in [-9.0, -4, 1, 6] {
            stroke(&c, [(x, 5), (x + 4, -1)], color: gold, width: 1.6)
        }
        for side in [-1.0, 1] {
            var leaf = c
            leaf.scaleBy(x: side, y: 1)
            leaf.translateBy(x: 0, y: -8)
            leaf.rotate(by: .degrees(side * -9))
            shape(&leaf, Path { p in
                p.move(to: .zero)
                p.addQuadCurve(to: .init(x: 17, y: -10), control: .init(x: 3, y: -16))
                p.addQuadCurve(to: .zero, control: .init(x: 15, y: 1))
            }, NumiColor.pupLeaf, line: 2)
        }
    }

    private func chick(_ base: GraphicsContext) {
        var c = base
        c.translateBy(x: 154, y: (pose.activity == .saving ? 83 : 108) - pose.hop - pose.breath * 0.6)
        c.rotate(by: .degrees(5 - pose.wing * 0.26))
        oval(&c, 0, 0, 24, 22, gold)
        for side in [-1.0, 1] {
            var wing = c
            wing.scaleBy(x: side, y: 1)
            wing.translateBy(x: 17, y: 8)
            wing.rotate(by: .degrees(-pose.wing))
            oval(&wing, 2, 2, 8, 6, gold, line: 2.2)
            let x = side * 9 - 3
            if pose.eyes > 0.25 { oval(&c, x, -5, 1.9, 2.3, ink, line: 0) }
            else { curve(&c, (x - 3, -5), (x, -1), (x + 3, -5), width: 2) }
        }
        oval(&c, -3, -1, 4, 3, orange, line: 1.8)
    }

    private func journal(_ base: GraphicsContext) {
        var c = base
        shape(&c, Path { p in
            p.addLines([.init(x: 56, y: 119), .init(x: 173, y: 117), .init(x: 170, y: 140),
                        .init(x: 114, y: 146), .init(x: 55, y: 142)])
            p.closeSubpath()
        }, NumiColor.pupBlue)
        for side in [-1.0, 1] {
            var page = c
            page.translateBy(x: 113, y: 121)
            page.scaleBy(x: side, y: 1)
            shape(&page, Path { p in
                p.move(to: .zero)
                p.addQuadCurve(to: .init(x: 56, y: -7), control: .init(x: 22, y: -13))
                p.addLine(to: .init(x: 53, y: 14))
                p.addQuadCurve(to: .init(x: 0, y: 20), control: .init(x: 23, y: 11))
                p.closeSubpath()
            }, fur, line: 2.4)
            curve(&page, (10, 7), (24, 2), (43, 4), width: 1.2)
        }
        oval(&c, 128, 114, 10, 6, fur, line: 2.4)
        var pencil = c
        pencil.translateBy(x: 94 + pose.scribble * 7, y: 128 - abs(pose.scribble) * 3 - 8 * pose.greeting)
        pencil.rotate(by: .degrees(-41 + 4 * pose.scribble))
        shape(&pencil, Path(roundedRect: CGRect(x: -5.5, y: -44, width: 11, height: 35), cornerRadius: 3), orange)
        stroke(&pencil, [(-5,-10), (0,0), (5,-10)])
        stroke(&pencil, [(-5,-37), (5,-37)], width: 2)
        oval(&pencil, -8, -24, 13, 10, fur)
    }

    private func magnifier(_ base: GraphicsContext) {
        var c = base
        c.translateBy(x: 112 + pose.tilt * 0.95, y: 80 - pose.breath - 10 * pose.greeting)
        stroke(&c, [(-12, 17), (-32, 47)], width: 12)
        stroke(&c, [(-12, 17), (-32, 47)], color: orange, width: 6)
        oval(&c, 0, 0, 23, 23, NumiColor.pupBlue.opacity(0.16), line: 4)
        curve(&c, (-14, -5), (-11, -15), (0, -15), color: .white, width: 3)
        oval(&c, -26, 37, 11, 10, fur)
    }

    private func piggy(_ base: GraphicsContext) {
        var c = base
        c.translateBy(x: 117, y: 115)
        oval(&c, -21, 19, 7, 9, blush)
        oval(&c, 21, 19, 7, 9, blush)
        oval(&c, 0, 0, 42, 24, blush)
        stroke(&c, [(-11,-17), (7,-17)])
        oval(&c, 29, 2, 11, 8, blush)
        for x in [26.0, 32] { oval(&c, x, 2, 1.2, 2.8, ink, line: 0) }
        oval(&c, 12, -5, 2, 2.4, ink, line: 0)
        oval(&c, -35, -pose.breath - 6 * pose.greeting, 13, 10, fur)
    }
}

private extension RoomDrawing {
    typealias Point = (Double, Double)

    func shape(_ c: inout GraphicsContext, _ path: Path, _ fill: Color, line: Double = 2.9) {
        c.fill(path, with: .color(fill))
        if line > 0 {
            c.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round))
        }
    }

    func oval(_ c: inout GraphicsContext, _ x: Double, _ y: Double, _ w: Double, _ h: Double,
              _ fill: Color, line: Double = 2.9) {
        shape(&c, Path(ellipseIn: CGRect(x: x - w, y: y - h, width: 2 * w, height: 2 * h)), fill, line: line)
    }

    func stroke(_ c: inout GraphicsContext, _ points: [Point], color: Color? = nil, width: Double = 2.6) {
        let line = Path { $0.addLines(points.map { CGPoint(x: $0.0, y: $0.1) }) }
        c.stroke(line, with: .color(color ?? ink), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    func curve(_ c: inout GraphicsContext, _ a: Point, _ b: Point, _ end: Point, color: Color? = nil, width: Double = 2.6) {
        let path = Path { p in
            p.move(to: .init(x: a.0, y: a.1))
            p.addQuadCurve(to: .init(x: end.0, y: end.1), control: .init(x: b.0, y: b.1))
        }
        c.stroke(path, with: .color(color ?? ink), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }
}
