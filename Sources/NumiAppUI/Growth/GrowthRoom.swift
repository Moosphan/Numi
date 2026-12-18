import SwiftUI
import NumiCore

struct GrowthRoom: View {
    let diary: GrowthDiary
    var decorate: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @State private var playing = false

    var body: some View {
        TimelineView(.everyMinute) { context in
            let mood = diary.mood(at: context.date, hidden: privacy.isHidden)
            let hour = diary.facts.calendar.component(.hour, from: context.date)
            VStack(alignment: .leading, spacing: 6) {
                Button { playing.toggle() } label: {
                    interior(mood: mood, hour: hour)
                }.buttonStyle(NumiPressStyle()).accessibilityLabel(NumiLocalized.string("grow.play"))
                    .accessibilityIdentifier("growth.room")
                HStack(spacing: 6) {
                    Text(NumiLocalized.string(playing ? "grow.playful" : "companion.mood." + mood.rawValue))
                        .font(NumiFont.bodySmall).fixedSize(horizontal: false, vertical: true)
                    if let decorate {
                        Spacer(minLength: 0)
                        Button(action: decorate) {
                            HStack(spacing: 3) {
                                PicnicIcon(name: "pen", size: 17)
                                Text(NumiLocalized.string("companion.decorate")).font(NumiFont.footnote)
                            }.frame(minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(NumiPressStyle()).layoutPriority(1)
                            .accessibilityIdentifier("growth.decorate")
                    }
                }.foregroundStyle(NumiColor.accentDeep).padding(.horizontal, 3)
            }
        }.task(id: playing) {
            guard playing else { return }
            do {
                try await Task.sleep(for: .seconds(3))
                playing = false
            } catch { }
        }
    }

    private func interior(mood: GrowthMood, hour: Int) -> some View {
        let items = diary.decorations
        let night = hour < 6 || hour >= 19
        return ZStack(alignment: .bottom) {
            NumiColor.sky
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 0) {
                    window(night: night, hour: hour).padding(.top, 15)
                    Spacer()
                    if items.contains(.season) { RoomArtwork(item: .season, diary: diary, size: 46) }
                    Spacer()
                    if items.contains(.medals) { RoomArtwork(item: .medals, diary: diary, size: 84).padding(.top, 17) }
                    else { Color.clear.frame(width: 84, height: 1) }
                }.padding(.horizontal, 15)
                Spacer()
                NumiColor.tabMark.frame(height: 48)
                    .overlay(alignment: .top) { Rectangle().fill(NumiColor.paperStroke).frame(height: 1) }
            }
            if items.contains(.blanket) {
                RoomArtwork(item: .blanket, diary: diary, size: 195).padding(.bottom, 6)
            } else {
                Ellipse().fill(NumiColor.pupInk.opacity(0.13)).frame(width: 148, height: 20).padding(.bottom, 14)
            }
            HStack(alignment: .bottom, spacing: -10) {
                if items.contains(.plant) { RoomArtwork(item: .plant, diary: diary, size: 61) }
                if items.contains(.cushion) { RoomArtwork(item: .cushion, diary: diary, size: 43).offset(y: 9) }
                Spacer(minLength: 0)
                if items.contains(.oranges) { RoomArtwork(item: .oranges, diary: diary, size: 43).offset(y: 10) }
                if items.contains(.lamp) {
                    RoomArtwork(item: .lamp, diary: diary, size: 65)
                        .background { if night { Circle().fill(NumiColor.passGold.opacity(0.24)).offset(y: -11) } }
                }
            }.padding(.horizontal, 9).padding(.bottom, 20)
            GrowthPortrait(mood: mood, playing: playing)
                .frame(maxWidth: 166, maxHeight: 120, alignment: .bottom)
                .overlay(alignment: .topTrailing) {
                    PicnicIcon(name: GrowthArt.charms[diary.journal.outfit], size: 26)
                        .rotationEffect(.degrees(9))
                }.padding(.bottom, 15)
        }.frame(height: 182).clipShape(NumiPaperShape(radius: 22))
            .overlay(NumiPaperShape(radius: 22).strokeBorder(NumiColor.paperStroke))
            .animation(NumiMotion.feedback(reduce: reduce), value: items)
    }

    private func window(night: Bool, hour: Int) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16).fill(NumiColor.surfaceCard)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(NumiColor.textPrimary, lineWidth: 1.6))
            Rectangle().fill(NumiColor.textSecondary).frame(width: 1.5)
            Rectangle().fill(NumiColor.textSecondary).frame(height: 1.5)
            PicnicIcon(name: night ? "moon" : (hour < 12 ? "sun" : "cloud"), size: 23).offset(x: -19, y: -14)
        }.frame(width: 78, height: 62)
            .overlay(alignment: .bottom) {
                if !privacy.isHidden {
                    HStack(spacing: 4) {
                        ForEach(diary.challenges) { goal in
                            PicnicIcon(name: "goldHeart", size: 17)
                                .saturation(goal.complete ? 1 : 0)
                                .opacity(goal.complete ? 1 : 0.32)
                                .scaleEffect(goal.complete ? 1.15 : 0.85)
                                .animation(NumiMotion.feedback(reduce: reduce), value: goal.complete)
                        }
                    }.padding(3).background(NumiPaper(fill: NumiColor.surfaceCard, radius: 8)).offset(y: 10)
                }
            }
    }
}

struct CollectionShelf: View {
    let diary: GrowthDiary
    let model: GrowthCoordinator
    @State private var section = "room"
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage(NumiCompanion.enabledKey) private var enabled = true

    var body: some View {
        if enabled { GrowthRoom(diary: diary) }
        NumiTabs(selection: $section, values: ["room", "charm", "stamp"], prefix: "growth.shelf.") {
            NumiLocalized.string("grow." + $0)
        }
        Group {
            if section == "room" { decorations }
            else { choices(section == "charm") }
        }.animation(NumiMotion.tab(reduce: reduce), value: section)
    }

    @MainActor private var decorations: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(NumiLocalized.string("companion.arrange")).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 94))], spacing: 10) {
                ForEach(RoomDecoration.allCases, id: \.self) { item in
                    let locked = diary.journal.highWater < item.days
                    let selected = diary.decorations.contains(item)
                    Button { model.send(.decorate(item)) } label: {
                        VStack(spacing: 3) {
                            RoomArtwork(item: item, diary: diary, size: 47)
                                .frame(height: 48).saturation(locked ? 0 : 1)
                            Text(NumiLocalized.string("companion.item." + item.rawValue)).font(NumiFont.bodySmall)
                            Text(locked ? NumiLocalized.string("grow.goalDays", item.days)
                                 : NumiLocalized.string(selected ? "companion.placed" : "companion.place"))
                                .font(NumiFont.caption).foregroundStyle(NumiColor.textSecondary)
                        }.multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 105).padding(.vertical, 4)
                            .background(NumiPaper(fill: selected ? NumiColor.tabMark : NumiColor.surfaceCard, strong: selected))
                            .overlay(alignment: .topTrailing) {
                                if selected { PicnicIcon(name: "check", size: 16).padding(7) }
                            }
                    }.buttonStyle(NumiPressStyle()).disabled(locked).accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("growth.decor." + item.rawValue)
                }
            }
        }
    }

    @MainActor private func choices(_ outfit: Bool) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 92))]) {
            ForEach(GrowthDiary.stages.indices, id: \.self) { i in
                let locked = i > diary.stage
                let selected = (outfit ? diary.journal.outfit : diary.journal.stamp) == i
                Button { model.send(outfit ? .outfit(i) : .stamp(i)) } label: {
                    VStack {
                        PicnicIcon(name: (outfit ? GrowthArt.charms : GrowthArt.stamps)[i], size: 36)
                        Text(NumiLocalized.string("stage." + String(i))).font(NumiFont.caption)
                        if locked { Text(NumiLocalized.string("grow.goalDays", GrowthDiary.stages[i])).font(NumiFont.caption) }
                    }.frame(maxWidth: .infinity, minHeight: 96)
                        .background(NumiPaper(fill: selected ? NumiColor.tabMark : NumiColor.surfaceCard))
                }.buttonStyle(NumiPressStyle()).disabled(locked).accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}
