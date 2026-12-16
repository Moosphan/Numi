import SwiftUI
import NumiCore

enum GrowthArt {
    static let stamps = ["seal", "orange", "goldHeart", "sun", "sticker28", "cup"]
    static let charms = ["flower", "case", "pen", "sticker9", "sticker27", "medal"]
    static func badge(_ id: String) -> String { "badge-" + id }
}

struct BadgeArt: View {
    let id: String
    let size: CGFloat
    var locked = false
    var mystery = false

    var body: some View {
        Group {
            if mystery {
                Circle().fill(NumiColor.surfaceCardSubtle)
                    .overlay(Circle().stroke(NumiColor.strongStroke, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])))
                    .overlay(Text("?").font(NumiFont.rounded(size: size * 0.4, weight: .bold)))
                    .padding(size * 0.08)
            } else {
                PicnicIcon(name: GrowthArt.badge(id), size: size)
                    .saturation(locked ? 0 : 1).opacity(locked ? 0.48 : 1)
            }
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

struct BadgeAlbum: View {
    let model: GrowthCoordinator
    let diary: GrowthDiary
    let select: (GrowthBadge) -> Void
    @State private var filter = "allBadges"
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let badges = GrowthBadge.all.filter { badge in
            filter == "allBadges" || (diary.journal.awards[badge.id] != nil) == (filter == "earned")
        }
        NumiTabs(selection: $filter, values: ["allBadges", "earned", "inProgress"], prefix: "badge.filter.") {
            NumiLocalized.string("grow." + $0)
        }
        Text(NumiLocalized.string("grow.pinHelp")).font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
        if badges.isEmpty {
            Text(NumiLocalized.string(filter == "earned" ? "grow.noBadges" : "grow.allEarned"))
                .font(NumiFont.body).frame(maxWidth: .infinity).padding(.vertical, 40)
        }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 94), spacing: 10)], spacing: 12) {
            ForEach(badges) { badge in
                let locked = diary.journal.awards[badge.id] == nil
                let secret = badge.secret && locked
                let pinned = diary.journal.pins.contains(badge.id)
                Button { select(badge) } label: {
                    VStack(spacing: 6) {
                        BadgeArt(id: badge.id, size: 74, locked: locked, mystery: secret)
                        Text(NumiLocalized.string(secret ? "grow.secret" : "badge." + badge.id))
                            .font(NumiFont.bodySmall).multilineTextAlignment(.center)
                        if locked && !secret {
                            Text("\(diary.progress[badge.id] ?? 0) / \(badge.target)").font(NumiFont.caption)
                        } else {
                            Text(NumiLocalized.string(locked ? "grow.clue" : (pinned ? "grow.pinned" : "grow.earned")))
                                .font(NumiFont.caption).foregroundStyle(NumiColor.accentDeep)
                        }
                    }.frame(maxWidth: .infinity, minHeight: 140).padding(4).numiCard()
                        .overlay(alignment: .topTrailing) {
                            if pinned { PicnicIcon(name: "pinActive", size: 18).padding(4) }
                        }
                }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("badge." + badge.id)
            }
        }
        .animation(NumiMotion.feedback(reduce: reduce), value: filter)
        .onAppear {
            if let id = model.unlocked, let badge = GrowthBadge.all.first(where: { $0.id == id }) {
                select(badge)
                model.acknowledge()
            }
        }
    }
}

struct BadgeDetail: View {
    let model: GrowthCoordinator
    let badge: GrowthBadge
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var appeared = false
    @State private var sharing = false
    @State private var replacing = false
    var body: some View {
        if let diary = model.diary {
            let earned = diary.journal.awards[badge.id]
            let secret = badge.secret && earned == nil
            let pinned = diary.journal.pins.contains(badge.id)
            VStack(spacing: 12) {
                BadgeArt(id: badge.id, size: 152, locked: earned == nil, mystery: secret)
                    .scaleEffect(appeared || reduce ? 1 : 0.65)
                    .rotationEffect(.degrees(appeared || reduce ? 0 : -14))
                    .shadow(color: NumiColor.pupInk.opacity(0.18), radius: 3, y: 4)
                Text(NumiLocalized.string(secret ? "grow.secret" : "badge." + badge.id))
                    .font(NumiFont.title).numiSectionHeading()
                Text(NumiLocalized.string("story." + badge.id)).font(NumiFont.body)
                if let earned {
                    Text(earned.formatted(date: .long, time: .omitted))
                        .font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                    let full = diary.journal.pins.count == GrowthJournal.pinLimit
                    if replacing && full && !pinned {
                        replacements(diary.journal.pins)
                    } else {
                        ViewThatFits(in: .horizontal) {
                            HStack { actions(pinned: pinned, full: full).fixedSize(horizontal: true, vertical: false) }
                            VStack { actions(pinned: pinned, full: full) }
                        }.padding(.top, 6)
                    }
                } else if !secret {
                    Text("\(diary.progress[badge.id] ?? 0) / \(badge.target)").font(NumiFont.bodyStrong)
                }
            }.multilineTextAlignment(.center).padding(24)
                .padding(.top, 4)
                .animation(NumiMotion.feedback(reduce: reduce), value: pinned)
                .sensoryFeedback(.selection, trigger: pinned) { _, _ in !reduce }
                .onAppear { withAnimation(NumiMotion.feedback(reduce: reduce)) { appeared = true } }
                #if os(iOS)
                .numiSheet(isPresented: $sharing) { BadgeShare(badge: badge) }
                #endif
        }
    }

    @MainActor @ViewBuilder private func replacements(_ pins: [String]) -> some View {
        Text(NumiLocalized.string("grow.replaceWhich")).font(NumiFont.bodyStrong)
        HStack(alignment: .top, spacing: 8) {
            ForEach(pins, id: \.self) { id in
                Button {
                    model.send(.replacePin(old: id, new: badge.id))
                    replacing = false
                } label: {
                    VStack(spacing: 4) {
                        BadgeArt(id: id, size: 58)
                        Text(NumiLocalized.string("badge." + id)).font(NumiFont.footnote)
                    }.frame(maxWidth: .infinity).contentShape(Rectangle())
                }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("growth.replace." + id)
            }
        }
        Button(NumiLocalized.string("common.cancel")) {
            withAnimation(NumiMotion.panel(reduce: reduce)) { replacing = false }
        }.buttonStyle(NumiPressStyle()).frame(minHeight: 44)
    }

    @MainActor @ViewBuilder private func actions(pinned: Bool, full: Bool) -> some View {
        let title = pinned ? "grow.unpin" : full ? "grow.replace" : "grow.pin"
        Button(NumiLocalized.string(title)) {
            if full && !pinned {
                withAnimation(NumiMotion.panel(reduce: reduce)) { replacing = true }
            } else { model.send(.pin(badge.id)) }
        }.buttonStyle(NumiActionStyle()).accessibilityIdentifier("growth.pin")
        #if os(iOS)
        Button(NumiLocalized.string("grow.preview")) { sharing = true }
            .buttonStyle(NumiActionStyle(primary: false)).accessibilityIdentifier("growth.preview")
        #endif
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
