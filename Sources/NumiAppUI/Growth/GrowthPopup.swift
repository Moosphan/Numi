import SwiftUI
import NumiCore

/// Owns the modal surface outside the scrolling album so the collection keeps its position.
struct GrowthPopup<Content: View>: View {
    enum Kind: String { case badge, mail, memory, challenges }
    let kind: Kind
    let close: () -> Void
    @ViewBuilder let content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduce

    @State private var appeared = false

    var body: some View {
        ZStack {
            NumiColor.modalScrim.ignoresSafeArea()
                .onTapGesture(perform: close).accessibilityHidden(true)
            ViewThatFits(in: .vertical) {
                content().fixedSize(horizontal: false, vertical: true)
                ScrollView { content() }
            }
            .frame(maxWidth: 350)
            .background(NumiColor.surfacePage)
            .clipShape(NumiPaperShape(radius: 26))
            .overlay {
                if kind == .badge {
                    NumiPaperShape(radius: 21)
                        .stroke(NumiColor.pupOrange, style: StrokeStyle(lineWidth: 1.3, lineCap: .round, dash: [5, 5]))
                        .padding(6).allowsHitTesting(false)
                }
            }
            .overlay(alignment: .top) {
                if kind == .mail || kind == .memory { tape.offset(y: -12).allowsHitTesting(false) }
            }
            .overlay(alignment: .topTrailing) {
                Button(action: close) {
                    PicnicIcon(name: "close", size: 17).frame(width: 44, height: 44).contentShape(Rectangle())
                }.buttonStyle(NumiPressStyle()).padding(7)
                    .accessibilityLabel(NumiLocalized.string("common.close"))
                    .accessibilityIdentifier(kind.rawValue + ".close")
            }
            .shadow(color: NumiColor.floatingShadow, radius: 16, y: 5)
            .padding(22)
            .scaleEffect(reduce || appeared ? 1 : 0.9)
        }
        .onAppear { withAnimation(NumiMotion.feedback(reduce: reduce)) { appeared = true } }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
    }

    private var tape: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(NumiColor.pupCream))
            for x in stride(from: 0, to: size.width, by: 14) {
                context.fill(Path(CGRect(x: x, y: 0, width: 7, height: size.height)), with: .color(NumiColor.pupLeaf.opacity(0.5)))
            }
            for y in stride(from: 0, to: size.height, by: 14) {
                context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 7)), with: .color(NumiColor.pupLeaf.opacity(0.5)))
            }
        }.frame(width: 96, height: 28).rotationEffect(.degrees(-7))
    }
}

struct EnvelopePocket: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            func fold(_ points: [CGPoint], _ color: Color) {
                var path = Path()
                path.addLines(points)
                path.closeSubpath()
                context.fill(path, with: .color(color))
                context.stroke(path, with: .color(NumiColor.pupInk.opacity(0.38)), lineWidth: 1.3)
            }
            let bottomLeft = CGPoint(x: 0, y: h)
            let bottomRight = CGPoint(x: w, y: h)
            fold([.zero, .init(x: w/2, y: h*0.62), .init(x: w, y: 0), bottomRight, bottomLeft],
                 NumiColor.passGold)
            fold([bottomLeft, .init(x: w/2, y: h*0.48), bottomRight], NumiColor.pupCream.opacity(0.38))
        }
    }
}
