import SwiftUI
import NumiCore

struct GrowthPostcards: View {
    let cards: [GrowthMemory]
    @State private var index = 0
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let position = min(index, max(0, cards.count - 1))
        VStack(spacing: 15) {
            Text(NumiLocalized.string("companion.memories")).font(NumiFont.bodyStrong)
                .padding(.horizontal, 28)
            if cards.isEmpty {
                PicnicIcon(name: "diary", size: 88)
                Text(NumiLocalized.string("companion.empty")).font(NumiFont.bodySmall)
            } else {
                let card = cards[position]
                VStack(spacing: 12) {
                    NumiPicnicHeader(scene: scene(card.id), compact: true) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(card.date.formatted(.dateTime.year().locale(NumiLocalized.currentLocale)))
                                .font(NumiFont.title)
                            Text(card.date.formatted(.dateTime.month().day().locale(NumiLocalized.currentLocale)))
                                .font(NumiFont.bodyStrong)
                        }
                    }
                    Text(NumiLocalized.string("companion.memory." + card.id.rawValue))
                        .font(NumiFont.title)
                    Text(NumiLocalized.string("companion.story." + card.id.rawValue))
                        .font(NumiFont.body).lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                }.id(card.id).transition(reduce ? .identity : .opacity)
                if cards.count > 1 {
                    HStack {
                        flip(-1, position: position)
                        Spacer()
                        Text("\(position + 1) / \(cards.count)").font(NumiFont.bodySmall)
                        Spacer()
                        flip(1, position: position)
                    }
                }
            }
        }.multilineTextAlignment(.center).frame(maxWidth: .infinity)
            .foregroundStyle(NumiColor.textPrimary)
            .padding(.horizontal, 22).padding(.top, 36).padding(.bottom, 24)
    }

    private func flip(_ delta: Int, position: Int) -> some View {
        Button {
            withAnimation(NumiMotion.tab(reduce: reduce)) { index = position + delta }
        } label: {
            PicnicIcon(name: delta < 0 ? "prev" : "next", size: 21)
                .frame(width: 48, height: 44).background(NumiPaper(fill: NumiColor.tabMark))
        }.buttonStyle(NumiPressStyle()).disabled(!cards.indices.contains(position + delta))
            .accessibilityLabel(NumiLocalized.string(delta < 0 ? "companion.prev" : "companion.next"))
            .accessibilityIdentifier(delta < 0 ? "memory.previous" : "memory.next")
    }

    private func scene(_ kind: GrowthMemory.Kind) -> PicnicScene {
        switch kind {
        case .lastYear: .analysis
        case .travel, .hundred: .rest
        case .thousand: .savings
        case .first: .ledger
        }
    }
}

struct GrowthChallengeCard: View {
    let diary: GrowthDiary
    let review: () -> Void

    var body: some View {
        let challenges = diary.challenges
        VStack(alignment: .leading, spacing: 16) {
            Text(NumiLocalized.string("companion.week")).font(NumiFont.title).padding(.trailing, 30)
            Text(NumiLocalized.string(challenges.allSatisfy(\.complete) ? "companion.finished" : "companion.refresh"))
                .font(NumiFont.bodySmall).foregroundStyle(NumiColor.accentDeep)
            ForEach(challenges) { task in
                HStack(alignment: .top, spacing: 10) {
                    if task.complete { PicnicIcon(name: "goldHeart", size: 32) }
                    else if task.id == .breakfast { PantrySticker.toast.frame(width: 32, height: 32) }
                    else { PicnicIcon(name: task.id == .review ? "diary" : "tag", size: 32) }
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(NumiLocalized.string("companion.task." + task.id.rawValue)).font(NumiFont.bodyStrong)
                            Spacer(minLength: 4)
                            Text("\(task.progress) / \(task.target)").font(NumiFont.bodySmall)
                        }
                        Text(NumiLocalized.string("companion.how." + task.id.rawValue))
                            .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }.accessibilityElement(children: .combine)
                    .accessibilityIdentifier("challenge." + task.id.rawValue)
            }
            if challenges.contains(where: { $0.id == .review && !$0.complete }) {
                Button(NumiLocalized.string("companion.review"), action: review)
                    .buttonStyle(NumiActionStyle()).accessibilityIdentifier("challenge.open")
            }
        }.foregroundStyle(NumiColor.textPrimary).padding(24)
    }
}
