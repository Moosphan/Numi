import SwiftUI
import NumiCore

struct GrowthRoom: View {
    let diary: GrowthDiary
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var playing = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1800)) { context in
            let hour = Calendar.current.component(.hour, from: context.date)
            let night = hour < 6 || hour >= 21
            let scene = night ? 3 : (hour < 12 ? 0 : (hour < 18 ? 1 : 2))
            Button {
                playing.toggle()
            } label: {
                ZStack(alignment: .bottom) {
                    NumiPaper(fill: NumiColor.sky, radius: 22)
                    VStack {
                        HStack(alignment: .top) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 18).fill(NumiColor.surfaceCard)
                                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(NumiColor.textPrimary, lineWidth: 1.6))
                                Rectangle().fill(NumiColor.textSecondary).frame(width: 1.5)
                                Rectangle().fill(NumiColor.textSecondary).frame(height: 1.5)
                                PicnicIcon(name: night ? "moon" : (hour < 12 ? "sun" : "cloud"), size: 26).offset(x: -20, y: -14)
                            }.frame(width: 84, height: 68)
                            Spacer()
                            if diary.stage >= 1 {
                                HStack(spacing: 6) {
                                    ForEach(0..<min(3, diary.stage), id: \.self) { i in
                                        PicnicIcon(name: ["growth", "sticker11", "clock"][i], size: 26)
                                    }
                                }.padding(7).background(NumiPaper(fill: NumiColor.surfaceCard, radius: 10))
                            }
                        }
                        Spacer()
                    }.padding(16)
                    RoundedRectangle(cornerRadius: 16).fill(NumiColor.tabMark).frame(height: 48)
                    Ellipse().fill(NumiColor.pupBlush.opacity(0.52))
                        .overlay(Ellipse().strokeBorder(NumiColor.pupInk.opacity(0.48),
                            style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [4, 4])))
                        .frame(width: 185, height: 32).padding(.bottom, 6)
                    HStack(alignment: .bottom) {
                        if !diary.journal.keepsakes.isEmpty { PicnicIcon(name: "sticker26", size: 44) }
                        Spacer()
                        if diary.stage >= 4 { PicnicIcon(name: "sticker14", size: 50) }
                        if diary.stage == 5 { PicnicIcon(name: "cup", size: 32) }
                    }.padding(14)
                    ZStack(alignment: .topTrailing) {
                        PicnicArt.image("scene\(playing ? (scene + 1) % 4 : scene)")
                            .resizable().scaledToFit().frame(width: 168, height: 130)
                            .rotationEffect(.degrees(playing && !reduce ? -4 : 0))
                        PicnicIcon(name: GrowthArt.charms[diary.journal.outfit], size: 36)
                            .padding(4).background(NumiColor.surfaceCard, in: Circle())
                            .offset(x: 5, y: 8)
                    }.padding(.bottom, 8)
                }.frame(height: 182).animation(NumiMotion.feedback(reduce: reduce), value: playing)
            }.buttonStyle(NumiPressStyle()).accessibilityLabel(NumiLocalized.string("grow.play"))
                .accessibilityIdentifier("growth.room")
        }
        Text(NumiLocalized.string(playing ? "grow.playful" : diary.active ? "grow.cheer" : "grow.greet"))
            .font(NumiFont.bodySmall).foregroundStyle(NumiColor.accentDeep)
    }
}

struct CollectionShelf: View {
    let diary: GrowthDiary
    let model: GrowthCoordinator
    var body: some View {
        GrowthRoom(diary: diary)
        Text(NumiLocalized.string("grow.charm")).numiSectionHeading()
        choices(true)
        Text(NumiLocalized.string("grow.stamp")).numiSectionHeading()
        choices(false)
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
