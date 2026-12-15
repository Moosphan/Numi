// Run from the repository root with `swift scripts/draw_picnic_symbols.swift`.
// Original 24-point drawings. Each stroke has a round nib and a reproducible dry edge.
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let output = URL(fileURLWithPath: "Sources/NumiAppUI/Assets/Picnic", isDirectory: true)
let ink = 0x673F2B, paper = 0xFFFAE6, gold = 0xFFCB55, peach = 0xFF977D
let blue = 0x9FD5EC, leaf = 0xAFD481, lilac = 0xD3C0EE
let side = 120

func color(_ hex: Int) -> CGColor {
    CGColor(red: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}

final class Pencil {
    let canvas = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                           space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    init() {
        canvas.translateBy(x: 0, y: CGFloat(side))
        canvas.scaleBy(x: 5, y: -5)
        canvas.setLineCap(.round)
        canvas.setLineJoin(.round)
    }

    func move(_ x: CGFloat, _ y: CGFloat) -> Pencil {
        canvas.move(to: CGPoint(x: x, y: y))
        return self
    }

    func line(_ x: CGFloat, _ y: CGFloat) -> Pencil {
        canvas.addLine(to: CGPoint(x: x, y: y))
        return self
    }

    func bend(_ x: CGFloat, _ y: CGFloat, _ endX: CGFloat, _ endY: CGFloat) -> Pencil {
        canvas.addQuadCurve(to: CGPoint(x: endX, y: endY), control: CGPoint(x: x, y: y))
        return self
    }

    func finish(_ width: CGFloat = 1.8, fill: Int? = nil, stroke: Int = ink) {
        canvas.setLineWidth(width)
        canvas.setStrokeColor(color(stroke))
        if let fill {
            canvas.closePath()
            canvas.setFillColor(color(fill))
            canvas.drawPath(using: width == 0 ? .fill : .fillStroke)
        } else {
            canvas.strokePath()
        }
    }

    func dot(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ fill: Int = ink) {
        canvas.setFillColor(color(fill))
        canvas.fillEllipse(in: CGRect(x: x-radius, y: y-radius, width: radius*2, height: radius*2))
    }

    func loop(_ fill: Int? = nil, width: CGFloat = 2) {
        move(11.5, 2.5).bend(21, 2.1, 21.5, 11.6).bend(22, 21.1, 12, 21.5)
            .bend(2.1, 21.5, 2.4, 11.9).bend(2.7, 3.1, 11.5, 2.5).finish(width, fill: fill)
    }

    func tile(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ fill: Int?, width: CGFloat = 1.7) {
        let r = min(2.6, min(w,h) * 0.24)
        move(x+r, y).bend(x+w*0.6, y-0.3, x+w-r, y).bend(x+w, y, x+w, y+r)
            .line(x+w, y+h-r).bend(x+w, y+h, x+w-r, y+h)
            .bend(x+w*0.5, y+h+0.25, x+r, y+h).bend(x, y+h, x, y+h-r)
            .line(x, y+r).bend(x, y, x+r, y).finish(width, fill: fill)
    }

    func tick() { move(7, 12.3).line(10.6, 15.7).bend(13.2, 12, 17.2, 8.6).finish(2.5) }

    func write(_ name: String, mirrored: Bool = false) throws {
        let pixels = canvas.data!.assumingMemoryBound(to: UInt8.self)
        let original = Array(UnsafeBufferPointer(start: pixels, count: side * side * 4))
        var seed: UInt64 = 701
        func grain() -> Double {
            seed = seed &* 6364136223846793005 &+ 1
            return Double(seed >> 48) / 65535
        }
        for y in 0..<side {
            for x in 0..<side {
                let dx = min(side-1, max(0, x + Int((grain()*2.7-1.35).rounded())))
                let dy = min(side-1, max(0, y + Int((grain()*2.7-1.35).rounded())))
                let dest = (y * side + (mirrored ? side - 1 - x : x)) * 4
                let opacity = 1 - pow(grain(), 4) * 0.18
                for c in 0..<4 {
                    let plain = Double(original[(y * side + x) * 4 + c])
                    let rough = Double(original[(dy * side + dx) * 4 + c])
                    pixels[dest+c] = UInt8(((plain * 0.35 + rough * 0.65) * opacity).rounded())
                }
            }
        }
        let url = output.appendingPathComponent("picnic-" + name + ".png")
        let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, canvas.makeImage()!, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    }
}

func draw(_ name: String, mirrored: Bool = false, _ paint: (Pencil) -> Void) throws {
    let p = Pencil()
    paint(p)
    try p.write(name, mirrored: mirrored)
}

// The same master stroke serves both directions, including the grain.
for left in [false, true] {
    try draw(left ? "stepLeft" : "stepRight", mirrored: left) { p in
        p.move(3.8, 12.3).bend(10.1, 11.6, 19.5, 12).finish(2.9)
        p.move(13.1, 5.7).bend(16.7, 8.3, 20.1, 12).bend(17, 14.7, 13.4, 18.6).finish(3.1)
    }
    try draw(left ? "prev" : "next", mirrored: left) { p in
        p.move(8.4, 4.7).bend(12.1, 7.6, 15.6, 11.9).bend(11.9, 15.3, 8.6, 19.2).finish(3.4)
    }
}
try draw("expand") { p in p.move(4.5, 8.5).bend(8.1, 11.3, 12, 15.5).line(19.2, 8.7).finish(3.3) }
try draw("more") { p in p.loop(); p.dot(7.2, 12, 1.45); p.dot(12, 11.8, 1.5); p.dot(16.8, 12, 1.4) }
try draw("radio") { $0.loop() }
try draw("done") { p in p.loop(); p.tick() }
try draw("missing") { p in p.loop(); p.move(7.7, 12.3).line(16.1, 11.9).finish(2.5) }
try draw("info") { p in
    p.loop(); p.dot(12, 7.8, 1.45); p.move(10.5, 11.6).line(12.3, 11.4).line(12, 16.5).finish(2.3)
}
try draw("alert") { p in
    p.move(10, 4.1).bend(12, 1.1, 14.1, 4.4).line(21.3, 17.6).bend(23, 20.8, 19.3, 20.7)
        .line(4.3, 20.7).bend(0.9, 20.7, 2.9, 17).line(10, 4.1).finish(2.1)
    p.move(12, 8.4).line(12.1, 13).finish(2.4); p.dot(12.1, 16.8, 1.35)
}
try draw("pause") { p in
    p.loop(); p.move(9.5, 8.5).line(9.4, 15.7).finish(2.65); p.move(14.7, 8.2).line(14.6, 15.5).finish(2.65)
}
try draw("play") { p in p.loop(); p.move(10, 8.2).line(16, 12).line(9.9, 15.9).finish(1.3, fill: ink) }
try draw("skip") { p in
    p.move(5, 5.2).line(15, 12.2).line(5.2, 18.9).line(5, 5.2).finish(2.4)
    p.move(19, 5.7).line(18.8, 18.5).finish(2.6)
}
try draw("turn") { p in
    p.move(4, 4.7).bend(3.5, 15.4, 9, 15.1).line(20, 15).finish(2.5)
    p.move(15, 10).line(20.2, 15).line(15.1, 19.9).finish(2.6)
}
try draw("infinite") { p in
    p.move(12, 12).bend(2.4, 0, 2.3, 12).bend(2.2, 23, 12, 12).bend(22, 0, 21.6, 12)
        .bend(21.3, 23.1, 12, 12).finish(2.6)
}
try draw("seal") { p in
    p.move(9, 4).bend(12, 0, 15, 4).bend(21, 3, 20, 9).bend(24, 12, 20, 15)
        .bend(21, 21, 15, 20).bend(12, 24, 9, 20).bend(3, 21, 4, 15)
        .bend(0, 12, 4, 9).bend(3, 3, 9, 4).finish(1.9)
    p.tick()
}
try draw("signal") { p in
    p.dot(12, 17.9, 1.8)
    p.move(8.6, 14).bend(12, 10.8, 15.6, 14).finish(2.3)
    p.move(5.5, 10.8).bend(12, 4.9, 18.6, 10.9).finish(2.3)
    p.move(2.5, 7.5).bend(12, -0.5, 21.6, 7.5).finish(2.3)
}
try draw("offline") { p in
    p.move(2.5, 7.6).bend(11.7, -0.5, 21.5, 7.6).finish(2.2)
    p.move(5.5, 11).bend(11.9, 5, 18.4, 10.8).finish(2.2)
    p.dot(12, 17.9, 1.8); p.move(4.5, 3).line(20, 20.9).finish(2.4)
}
try draw("cellular") { p in
    p.dot(12, 10.8, 2.4); p.move(12, 11).line(12.2, 20.6).finish(2.4)
    p.move(7.7, 6.8).bend(4.7, 10.7, 7.7, 14.7).finish(2)
    p.move(16.3, 6.8).bend(19.2, 10.6, 16.3, 14.7).finish(2)
    p.move(4.7, 3.8).bend(-0.7, 10.5, 4.5, 17.7).finish(2)
    p.move(19.3, 3.8).bend(24.8, 11, 19.4, 17.7).finish(2)
}
try draw("finger") { p in
    p.move(3.1, 12).bend(3, 2.5, 12, 2.6).bend(20.8, 2.7, 21, 12).finish(2)
    p.move(4.9, 17.5).bend(6.7, 15.5, 6.8, 11).bend(7.4, 6.2, 12, 6.4)
        .bend(17.5, 6.3, 17.4, 12).bend(17.9, 16, 20, 17.3).finish(2)
    p.move(8.2, 20.2).bend(10.4, 16, 10.4, 12).bend(12, 8, 13.7, 12)
        .bend(13.8, 17.2, 16.1, 20).finish(2)
    p.move(12, 18).line(12.3, 21.2).finish(1.8)
}

// Small full-colour stickers. Leave room at the edges for the pencil texture.
for pinned in [false, true] {
    try draw(pinned ? "pinActive" : "pin") { p in
        p.move(9.3, 14.8).line(3.4, 20.9).finish(2.1)
        p.move(4.2, 10.2).bend(6.2, 7.3, 9.4, 8.4).line(13.4, 4.9)
            .bend(12, 2.5, 14.5, 2.4).bend(19.2, 4.6, 21.6, 9.5)
            .bend(21.7, 12, 19, 10.7).line(15.6, 14.7).bend(16.2, 18.1, 13.6, 20)
            .bend(7.8, 15.9, 4.2, 10.2).finish(1.8, fill: pinned ? peach : paper)
        if pinned { p.move(12.1, 9.8).line(14.6, 7.7).finish(1.7, stroke: paper) }
    }
}
try draw("key") { p in
    p.move(9.3, 11.7).bend(6.6, 2.4, 15.7, 2.3).bend(22, 2.9, 21.6, 9.3)
        .bend(20.9, 16.7, 13, 15).line(7.3, 21.6).line(2.6, 21.3).line(2.4, 17.2)
        .line(5.6, 17).line(5.6, 14.6).line(9.3, 11.7).finish(fill: gold)
    p.dot(16, 7.9, 2.6); p.dot(16, 7.9, 1.2, paper)
}
try draw("face") { p in
    for _ in 0..<4 {
        p.move(2.3, 7).bend(1.6, 1.4, 7.1, 2.4).finish(2.1)
        p.canvas.translateBy(x: 24, y: 0)
        p.canvas.rotate(by: .pi/2)
    }
    p.move(4.4, 14.1).bend(5.5, 5.1, 12, 5.2).bend(18.8, 5, 19.7, 14.1)
        .bend(20.6, 19.5, 12, 19).bend(3.6, 19.6, 4.4, 14.1).finish(1.5, fill: paper)
    p.dot(9.3, 11.7, 1.1); p.dot(14.9, 11.6, 1.1)
    p.dot(7.5, 14, 1.2, peach); p.dot(16.6, 14, 1.2, peach)
    p.move(10.6, 14.3).bend(12, 16.6, 13.4, 14.2).finish(1.3)
}
try draw("mic") { p in
    p.move(7.6, 7.2).bend(7.6, 2.2, 12.2, 2.2).bend(16.6, 2.3, 16.4, 7)
        .line(16.3, 10).bend(16.2, 14.2, 12, 14.2).bend(7.5, 14.1, 7.6, 10).finish(fill: peach)
    p.move(8, 7.5).line(10.3, 7.6).finish(1.5)
    p.move(4.3, 10.4).bend(4.8, 17.6, 12, 17.5).bend(19.3, 17.4, 19.7, 10.5).finish(2.1)
    p.move(12, 17.6).line(12, 21).move(8.2, 21.4).line(16, 21.1).finish(2)
}
try draw("globe") { p in
    p.loop(blue, width: 1.8)
    p.move(11.8, 2.6).bend(3.6, 11.2, 12, 21.2).bend(20, 11, 11.8, 2.6).finish(1.6)
    p.move(3.1, 10.9).bend(11, 13.5, 20.8, 10.9).finish(1.6)
    p.dot(18.9, 5.5, 3.5); p.dot(18.9, 5.5, 2.1, gold)
}
try draw("chat") { p in
    p.move(5.9, 17).bend(-4, 6.1, 10.4, 3.9).bend(22, 2.6, 21.6, 11.4)
        .bend(21.6, 19.6, 10.3, 18.4).line(4.3, 21.3).line(5.9, 17).finish(fill: leaf)
    p.dot(8.6, 10.5, 1.25); p.dot(15.2, 10.5, 1.25)
    p.move(10.6, 13).bend(12, 15.2, 13.6, 13).finish(1.4)
}
try draw("qr") { p in
    p.tile(2.5, 2.6, 19, 19, blue)
    for (x, y) in [(5.6, 5.7), (13.6, 5.6), (5.7, 13.5)] {
        p.tile(x, y, 4.8, 4.8, paper)
    }
    p.move(13.6, 13.5).line(16, 13.5).line(16, 16).line(18.4, 16).finish()
    p.dot(13.7, 18.3, 1)
}
try draw("cash") { p in
    p.tile(2, 5.1, 20, 14, leaf)
    p.dot(12, 12.1, 4.6); p.dot(12, 12.1, 3.1, gold)
    p.dot(5.4, 12, 1); p.dot(18.7, 12, 1)
}
try draw("credit") { p in
    p.tile(2, 4.8, 20, 14.5, lilac)
    p.move(2.4, 9.3).bend(11.4, 9.6, 21.5, 9.1).finish(2.7)
    p.move(5.5, 15.4).line(9.8, 15.2).finish(1.7)
    p.dot(17.9, 16.6, 4.7); p.dot(17.9, 16.6, 3.3, gold)
}
try draw("duplicate") { p in
    p.tile(2.8, 2.4, 13.3, 15.1, blue); p.tile(7.9, 6.5, 13.3, 15, paper)
    p.move(11.3, 12.1).line(17.6, 11.9).move(11.3, 16).line(15, 16).finish(1.6)
}
try draw("bookmark") { p in
    p.move(5.8, 21).line(5.6, 5.2).bend(5.4, 2.6, 8.2, 2.6).line(16.3, 2.4)
        .bend(18.6, 2.4, 18.5, 5).line(18.4, 21.4).line(12, 16.3).line(5.8, 21).finish(fill: peach)
    p.move(10, 7).line(14, 7).finish(1.8, stroke: paper)
}
try draw("grid") { p in
    p.tile(2.5, 2.5, 8, 8, gold); p.tile(13.7, 2.8, 7.6, 7.6, peach)
    p.tile(2.6, 13.6, 7.9, 7.9, leaf); p.tile(13.6, 13.4, 7.9, 8, blue)
}
for available in [true, false] {
    try draw(available ? "cloudDone" : "cloudOff") { p in
        p.move(6, 18.6).bend(-2, 15.9, 4.4, 9.3).bend(6.6, 8.2, 7.2, 8.9)
            .bend(10, -1, 17, 6.6).line(17.9, 9.1).bend(25.4, 12.3, 20, 18.3)
            .bend(16.6, 19.7, 6, 18.6).finish(fill: available ? blue : paper)
        if available {
            p.move(8.8, 13).line(11.3, 15.4).line(15.5, 10.5).finish(2.1)
        } else {
            p.move(4.2, 3.1).line(19.8, 21).finish(2.4)
        }
    }
}
try draw("transfer") { p in
    for fill in [gold, blue] {
        p.move(4.6, 6.2).line(14, 6).line(14.1, 2.8).bend(15, 1.7, 21.6, 8.1)
            .bend(21.8, 9.1, 14.2, 13.4).line(14, 10.5).line(4.8, 10.8)
            .bend(1.3, 8.7, 4.6, 6.2).finish(1.6, fill: fill)
        p.canvas.translateBy(x: 24, y: 24)
        p.canvas.rotate(by: .pi)
    }
}
try draw("shield") { p in
    p.move(12, 2.1).bend(7.1, 5.3, 3.7, 5.6).bend(2.9, 17.3, 12, 21.8)
        .bend(21.5, 17.8, 20.3, 5.5).bend(15.9, 5, 12, 2.1).finish(fill: leaf)
    p.move(8.2, 11.6).line(11.1, 14.6).line(16, 9.3).finish(2.2)
}
try draw("refresh") { p in
    p.move(20.7, 10).bend(18.9, 3, 11.7, 3.3).bend(2.7, 3.4, 3, 12.5)
        .bend(3.7, 21.8, 12.8, 20.9).bend(17.6, 20.4, 20.1, 16.2).finish(2.5)
    p.move(14.3, 10.6).line(21, 10.5).line(20.8, 4.3).finish(2.6)
}
try draw("restore") { p in
    p.move(9, 3.8).line(2.6, 10).line(8.6, 15.9).finish(2.6)
    p.move(3, 10).bend(10, 9.4, 14.3, 9.8).bend(21.6, 10.2, 20.6, 19.4).finish(2.5)
}

// Category marks are recognisable by silhouette, even alongside related categories.
try draw("bus") { p in
    p.tile(2.1, 4.8, 19.8, 13.6, gold)
    p.tile(4.7, 7.1, 14.6, 6.4, paper, width: 1.4)
    p.move(12, 7.2).line(12.1, 13.5).finish(1.4)
    p.dot(7, 10.1, 0.8); p.dot(9.8, 10.1, 0.8)
    p.move(15.8, 7.8).line(13.4, 12.8).line(15, 12.9).line(17.6, 7.8).finish(0, fill: blue)
    for x: CGFloat in [6.6, 17.4] {
        p.dot(x, 18.4, 3.1); p.dot(x, 18.4, 1.45, paper)
    }
}
try draw("tax") { p in
    p.tile(4.1, 2.5, 15.7, 19, paper)
    p.move(7.6, 6.5).line(15.8, 6.4).finish(1.8)
    p.dot(9, 11.2, 2, peach); p.dot(15.2, 17.3, 2, peach)
    p.move(15.1, 10.8).line(9.1, 17.5).finish(2.1)
}
try draw("receipt") { p in
    p.tile(3.3, 3.2, 14.9, 17.7, paper)
    p.move(6.8, 7.6).line(14.2, 7.5).move(6.8, 11.3).line(11.2, 11.2).finish(1.7)
    p.dot(16.7, 16.2, 6); p.dot(16.7, 16.2, 4.5, leaf)
    p.move(14.2, 16.2).line(16, 18.2).line(19, 14.4).finish(1.7)
}
try draw("claim") { p in
    p.move(12, 2.1).bend(7.1, 5.3, 3.7, 5.6).bend(2.9, 17.3, 12, 21.8)
        .bend(21.5, 17.8, 20.3, 5.5).bend(15.9, 5, 12, 2.1).finish(fill: paper)
    p.move(12, 8.6).line(12.2, 14.9).move(9, 11.9).line(15.4, 11.7).finish(3.2, stroke: 0xF67560)
}
try draw("packet") { p in
    p.tile(4.7, 2, 14.6, 20, 0xF67560)
    p.move(4.9, 6.6).bend(11.8, 13.5, 19.1, 6.6).finish(1.5)
    p.dot(12, 10.6, 4.1); p.dot(12, 10.6, 2.7, gold)
    p.move(9.3, 18).line(14.6, 17.9).finish(1.5, stroke: gold)
}
try draw("tag") { p in
    p.move(2.3, 12.6).line(12.5, 2.8).bend(13.7, 1.8, 20.2, 3.4)
        .bend(22.4, 10.7, 21, 11.7).line(11.6, 21.2).bend(10.4, 22.2, 9, 21)
        .line(2.6, 14.9).bend(1.5, 13.8, 2.3, 12.6).finish(fill: blue)
    p.dot(16.8, 7.1, 2.3); p.dot(16.8, 7.1, 1, paper)
    p.move(7.1, 13.1).line(11, 16.6).move(10.6, 11.3).line(13.4, 13.8).finish(1.6)
}
try draw("medal") { p in
    p.move(3.9, 2.7).line(9.3, 2.5).line(14.7, 10.9).line(9.8, 13.3).finish(fill: peach)
    p.move(14.4, 2.6).line(20.2, 2.4).line(14.1, 13.3).line(9.4, 11.3).finish(fill: blue)
    p.dot(12, 15, 7.3); p.dot(12, 15, 5.6, gold)
    p.dot(9.7, 14.3, 0.9); p.dot(14.5, 14.3, 0.9)
    p.move(10.6, 16.7).bend(12, 18.4, 13.5, 16.6).finish(1.4)
}
try draw("goldHeart") { p in
    p.move(12, 7.5).bend(16, 0.5, 20.8, 6.4).bend(24.7, 13.5, 12, 21.2)
        .bend(-0.9, 14, 3.1, 6.7).bend(7.4, 0.4, 12, 7.5).finish(fill: gold)
    p.move(6.1, 9.8).bend(6.2, 7.8, 8, 7.8).finish(1.8, stroke: paper)
    p.dot(10, 13.1, 1); p.dot(14.4, 13, 1)
}
try draw("growth") { p in
    p.move(12, 12).line(12.6, 7.2).finish()
    p.move(12.3, 8.7).bend(11.6, 2.3, 20.5, 2.3).bend(20.4, 9.7, 12.3, 8.7).finish(1.5, fill: leaf)
    p.move(12, 9.7).bend(5.4, 11.4, 3.5, 5).bend(10.5, 3.9, 12, 9.7).finish(1.5, fill: leaf)
    p.tile(4.5, 16.8, 15, 4.7, gold)
    p.tile(5.9, 12.2, 14.8, 4.4, gold)
    p.move(10.3, 12.9).line(10.4, 15.4).move(8.9, 17.5).line(8.7, 20.4).finish(1.4, stroke: paper)
}
