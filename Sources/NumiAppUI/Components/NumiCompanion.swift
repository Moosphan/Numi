import SwiftUI
import NumiCore

public enum LedgerMoment {
    case saved, first, week

    public static func afterSaving(_ record: NumiCore.Transaction, rows: [NumiCore.Transaction],
                                   now: Date, calendar: Calendar, quietDays: Set<Int> = []) -> LedgerMoment {
        guard record.occurredAt <= now, calendar.isDate(record.occurredAt, inSameDayAs: now) else { return .saved }
        let today = calendar.startOfDay(for: now)
        var days = Set<Int>()
        for row in rows where row.ledgerID == record.ledgerID && row.id != record.id && row.occurredAt <= now {
            let start = calendar.startOfDay(for: row.occurredAt)
            if start == today { return .saved }
            if let day = calendar.dateComponents([.day], from: start, to: today).day { days.insert(day) }
        }
        for offset in 1...7 {
            if let date = calendar.date(byAdding: .day, value: -offset, to: today),
               quietDays.contains(GrowthDay.key(date, calendar: calendar)) { days.insert(offset) }
        }
        return days.isSuperset(of: 1...6) && !days.contains(7) ? .week : .first
    }

    public var title: String {
        switch self {
        case .first: NumiLocalized.string("moment.first")
        case .week: NumiLocalized.string("moment.week")
        case .saved: NumiLocalized.string("record.shortcut.saved")
        }
    }

    public var illustration: NumiCompanion.Moment {
        switch self {
        case .first: .first
        case .week: .week
        case .saved: .saved
        }
    }
}

/// Decorative only. The adjacent text always describes the actual state.
public struct NumiCompanion: View {
    public enum Moment {
        case empty, searching, saved, report, budget, sync, first, week, celebrate, growing

        fileprivate var artwork: (PicnicScene, String?) {
            switch self {
            case .empty: return (.rest, "flower")
            case .searching: return (.analysis, nil)
            case .saved: return (.ledger, "seal")
            case .first: return (.ledger, "sticker28")
            case .week: return (.ledger, "medal")
            case .celebrate: return (.savings, "cup")
            case .growing: return (.analysis, "sticker21")
            case .report: return (.ledger, "sticker28")
            case .budget: return (.savings, "sticker20")
            case .sync: return (.rest, "cloud")
            }
        }
    }

    public static let enabledKey = "companion.enabled"
    @AppStorage(NumiCompanion.enabledKey) private var enabled = true
    private let moment: Moment
    private let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var appeared = false

    public init(_ moment: Moment, size: CGFloat) {
        self.moment = moment
        self.size = size
    }

    public var body: some View {
        if enabled { illustration }
    }

    private var illustration: some View {
        let (scene, mark) = moment.artwork
        return PicnicArt.image("scene\(scene.rawValue)")
            .resizable().scaledToFit()
            .frame(width: size, height: size)
            .overlay(alignment: .topTrailing) {
                if let mark {
                    PicnicIcon(name: mark, size: max(20, size * 0.35))
                        .foregroundStyle(NumiColor.accentDeep)
                        .background(NumiColor.surfaceCard, in: Circle())
                        .scaleEffect(appeared || reduce ? 1 : 1.65)
                        .rotationEffect(.degrees(appeared || reduce ? 0 : -18))
                }
            }
            .offset(y: moment == .first && !appeared && !reduce ? 8 : 0)
            .onAppear { withAnimation(NumiMotion.feedback(reduce: reduce)) { appeared = true } }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}
