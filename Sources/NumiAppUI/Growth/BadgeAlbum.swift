import SwiftUI
import NumiCore

enum GrowthArt {
    static let stamps = ["seal", "orange", "goldHeart", "sun", "sticker28", "cup"]
    static let charms = ["flower", "case", "pen", "sticker9", "sticker27", "medal"]
    static let icons = [
        "hello":"sticker28", "three":"sticker0", "seven":"flower", "month":"moon",
        "hundred":"growth", "seasons":"globe", "return":"heart", "pause":"scene3", "picnic":"flower",
        "pages":"pen", "journal":"receipt", "library":"sticker11", "sprout":"orange", "maple":"sticker18",
        "forest":"sticker7", "weekend":"sun", "quarter":"clock", "calendar":"sticker30",
        "bean":"sticker15", "jar":"sticker26", "dream":"goldHeart", "garden":"sticker23",
        "balance":"cash", "shield":"sticker19", "light":"sticker30", "graduate":"cup", "review":"seal",
        "cycle":"music", "refund":"claim", "anniversary":"medal", "spring":"packet",
        "time":"sticker20", "world":"bus", "paint":"lipstick", "reunion":"sticker12", "post":"chat"
    ]
}

private struct Rosette: Shape {
    let scallops: Int
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for i in 0...180 {
            let a = Double(i) * .pi / 90
            let r = min(rect.width, rect.height) * (0.46 + 0.029 * cos(a * Double(scallops)) + 0.008 * sin(a * 3))
            let point = CGPoint(x: rect.midX + r * cos(a), y: rect.midY + r * sin(a))
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

/// A stitched edge, individual illustrated center and paired ribbons.
struct BadgeArt: View {
    let id: String
    let size: CGFloat
    var locked = false
    var mystery = false
    var body: some View {
        let index = GrowthBadge.all.firstIndex { $0.id == id } ?? 0
        let edge = Rosette(scallops: 9 + index % 6)
        let palette = [NumiColor.passGold, NumiColor.pupLeaf, NumiColor.pupBlush, NumiColor.pupOrange]
        let fill = locked ? NumiColor.surfaceCardSubtle : palette[index % palette.count]
        let ink = locked ? NumiColor.textTertiary : NumiColor.pupInk
        ZStack {
            ForEach([-1, 1], id: \.self) { side in
                RoundedRectangle(cornerRadius: 2).fill(fill)
                    .overlay(RoundedRectangle(cornerRadius: 2).stroke(ink, lineWidth: size / 60))
                    .frame(width: size * 0.21, height: size * 0.35)
                    .rotationEffect(.degrees(-Double(side) * 18))
                    .offset(x: CGFloat(side) * size * 0.14, y: size * 0.29)
            }
            ZStack {
                edge.fill(fill).overlay(edge.stroke(ink, lineWidth: size / 46))
                Circle().fill(locked ? NumiColor.surfaceCard : NumiColor.pupCream)
                    .padding(size * 0.105)
                Circle().stroke(ink, style: StrokeStyle(lineWidth: size / 80, lineCap: .round, dash: [size / 34, size / 25]))
                    .padding(size * 0.077)
                if mystery { Text("?").font(NumiFont.rounded(size: size * 0.36, weight: .bold)) }
                else {
                    Group {
                        if id == "picnic" {
                            HStack(spacing: -size * 0.07) {
                                ForEach(-1...1, id: \.self) { index in
                                    PicnicIcon(name: "flower", size: size * 0.22)
                                        .offset(y: index == 0 ? -size * 0.09 : size * 0.04)
                                }
                            }
                        } else {
                            PicnicIcon(name: GrowthArt.icons[id] ?? "medal", size: size * (id == "pause" ? 0.61 : 0.48))
                        }
                    }.foregroundStyle(ink).saturation(locked ? 0 : 1).opacity(locked ? 0.54 : 1)
                }
            }.frame(width: size * 0.88, height: size * 0.88).offset(y: -size * 0.05)
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

struct BadgeAlbum: View {
    let model: GrowthCoordinator
    let diary: GrowthDiary
    @State private var selected: GrowthBadge?

    var body: some View {
        Text(NumiLocalized.string("grow.pinHelp")).font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 94), spacing: 10)], spacing: 12) {
            ForEach(GrowthBadge.all) { badge in
                let locked = diary.journal.awards[badge.id] == nil
                let secret = badge.secret && locked
                Button { selected = badge } label: {
                    VStack(spacing: 6) {
                        BadgeArt(id: badge.id, size: 74, locked: locked, mystery: secret)
                        Text(NumiLocalized.string(secret ? "grow.secret" : "badge." + badge.id))
                            .font(NumiFont.bodySmall).multilineTextAlignment(.center)
                        if locked && !secret {
                            Text("\(diary.progress[badge.id] ?? 0) / \(badge.target)").font(NumiFont.caption)
                        } else {
                            Text(NumiLocalized.string(locked ? "grow.clue" : "grow.earned"))
                                .font(NumiFont.caption).foregroundStyle(NumiColor.accentDeep)
                        }
                    }.frame(maxWidth: .infinity, minHeight: 140).padding(4).numiCard()
                        .overlay(alignment: .topTrailing) {
                            if diary.journal.pins.contains(badge.id) { PicnicIcon(name: "pinActive", size: 18).padding(4) }
                        }
                }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("badge." + badge.id)
            }
        }
        .numiSheet(item: $selected) { badge in BadgeDetail(model: model, badge: badge) }
        .onAppear {
            if let id = model.unlocked {
                selected = GrowthBadge.all.first { $0.id == id }
                model.acknowledge()
            }
        }
    }
}

private struct BadgeDetail: View {
    let model: GrowthCoordinator
    let badge: GrowthBadge
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dismiss) private var dismiss
    @State private var appeared = false
    @State private var sharing = false
    var body: some View {
        if let diary = model.diary {
            let earned = diary.journal.awards[badge.id]
            let secret = badge.secret && earned == nil
            let pinned = diary.journal.pins.contains(badge.id)
            ScrollView {
                VStack(spacing: 16) {
                    BadgeArt(id: badge.id, size: 154, locked: earned == nil, mystery: secret)
                        .scaleEffect(appeared || reduce ? 1 : 0.45)
                        .rotationEffect(.degrees(appeared || reduce ? 0 : -20))
                    Text(NumiLocalized.string(secret ? "grow.secret" : "badge." + badge.id)).font(NumiFont.title)
                    Text(NumiLocalized.string("story." + badge.id)).font(NumiFont.body)
                    if let earned {
                        Text(earned.formatted(date: .long, time: .omitted)).font(NumiFont.bodySmall)
                        Button(NumiLocalized.string(pinned ? "grow.unpin" : "grow.pin")) { model.send(.pin(badge.id)) }
                            .buttonStyle(NumiActionStyle()).accessibilityIdentifier("growth.pin")
                            .disabled(!pinned && diary.journal.pins.count >= 3)
                        #if os(iOS)
                        Button(NumiLocalized.string("grow.preview")) { sharing = true }
                            .buttonStyle(NumiActionStyle(primary: false)).accessibilityIdentifier("growth.preview")
                            .numiSheet(isPresented: $sharing) { BadgeShare(badge: badge) }
                        #endif
                    } else if !secret {
                        Text("\(diary.progress[badge.id] ?? 0) / \(badge.target)").font(NumiFont.bodyStrong)
                    }
                    Button(NumiLocalized.string("common.close")) { dismiss() }
                        .buttonStyle(NumiPressStyle()).frame(minHeight: 44).accessibilityIdentifier("badge.close")
                }.multilineTextAlignment(.center).padding(24)
            }.presentationDetents([.large]).onAppear {
                withAnimation(NumiMotion.feedback(reduce: reduce)) { appeared = true }
            }
        }
    }
}

#if os(iOS)
private struct BadgeShare: View {
    let badge: GrowthBadge
    @State private var image: Image?
    @Environment(\.dismiss) private var dismiss
    private var card: some View {
        VStack(spacing: 20) {
            Text("NUMI").font(NumiFont.bodyStrong).foregroundStyle(NumiColor.accentDeep)
            BadgeArt(id: badge.id, size: 172)
            Text(NumiLocalized.string("badge." + badge.id)).font(NumiFont.title)
            Text(NumiLocalized.string("story." + badge.id)).font(NumiFont.body)
            PicnicArt.image("scene0").resizable().scaledToFit().frame(width: 100)
        }.multilineTextAlignment(.center).foregroundStyle(NumiColor.textPrimary)
            .frame(maxWidth: .infinity).padding(24).numiCard().padding(16).background(NumiColor.surfacePage)
    }
    var body: some View {
        ScrollView {
            HStack {
                Spacer()
                Button { dismiss() } label: {
                    PicnicIcon(name: "close", size: 18).frame(width: 44, height: 44)
                }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("preview.close")
                    .accessibilityLabel(NumiLocalized.string("common.close"))
            }.padding(.horizontal, 16)
            card
            if let image {
                ShareLink(item: image, preview: SharePreview(NumiLocalized.string("common.share"), image: image)) {
                    Label(NumiLocalized.string("common.share"), picnicSymbol: "square.and.arrow.up")
                }.buttonStyle(NumiActionStyle()).padding(.horizontal, 16).accessibilityIdentifier("badge.share")
            }
        }.task { @MainActor in
            let renderer = ImageRenderer(content: card.frame(width: 380).dynamicTypeSize(.large))
            renderer.scale = 3
            image = renderer.uiImage.map { Image(uiImage: $0) }
        }
    }
}
#endif
