import SwiftUI
import NumiCore

struct Mailbox: View {
    let model: GrowthCoordinator
    let diary: GrowthDiary
    @State private var selected: GrowthLetter?
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        if diary.journal.letters.isEmpty {
            Text(NumiLocalized.string("mail.empty")).padding().numiCard()
        }
        LazyVStack(spacing: 12) {
            ForEach(diary.journal.letters) { letter in
                Button {
                    withAnimation(NumiMotion.feedback(reduce: reduce)) { selected = letter }
                    model.send(.read(letter.id))
                } label: {
                    HStack(spacing: 12) {
                        PicnicIcon(name: letter.read ? "receipt" : "packet", size: 38)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(NumiLocalized.string("mail." + letter.kind)).font(NumiFont.bodyStrong)
                            Text(letter.date.formatted(date: .long, time: .omitted)).font(NumiFont.footnote)
                        }
                        Spacer()
                        if !letter.read { Text(NumiLocalized.string("mail.new")).font(NumiFont.caption) }
                        PicnicIcon(name: "next", size: 14)
                    }.padding(16).numiCard()
                }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("mail." + letter.id)
            }
        }.numiSheet(item: $selected) { letter in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    PicnicIcon(name: "packet", size: 48)
                    Text(NumiLocalized.string("mail." + letter.kind)).font(NumiFont.title)
                    Text(NumiLocalized.string("letter." + letter.kind, letter.days))
                        .font(NumiFont.body).lineSpacing(9).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Text(letter.date.formatted(date: .long, time: .omitted)).font(NumiFont.bodySmall)
                        Spacer()
                        NumiCompanion(.report, size: 90)
                    }
                    Button(NumiLocalized.string("common.close")) { selected = nil }
                        .buttonStyle(NumiActionStyle(primary: false)).accessibilityIdentifier("mail.close")
                }.padding(22).numiCard().padding(16)
            }.background(NumiColor.surfacePage)
        }
    }
}
