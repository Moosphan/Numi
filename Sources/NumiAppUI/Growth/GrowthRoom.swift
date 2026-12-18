import SwiftUI
import NumiCore

struct GrowthRoom: View {
    let diary: GrowthDiary
    var covered = false
    var decorate: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false
    @State private var reaction: Reaction?
    @State private var lampOverride: Bool?
    @State private var ringCount = 0
    @State private var bloomCount = 0

    private struct Reaction {
        let message: String
        let started = Date()
    }

    private var running: Bool {
        RoomMotion.runs(active: scenePhase == .active, visible: visible, covered: covered, reduced: reduce)
    }

    var body: some View {
        TimelineView(.everyMinute) { context in
            let mood = diary.mood(at: context.date, hidden: privacy.isHidden)
            let hour = diary.facts.calendar.component(.hour, from: context.date)
            VStack(alignment: .leading, spacing: 6) {
                interior(mood: mood, hour: hour)
                    .background {
                        GeometryReader { proxy in
                            let onscreen = proxy.frame(in: .named("growth.viewport")).maxY > 0
                            Color.clear.onChange(of: onscreen, initial: true) { _, value in visible = value }
                        }
                    }
                HStack(spacing: 6) {
                    Text(NumiLocalized.string(reaction?.message ?? ("companion.mood." + mood.rawValue)))
                        .font(NumiFont.bodySmall).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("growth.room.message")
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
        }
        .task(id: reaction?.started) {
            guard reaction != nil else { return }
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            reaction = nil
        }
        .onChange(of: scenePhase) { _, phase in if phase != .active { reaction = nil } }
    }

    private func interior(mood: GrowthMood, hour: Int) -> some View {
        let items = diary.decorations
        let night = hour < 6 || hour >= 19
        let lit = items.contains(.lamp) && (lampOverride ?? night)
        return ZStack(alignment: .bottom) {
            NumiColor.sky
            if lit { NumiColor.passGold.opacity(0.1) }
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 0) {
                    window(night: night, hour: hour).padding(.top, 15)
                    Spacer()
                    if items.contains(.season) {
                        Button {
                            ringCount += 1
                            reaction = Reaction(message: "room.chime")
                        } label: {
                            RoomArtwork(item: .season, diary: diary, size: 46)
                                .frame(width: 48, height: 46).contentShape(Rectangle())
                                .phaseAnimator([0.0, 26, -19, 12, -6, 0], trigger: ringCount) { view, angle in
                                    view.rotationEffect(.degrees(reduce ? 0 : angle), anchor: .top)
                                } animation: { _ in NumiMotion.press(reduce: reduce) }
                        }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("growth.room.chime")
                            .accessibilityLabel(NumiLocalized.string("companion.item.season"))
                    }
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
                if items.contains(.plant) {
                    Button {
                        bloomCount += 1
                        reaction = Reaction(message: "room.bloom")
                    } label: {
                        RoomArtwork(item: .plant, diary: diary, size: 61)
                            .contentShape(Rectangle())
                            .phaseAnimator([0.0, -11, 9, -4, 0], trigger: bloomCount) { view, angle in
                                view.rotationEffect(.degrees(reduce ? 0 : angle), anchor: .bottom)
                            } animation: { _ in NumiMotion.press(reduce: reduce) }
                    }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("growth.room.plant")
                        .accessibilityLabel(NumiLocalized.string("companion.item.plant"))
                }
                if items.contains(.cushion) { RoomArtwork(item: .cushion, diary: diary, size: 43).offset(y: 9) }
                Spacer(minLength: 0)
                if items.contains(.oranges) { RoomArtwork(item: .oranges, diary: diary, size: 43).offset(y: 10) }
                if items.contains(.lamp) {
                    Button {
                        lampOverride = !lit
                        reaction = Reaction(message: lit ? "room.dark" : "room.light")
                    } label: {
                        RoomArtwork(item: .lamp, diary: diary, size: 65)
                            .saturation(lit ? 1 : 0.65)
                            .background {
                                if lit {
                                    ZStack {
                                        Circle().fill(NumiColor.passGold.opacity(0.18)).frame(width: 99)
                                        Circle().fill(NumiColor.passGold.opacity(0.4)).frame(width: 67)
                                    }.offset(y: -12).transition(.scale.combined(with: .opacity))
                                }
                            }.contentShape(Rectangle())
                    }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("growth.room.lamp")
                        .accessibilityLabel(NumiLocalized.string("companion.item.lamp"))
                        .accessibilityAddTraits(lit ? .isSelected : [])
                }
            }.padding(.horizontal, 9).padding(.bottom, 20)
            Button { reaction = Reaction(message: "grow.playful") } label: {
                RoomCharacter(mood: mood, touched: reaction?.message == "grow.playful" ? reaction?.started : nil,
                              running: running, reduced: reduce)
                    .frame(maxWidth: 180, maxHeight: 132)
                    .overlay(alignment: .topTrailing) {
                        PicnicIcon(name: GrowthArt.charms[diary.journal.outfit], size: 25)
                            .rotationEffect(.degrees(9)).offset(y: 12)
                    }.contentShape(Rectangle())
            }.buttonStyle(NumiPressStyle()).padding(.bottom, 10)
                .accessibilityLabel(NumiLocalized.string("grow.play"))
                .accessibilityIdentifier("growth.room")
        }.frame(height: 182).clipShape(NumiPaperShape(radius: 22))
            .overlay(NumiPaperShape(radius: 22).strokeBorder(NumiColor.paperStroke))
            .animation(NumiMotion.feedback(reduce: reduce), value: items)
            .animation(NumiMotion.feedback(reduce: reduce), value: lit)
            .onChange(of: night) { _, _ in lampOverride = nil }
            .onChange(of: items) { _, new in
                if !new.contains(.lamp) { lampOverride = nil }
                reaction = nil
            }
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
