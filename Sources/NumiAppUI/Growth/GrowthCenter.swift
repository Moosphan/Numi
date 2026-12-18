import SwiftUI
import NumiCore

struct GrowthEntry: View {
    @Environment(\.growth) private var model
    @AppStorage(NumiCompanion.enabledKey) private var enabled = true

    var body: some View {
        if let model {
            if model.failed {
                Button(NumiLocalized.string("grow.retry")) { model.retry += 1 }
                    .buttonStyle(NumiPressStyle()).frame(minHeight: 44)
            } else if let diary = model.diary {
                Button { model.presented = true } label: {
                    HStack(spacing: 8) {
                        PicnicIcon(name: GrowthArt.stamps[diary.journal.stamp], size: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(NumiLocalized.string("grow.title")).font(NumiFont.bodyStrong)
                            if let id = model.unlocked, enabled {
                                Text(NumiLocalized.string("grow.new", NumiLocalized.string("badge." + id)))
                                    .font(NumiFont.caption).foregroundStyle(NumiColor.accentDeep)
                            } else {
                                Text(NumiLocalized.string("grow.stats", diary.days.count, diary.journal.awards.count))
                                    .font(NumiFont.caption).foregroundStyle(NumiColor.textSecondary)
                            }
                        }
                        Spacer(minLength: 0)
                        HStack(spacing: -4) {
                            ForEach(diary.journal.pins, id: \.self) { id in BadgeArt(id: id, size: 32) }
                        }
                        PicnicIcon(name: "next", size: 14)
                    }.contentShape(Rectangle()).frame(minHeight: 44)
                }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("growth.profile")
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .background(NumiPaper(fill: NumiColor.surfaceCard))
            }
        }
    }
}

struct QuietButton: View {
    let model: GrowthCoordinator
    let diary: GrowthDiary
    @State private var confirming = false
    var body: some View {
        Button {
            if diary.quiet { model.send(.quiet(false)) } else { confirming = true }
        } label: {
            Text(NumiLocalized.string(diary.quiet ? "grow.undo" : "grow.quiet"))
                .font(NumiFont.bodySmall).foregroundStyle(NumiColor.accentDeep).frame(minHeight: 44)
        }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("growth.quiet")
            .numiPrompt(NumiLocalized.string("grow.quiet"), isPresented: $confirming,
                        message: NumiLocalized.string("grow.explain"), confirm: NumiLocalized.string("common.confirm"),
                        identifier: "growth.confirm", action: { model.send(.quiet(true)) })
    }
}

private enum Page: String, CaseIterable, Identifiable {
    case calendar, badges, mail, garden, collection
    var id: String { rawValue }
    var title: String { NumiLocalized.string("grow." + rawValue) }
    var icon: String {
        switch self {
        case .calendar: "sticker30"
        case .badges: "medal"
        case .mail: "packet"
        case .garden: "flower"
        case .collection: "sticker9"
        }
    }
}

struct GrowthCenter: View {
    let model: GrowthCoordinator
    let ledger: UUID
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage(NumiCompanion.enabledKey) private var enabled = true
    @AppStorage("growth.widget") private var widget = false
    @State private var page: Page?
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @State private var detail: Detail?

    private enum Detail {
        case challenges, memories
        case badge(GrowthBadge)
        case letter(GrowthLetter)
    }

    @MainActor init(model: GrowthCoordinator, ledger: UUID) {
        self.model = model
        self.ledger = ledger
        _page = State(initialValue: model.opensMailbox ? .mail : nil)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if page != nil {
                    Button { page = nil } label: {
                        PicnicIcon(name: "prev", size: 20).frame(width: 44, height: 44)
                    }.accessibilityLabel(NumiLocalized.string("common.back")).accessibilityIdentifier("growth.back")
                }
                Text(page?.title ?? NumiLocalized.string("grow.title")).font(NumiFont.title)
                Spacer()
                Button { dismiss() } label: {
                    PicnicIcon(name: "close", size: 18).frame(width: 44, height: 44)
                }.accessibilityLabel(NumiLocalized.string("common.close")).accessibilityIdentifier("growth.close")
            }.buttonStyle(NumiPressStyle()).padding(.horizontal, 16).padding(.top, 12)
            if let diary = model.diary, diary.journal.id == ledger {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        switch page {
                        case nil: overview(diary)
                        case .calendar: Footprints(diary: diary, model: model)
                        case .badges: BadgeAlbum(model: model, diary: diary) { detail = .badge($0) }
                        case .mail: Mailbox(diary: diary, select: openLetter)
                        case .garden: WishGarden(diary: diary)
                        case .collection: CollectionShelf(diary: diary, model: model)
                        }
                    }.padding(16).padding(.bottom, 24)
                }.coordinateSpace(name: "growth.viewport").id(page).transition(reduce ? .identity : .opacity.combined(with: .move(edge: .trailing)))
                    .accessibilityIdentifier("growth.scroll")
            } else { Text(NumiLocalized.string("nm.unavailable")) }
        }.background(NumiColor.surfacePage).foregroundStyle(NumiColor.textPrimary)
            .animation(NumiMotion.panel(reduce: reduce), value: page)
            .accessibilityHidden(detail != nil)
            .allowsHitTesting(detail == nil)
            .interactiveDismissDisabled(detail != nil)
            .overlay {
                if let detail, let diary = model.diary, diary.journal.id == ledger {
                    switch detail {
                    case .challenges:
                        GrowthPopup(kind: .challenges, close: { self.detail = nil }) {
                            if enabled && !privacy.isHidden {
                                GrowthChallengeCard(diary: diary) {
                                    self.detail = nil
                                    page = .calendar
                                }
                            }
                        }
                    case .memories:
                        GrowthPopup(kind: .memory, close: { self.detail = nil }) {
                            if enabled && !privacy.isHidden { GrowthPostcards(cards: diary.memories) }
                        }
                    case .badge(let badge):
                        GrowthPopup(kind: .badge, close: { self.detail = nil }) {
                            BadgeDetail(model: model, badge: badge)
                        }
                    case .letter(let letter):
                        GrowthPopup(kind: .mail, close: { self.detail = nil }) {
                            LetterDetail(letter: letter, next: model.diary?.nextUnread(after: letter.id), select: openLetter)
                                .id(letter.id)
                                .transition(reduce ? .identity : .opacity)
                        }
                    }
                }
            }
            .onChange(of: privacy.isHidden || !enabled) { _, hidden in
                if hidden { detail = nil }
            }
            .animation(NumiMotion.panel(reduce: reduce), value: detail != nil)
    }

    @MainActor private func openLetter(_ letter: GrowthLetter) {
        if !letter.read { model.send(.read(letter.id)) }
        withAnimation(NumiMotion.feedback(reduce: reduce)) { detail = .letter(letter) }
    }

    @MainActor @ViewBuilder private func overview(_ diary: GrowthDiary) -> some View {
        if enabled { GrowthRoom(diary: diary, covered: detail != nil) { page = .collection } }
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(NumiLocalized.string("stage." + String(diary.stage))).font(NumiFont.bodyStrong)
                Spacer()
                Text(NumiLocalized.string("grow.total", diary.days.count)).font(NumiFont.bodySmall)
            }
            if diary.stage + 1 < GrowthDiary.stages.count {
                let next = GrowthDiary.stages[diary.stage + 1]
                NumiBudgetTrack(progress: Double(diary.journal.highWater) / Double(next),
                                color: NumiColor.accentPrimary, showMarker: false)
                Text(NumiLocalized.string("grow.next", next, NumiLocalized.string("stage." + String(diary.stage + 1))))
                    .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
            }
            HStack {
                Text(NumiLocalized.string("grow.week", diary.week, diary.journal.weeklyGoal)).font(NumiFont.bodySmall)
                Spacer()
                if !diary.spent { QuietButton(model: model, diary: diary) }
                else { Text(NumiLocalized.string("grow.today")).font(NumiFont.footnote) }
            }
            if enabled && !privacy.isHidden {
                Divider()
                let completed = diary.challenges.filter(\.complete).count
                HStack(spacing: 8) {
                    Button { detail = .challenges } label: {
                        HStack(spacing: 5) {
                            PicnicIcon(name: "goldHeart", size: 22)
                            Text(NumiLocalized.string("companion.tasks"))
                            Text("\(completed)/\(diary.challenges.count)").foregroundStyle(NumiColor.accentDeep)
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }.accessibilityIdentifier("growth.challenges")
                    Spacer(minLength: 0)
                    Button { detail = .memories } label: {
                        HStack(spacing: 5) {
                            PicnicIcon(name: "diary", size: 22)
                            Text(NumiLocalized.string("companion.memories"))
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }.accessibilityIdentifier("growth.memories")
                }.buttonStyle(NumiPressStyle()).font(NumiFont.bodySmall)
            }
        }.padding(.horizontal, 16).padding(.top, 15).padding(.bottom, 9).numiCard()
        VStack(spacing: 0) {
            ForEach(Page.allCases) { item in
                Button { page = item } label: {
                    HStack(spacing: 10) {
                        PicnicIcon(name: item.icon, size: 28)
                        Text(item.title).font(NumiFont.bodyStrong)
                        Spacer(minLength: 0)
                        switch item {
                        case .badges:
                            Text("\(diary.journal.awards.count) / \(GrowthBadge.all.count)")
                            if let id = model.unlocked { BadgeArt(id: id, size: 34) }
                        case .calendar: Text(NumiLocalized.string("grow.chain", diary.current))
                        case .mail:
                            if diary.unread > 0 { Text(NumiLocalized.string("grow.unread", diary.unread)) }
                        default: EmptyView()
                        }
                        PicnicIcon(name: "next", size: 14)
                    }.font(NumiFont.footnote).frame(minHeight: 58).contentShape(Rectangle())
                }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("growth." + item.id)
                if item != .collection { Divider() }
            }
        }.padding(.horizontal, 14).numiCard()
        VStack {
            Toggle(NumiLocalized.string("moment.title"), isOn: $enabled)
            if enabled { Toggle(NumiLocalized.string("grow.widget"), isOn: $widget) }
        }.font(NumiFont.bodySmall).padding(14).numiCard()
    }
}

/// A second, direct entry on the existing home illustration; the text entry
/// remains available when Dynamic Type or long amounts leave no room for art.
struct GrowthHeroButton: View {
    @Environment(\.growth) private var model
    @AppStorage(NumiCompanion.enabledKey) private var enabled = true

    var body: some View {
        if enabled, let model, !model.failed, let diary = model.diary {
            Button { model.presented = true } label: {
                Color.clear.frame(width: 110, height: 88)
                    .overlay(alignment: .topTrailing) {
                        if diary.journal.outfit != 0 {
                            PicnicIcon(name: GrowthArt.charms[diary.journal.outfit], size: 24)
                                .padding(3).background(NumiColor.surfaceCard, in: Circle())
                        }
                    }.contentShape(Rectangle())
            }.buttonStyle(NumiPressStyle()).accessibilityLabel(NumiLocalized.string("grow.title"))
                .accessibilityIdentifier("growth.hero")
        }
    }
}
