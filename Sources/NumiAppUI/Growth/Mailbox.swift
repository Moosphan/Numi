import SwiftUI
import NumiCore

struct Mailbox: View {
    let diary: GrowthDiary
    let select: (GrowthLetter) -> Void

    @State private var filter = "all"
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let letters = diary.journal.letters
        let visible = filter == "all" ? letters : letters.filter { !$0.read }
        if !letters.isEmpty {
            NumiTabs(selection: $filter, values: ["all", "unread"], prefix: "mail.filter.") { key in
                key == "all" ? NumiLocalized.string("mail.allLetters") : NumiLocalized.string("grow.unread", diary.unread)
            }
        }
        if visible.isEmpty {
            VStack(spacing: 16) {
                LetterSeal().frame(width: 64, height: 48).rotationEffect(.degrees(-7))
                Text(NumiLocalized.string(letters.isEmpty ? "mail.empty" : "mail.caughtUp"))
                    .font(NumiFont.body).multilineTextAlignment(.center)
            }.frame(maxWidth: .infinity).padding(.vertical, 40)
                .accessibilityIdentifier("mail.empty")
        }
        LazyVStack(spacing: 12) {
            ForEach(visible) { letter in
                Button {
                    select(letter)
                } label: {
                    HStack(spacing: 12) {
                        if letter.read { PicnicIcon(name: "receipt", size: 38) }
                        else { LetterSeal().frame(width: 36, height: 27) }
                        VStack(alignment: .leading, spacing: 5) {
                            Text(NumiLocalized.string("mail." + letter.kind)).font(NumiFont.bodyStrong)
                            Text(letter.date.formatted(date: .long, time: .omitted))
                                .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                        }
                        Spacer()
                        if !letter.read { Text(NumiLocalized.string("mail.new")).numiBadge() }
                        PicnicIcon(name: "next", size: 14)
                    }.padding(16).numiCard()
                }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("mail." + letter.id)
            }
        }.animation(NumiMotion.feedback(reduce: reduce), value: filter)
    }
}

struct LetterDetail: View {
    let letter: GrowthLetter
    let next: GrowthLetter?
    let select: (GrowthLetter) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(NumiLocalized.string("mail." + letter.kind))
                .numiSectionHeading().padding(.trailing, 24)
            Text(NumiLocalized.string("letter." + letter.kind, letter.days))
                .font(NumiFont.body).lineSpacing(8).fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(letter.date.formatted(date: .long, time: .omitted))
                        .font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                    if let next {
                        Button { select(next) } label: {
                            HStack(spacing: 4) {
                                Text(NumiLocalized.string("mail.nextUnread")).font(NumiFont.bodyStrong)
                                PicnicIcon(name: "next", size: 14)
                            }.foregroundStyle(NumiColor.accentDeep)
                                .frame(minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("mail.next")
                    }
                }.padding(.bottom, 38)
                Spacer(minLength: 0)
                PicnicIcon(name: "diary", size: 90).rotationEffect(.degrees(6))
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
        .padding(.horizontal, 26).padding(.top, 36).padding(.bottom, 56)
        .overlay(alignment: .bottom) {
            EnvelopePocket().frame(height: 106)
                .overlay(PicnicIcon(name: "goldHeart", size: 34).offset(y: 7))
                .accessibilityHidden(true).allowsHitTesting(false)
        }
    }
}
