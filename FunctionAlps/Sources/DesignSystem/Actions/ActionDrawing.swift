import SwiftUI

/// The drawing of an action, in the colour that stands out on its card. It keeps the living drawings' rules (`LivingClock`): slower in Low
/// Power Mode, one still moment with Reduce Motion, at rest scrolled away and in the background.
struct ActionSignView: View {
    let look: ActionLook
    var size: CGFloat = 62

    var body: some View { ActionSignDrawing(sign: look.sign, ink: look.ink, size: size) }
}

struct ActionSignDrawing: View {
    let sign: ActionSign
    let ink: UInt32
    var size: CGFloat = 62

    var body: some View {
        let sign = self.sign
        let tint = Color(hex: ink)
        LivingClock(keeps: true) { time in
            Canvas { context, size in
                guard size.width > 1, size.height > 1 else { return }
                ActionSignScene.draw(sign, ActionPen(context: context, tint: tint, size: size, t: time))
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The small drawings of the action cards. They fill their frame; the words beside them say the same, so VoiceOver passes them by.
struct ActionDrawing: View {
    enum Kind: Equatable, Sendable {
        case days(run: Int, today: Bool)
        case waiting
        case curve(BreathPace)
        case steps
        case week(ActionWeeks.Week, today: Int?)
        case level(Int, ActionScene.Level)
    }

    let kind: Kind
    var tint: Color = .white

    private var calm: Bool {
        if case .days = kind { return true }
        return false
    }

    var body: some View {
        LivingClock(calm: calm, keeps: true) { time in canvas(at: time) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func canvas(at time: Double) -> some View {
        let kind = self.kind
        let tint = self.tint
        return Canvas { context, size in
            guard size.width > 1, size.height > 1 else { return }
            let place: CoverPlace = kind == .steps ? CoverPlace(x: 0.5, y: 0.42, reach: 62) : CoverPlace()
            let pen = CoverPen(context: context, tint: tint, size: size, t: time, place: place)
            switch kind {
            case .days(let run, let today): ActionScene.days(pen, run: run, today: today)
            case .waiting: ActionScene.waiting(pen)
            case .curve(let pace): ActionScene.curve(pen, pace: pace)
            case .steps: CoverScene.steps(pen)
            case .week(let week, let today): ActionScene.week(pen, week, today: today)
            case .level(let number, let state): ActionScene.level(pen, number: number, state)
            }
        }
    }
}

/// Days in a row, with today's point opening once.
struct ActionRunDrawing: View {
    let days: Int
    @State private var began = LivingTime.seconds(Date())
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        LivingClock(interval: 1.0 / 24.0, keeps: true) { time in canvas(at: time) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func canvas(at time: Double) -> some View {
        let days = self.days
        let left: Double = max(0, 1 - ActionTime.since(began, at: time) / 1.6)
        let opened: Double = reduceMotion ? 1 : 1 - left * left * left
        return Canvas { context, size in
            guard size.width > 1, size.height > 1 else { return }
            ActionScene.run(CoverPen(context: context, tint: .white, size: size, t: time, place: CoverPlace()), days: days, opened: opened)
        }
    }
}

/// The circle one breathes with. `pace` nil = it stands open and says nothing about a rhythm.
struct BreathCircle: View {
    let pace: BreathPace?
    /// `LivingTime.seconds` of the first breath; nil = not begun, the circle rests half open.
    let began: Double?
    /// The time gone by, 0 to 1, around it; nil = without the ring.
    var progress: Double? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Where it rests: before it begins, with Reduce Motion, without a pace.
    private static let rest: Double = 0.7

    var body: some View {
        LivingClock(interval: 1.0 / 30.0, keeps: true) { time in canvas(at: time) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func level(at time: Double) -> Double {
        guard let pace, let began, !reduceMotion else { return Self.rest }
        return pace.level(at: ActionTime.since(began, at: time))
    }

    private func canvas(at time: Double) -> some View {
        let level = self.level(at: time)
        let progress = self.progress
        return Canvas { context, size in
            guard size.width > 1, size.height > 1 else { return }
            ActionScene.circle(CoverPen(context: context, tint: .white, size: size, t: time, place: CoverPlace()), level: level, progress: progress)
        }
    }
}

/// Seconds between two moments of the drawings' clock, which starts again every hour.
enum ActionTime {
    static func since(_ start: Double, at now: Double) -> Double {
        let gone: Double = now - start
        return gone < -1 ? gone + 3_600 : max(0, gone)
    }
}
