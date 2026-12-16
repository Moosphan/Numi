import SwiftUI
import NumiCore

struct WishPlant: View {
    let kind: Int
    let phase: Int
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduce

    static func phase(_ wish: Wish) -> Int {
        let fraction = Double(wish.saved?.minorUnits ?? 0) / Double(max(1, wish.amount.minorUnits))
        return [0.1, 0.25, 0.5, 0.75, 1].filter { fraction >= $0 }.count
    }

    var body: some View {
        let height = size * (0.14 + Double(phase) * 0.09)
        ZStack(alignment: .bottom) {
            if phase > 0 {
                Capsule().fill(NumiColor.pupLeaf).frame(width: size * 0.055, height: height)
                    .offset(y: -size * 0.18)
                ForEach(0..<min(phase + 1, 5), id: \.self) { i in
                    let side: CGFloat = i.isMultiple(of: 2) ? 1 : -1
                    Ellipse().fill(NumiColor.pupLeaf).overlay(Ellipse().stroke(NumiColor.pupInk, lineWidth: 1))
                        .frame(width: size * 0.28, height: size * 0.13)
                        .rotationEffect(.degrees(-side * 36))
                        .offset(x: side * size * 0.12, y: -size * (0.25 + Double(i) * 0.075))
                }
            }
            if phase >= 4 {
                PicnicIcon(name: phase == 4 ? "flower" : ["orange", "sticker7", "sun", "goldHeart", "flower"][kind],
                           size: size * 0.40).offset(y: -size * 0.58)
            }
            RoundedRectangle(cornerRadius: size * 0.06).fill(NumiColor.pupBlush)
                .overlay(RoundedRectangle(cornerRadius: size * 0.06).stroke(NumiColor.pupInk, lineWidth: 1))
                .frame(width: size * 0.42, height: size * 0.24)
                .overlay(PicnicIcon(name: "heart", size: size * 0.17))
        }.frame(width: size, height: size, alignment: .bottom)
            .animation(NumiMotion.feedback(reduce: reduce), value: phase)
            .accessibilityLabel(NumiLocalized.string("plant." + String(phase)))
    }
}

struct WishGarden: View {
    let diary: GrowthDiary
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    var body: some View {
        if privacy.isHidden {
            Text(NumiLocalized.string("wish.private"))
        } else {
            let growing = diary.facts.wishes.filter { !$0.purchased }
            Text(NumiLocalized.string("grow.plantHelp")).font(NumiFont.bodySmall)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 128))], spacing: 12) {
                ForEach(growing) { wish in
                    let phase = WishPlant.phase(wish)
                    VStack {
                        WishPlant(kind: GrowthDiary.plant(for: wish), phase: phase, size: 96)
                        Text(wish.name).font(NumiFont.bodyStrong).lineLimit(2)
                        Text(NumiLocalized.string("plant." + String(phase))).font(NumiFont.caption)
                    }.frame(maxWidth: .infinity).padding(12).numiCard()
                }
            }
            if !diary.journal.keepsakes.isEmpty {
                Text(NumiLocalized.string("grow.keepsakes")).numiSectionHeading()
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 76))]) {
                    ForEach(diary.journal.keepsakes.keys.sorted(by: { $0.uuidString < $1.uuidString }), id: \.self) { id in
                        WishPlant(kind: diary.journal.keepsakes[id] ?? 4, phase: 5, size: 72)
                    }
                }
            }
        }
    }
}
