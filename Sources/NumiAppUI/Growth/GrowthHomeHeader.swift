import SwiftUI
import NumiCore

struct GrowthHomeHeader: View {
    let model: GrowthCoordinator
    let diary: GrowthDiary
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduce

    @State private var highlight: String?
    @State private var mailArrival = 0

    @MainActor private var subtitle: Text {
        if let id = highlight {
            return Text(NumiLocalized.string("grow.new", NumiLocalized.string("badge." + id)))
        }
        let days = String(diary.week)
        let short = typeSize.isAccessibilitySize && diary.week != 1
        let copy = diary.week == 1 ? NumiLocalized.string("grow.homeDaysOne")
            : NumiLocalized.string(short ? "plan.week" : "grow.homeDays", days)
        var label = AttributedString(copy)
        if let range = label.range(of: days) {
            label[range].foregroundColor = NumiColor.accentDeep
            label[range].font = NumiFont.rounded(size: 18, weight: .bold)
        }
        return Text(label)
    }

    var body: some View {
        Button { model.presented = true } label: {
            HStack(spacing: 8) {
                if !typeSize.isAccessibilitySize {
                    PicnicIcon(name: "diary", size: 78)
                }
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 4) {
                        Text(NumiLocalized.string("grow.title"))
                            .font(NumiFont.rounded(size: 26, weight: .bold))
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .padding(.bottom, 4)
                            .overlay(alignment: .bottom) {
                                NumiPaperShape(radius: 2).fill(NumiColor.pupOrange)
                                    .frame(height: 3).rotationEffect(.degrees(-1))
                            }
                        PicnicIcon(name: "next", size: 16)
                    }
                    subtitle.font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                        .lineLimit(highlight == nil ? 1 : 2).minimumScaleFactor(0.72)
                        .multilineTextAlignment(.leading).dynamicTypeSize(...DynamicTypeSize.accessibility2)
                        .contentTransition(.numericText())
                }
            }.frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("growth.home")
            .animation(NumiMotion.feedback(reduce: reduce), value: highlight)
            .task(id: model.highlightDeadline) {
                guard let deadline = model.highlightDeadline, deadline > .now else {
                    highlight = nil
                    return
                }
                highlight = model.unlocked
                do { try await ContinuousClock().sleep(until: deadline) } catch { return }
                highlight = nil
            }

        Button { model.openMailbox() } label: {
            LetterSeal()
                .frame(width: 32, height: 24)
                .overlay(alignment: .topTrailing) {
                    if diary.unread > 0 {
                        Circle().fill(NumiColor.negativeText).frame(width: 10, height: 10)
                            .overlay(Circle().stroke(NumiColor.surfacePage, lineWidth: 1.5))
                            .offset(x: 3, y: -4).transition(.scale)
                    }
                }
                .phaseAnimator([-5.0, 7.0, -10.0, -5.0], trigger: mailArrival) { view, angle in
                    view.rotationEffect(.degrees(reduce ? -5 : angle))
                } animation: { _ in NumiMotion.press(reduce: reduce) }
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("growth.inbox")
            .accessibilityLabel(NumiLocalized.string("grow.mail"))
            .accessibilityValue(diary.unread > 0 ? NumiLocalized.string("grow.unread", diary.unread) : "")
            .animation(NumiMotion.feedback(reduce: reduce), value: diary.unread)
            .onChange(of: diary.unread) { old, new in
                if new > old && !reduce { mailArrival += 1 }
            }
    }
}

struct LetterSeal: View {
    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 32, y: size.height / 24)
            let paper = NumiPaperShape(radius: 5).path(in: CGRect(x: 1, y: 1, width: 30, height: 22))
            context.fill(paper, with: .color(NumiColor.pupCream))
            context.stroke(paper, with: .color(NumiColor.pupInk), lineWidth: 1.9)
            var flap = Path()
            flap.move(to: CGPoint(x: 2, y: 4))
            flap.addQuadCurve(to: CGPoint(x: 16, y: 13), control: CGPoint(x: 9, y: 10))
            flap.addQuadCurve(to: CGPoint(x: 30, y: 4), control: CGPoint(x: 23, y: 10))
            context.stroke(flap, with: .color(NumiColor.pupInk), lineWidth: 1.5)
            let seal = Path(ellipseIn: CGRect(x: 12.5, y: 9, width: 7, height: 7))
            context.fill(seal, with: .color(NumiColor.pupOrange))
            context.stroke(seal, with: .color(NumiColor.pupInk), lineWidth: 1.4)
        }.accessibilityHidden(true)
    }
}
