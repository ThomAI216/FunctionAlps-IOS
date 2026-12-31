import SwiftUI

/// The day's circle on the app's first opening of a day (owner, 2026-12-28): the whole circle is there from the start, as small grey pills.
/// A wave crosses it from left to right; where it passes, each pill swells and takes its colour.
enum DialWake: Equatable, Sendable {
    case waiting
    case from(Date)
}

extension DialMark {
    /// Seconds the wave takes from the left edge to the right one, and each bar to come up.
    static let waveSweep = 1.5
    static let waveRise = 0.9
    static let waveLength = waveSweep + waveRise

    /// A bar that waits: short, round and grey.
    static let pill = DialMark(red: 1, green: 1, blue: 1, alpha: 0.32, from: 0.035, length: 0.034, width: 3.2, breath: 0)

    /// The bars `time` seconds after the wave began; nil or below zero: all of them wait.
    static func waking(_ goal: [DialMark], time: Double?) -> [DialMark] {
        goal.enumerated().map { i, bar in
            let turn: Double = (Double(i) + 0.5) / Double(max(1, goal.count)) * FineMath.tau
            // Midnight is on top: the sine says how far right a bar stands.
            let across: Double = (sin(turn) + 1) / 2
            let u: Double = FineMath.clamp(((time ?? 0) - across * waveSweep) / waveRise)
            guard u > 0 else { return pill }
            guard u < 1 else { return bar }
            let bump: Double = sin(Double.pi * FineMath.clamp(u * 1.5))
            var next = mix(pill, bar, FineMath.smooth(FineMath.clamp(u * 1.6)))
            next.from = FineMath.lerp(pill.from, bar.from, FineMath.smooth(u))
            next.length = max(0.02, FineMath.lerp(pill.length, bar.length, past(u)))
            next.width = FineMath.lerp(pill.width, bar.width, FineMath.smooth(u)) + 1.8 * bump
            next.lift = bar.lift + 0.6 * bump
            return next
        }
    }

    /// How much of what stands around the bars (the hours, the actions' dots) is there.
    static func around(_ time: Double?) -> Double { FineMath.smooth(FineMath.clamp(((time ?? 0) - 1.4) / 0.9)) }

    /// It goes a little past its length and settles.
    static func past(_ u: Double) -> Double {
        let v = u - 1, c = 1.9
        return 1 + (c + 1) * v * v * v + c * v * v
    }
}

/// Says when the circle can be seen, and when the wave is over.
struct DialWakeWatch: ViewModifier {
    let on: Bool
    @Environment(OpeningStage.self) private var stage: OpeningStage?
    @State private var visible = false

    private struct Moment: Equatable {
        let visible: Bool
        let landed: Bool
        let wake: DialWake?
    }

    func body(content: Content) -> some View {
        let floor: CGFloat = UIScreen.main.bounds.height * 0.86
        content
            .onGeometryChange(for: Bool.self) { proxy in
                let frame = proxy.frame(in: .global)
                return frame.minY + frame.height * 0.25 < floor && frame.maxY > 80
            } action: { visible = $0 }
            .task(id: on ? Moment(visible: visible, landed: stage?.landed != nil, wake: stage?.wake) : nil) { await follow() }
    }

    private func follow() async {
        guard on, let stage, stage.landed != nil else { return }
        if stage.wake == .waiting, visible { stage.seeCircle() }
        guard case .from(let start) = stage.wake else { return }
        try? await Task.sleep(for: .seconds(max(0, start.timeIntervalSinceNow) + DialMark.waveLength + 0.1))
        if !Task.isCancelled { stage.circleDone() }
    }
}
