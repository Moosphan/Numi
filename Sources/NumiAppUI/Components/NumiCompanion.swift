import SwiftUI

/// Decorative only. The adjacent text always describes the actual state.
public struct NumiCompanion: View {
    public enum Moment {
        case empty, searching, saved, report, budget, sync

        fileprivate var artwork: (PicnicScene, String?) {
            switch self {
            case .empty: return (.rest, "flower")
            case .searching: return (.analysis, nil)
            case .saved: return (.ledger, "check")
            case .report: return (.ledger, "sticker28")
            case .budget: return (.savings, "sticker20")
            case .sync: return (.rest, "cloud")
            }
        }
    }

    private let moment: Moment
    private let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var appeared = false

    public init(_ moment: Moment, size: CGFloat) {
        self.moment = moment
        self.size = size
    }

    public var body: some View {
        let (scene, mark) = moment.artwork
        PicnicArt.image("scene\(scene.rawValue)")
            .resizable().scaledToFit()
            .frame(width: size, height: size)
            .overlay(alignment: .topTrailing) {
                if let mark {
                    PicnicIcon(name: mark, size: max(16, size * 0.28))
                        .foregroundStyle(NumiColor.accentDeep)
                        .background(NumiColor.surfaceCard, in: Circle())
                        .scaleEffect(appeared || reduce ? 1 : 0.4)
                        .rotationEffect(.degrees(appeared || reduce ? 0 : -18))
                }
            }
            .onAppear { withAnimation(NumiMotion.feedback(reduce: reduce)) { appeared = true } }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}
