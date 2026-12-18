import SwiftUI
import NumiCore

/// Samples independent clocks. No per-frame state is written to the diary or its parent views.
struct RoomMotion: Equatable {
    enum Activity { case writing, watching, saving, resting }
    let activity: Activity
    let breath, tilt, ears, eyes, scribble, hop, wing, greeting, heart, dream: Double

    static func runs(active: Bool, visible: Bool, covered: Bool, reduced: Bool) -> Bool {
        active && visible && !covered && !reduced
    }

    init(mood: GrowthMood, time: TimeInterval, touchAge: TimeInterval?, reduced: Bool) {
        switch mood.scene {
        case .ledger: activity = .writing
        case .analysis: activity = .watching
        case .savings: activity = .saving
        case .rest: activity = .resting
        }
        let resting = activity == .resting
        let sleepy = mood == .rest || mood == .quiet
        let t = reduced ? 0 : time
        func phase(_ period: Double) -> Double {
            t.truncatingRemainder(dividingBy: period) / period
        }
        func wave(_ period: Double) -> Double { sin(phase(period) * 2 * .pi) }
        func pulse(_ position: Double, _ width: Double) -> Double {
            guard position >= 0 && position < width else { return 0 }
            let x = position / width
            return 4 * x * (1 - x)
        }

        let age = touchAge.map { reduced ? 0 : max(0, $0) } ?? 10
        greeting = reduced ? 0 : pulse(age, 0.55) + 0.38 * pulse(age - 0.55, 0.36)
        heart = reduced && touchAge != nil ? 0.45 : min(1, age / 1.6)
        breath = wave(resting ? 4.6 : 3.1) * (resting ? 2.6 : 1.9)
        tilt = wave(6.2) * (resting ? 1.5 : 3.8) - greeting * 8
        ears = wave(3.1) * 4 + pulse(phase(5.6) - 0.7, 0.09) * 14 + greeting * 22
        let blink = pulse(phase(4.8) - 0.46, 0.048) + pulse(phase(7.2) - 0.84, 0.036)
        eyes = age < 1.35 ? -1 : (sleepy ? 0 : max(0, 1 - blink * 1.6))
        // The pencil slows at the end of a line. The chick hops twice, then settles.
        scribble = reduced ? 0 : wave(0.62) * pulse(phase(3.1), 0.84)
        let beat = phase(4.4) * 4.4
        hop = (sleepy ? 0 : 7 * pulse(beat - 1.4, 0.42) + 4 * pulse(beat - 1.82, 0.35)) + 9 * greeting
        wing = wave(sleepy ? 4.6 : 2.2) * 5 + 3 * hop
        dream = sleepy && !reduced ? phase(3.6) : 0
    }
}

struct RoomCharacter: View {
    let mood: GrowthMood
    let touched: Date?
    let running: Bool
    let reduced: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !running)) { frame in
            let pose = RoomMotion(mood: mood, time: frame.date.timeIntervalSinceReferenceDate,
                                  touchAge: touched.map { frame.date.timeIntervalSince($0) }, reduced: reduced)
            Canvas { context, size in
                let scale = min(size.width / 200, size.height / 154)
                context.translateBy(x: (size.width - scale * 200) / 2, y: size.height - scale * 154)
                context.scaleBy(x: scale, y: scale)
                RoomDrawing(pose: pose).draw(in: context)
            }
        }.accessibilityHidden(true)
    }
}
