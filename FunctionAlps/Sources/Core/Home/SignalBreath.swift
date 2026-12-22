import Foundation

/// How a signal's coloured ground breathes: at the pace of its own instrument, so the two move together, deeper and only a little
/// faster the lower the score. The beat is carried on from moment to moment, so moving a slider changes the pace without a jump. Pure.
struct SignalBreath: Sendable, Equatable {
    /// 2π per breath.
    private(set) var phase: Double
    /// 0 calm … 1 restless; follows the score over about half a second.
    private(set) var unrest: Double
    private var last: Double

    init(kind: SignalKind, score: Double, at time: Double) {
        phase = time * Self.pace(kind)
        unrest = SignalPalette.bad(score)
        last = time
    }

    /// The instruments' own speeds (`SignalInstrument`), in radians a second: the light along the energy line, the night's wave, and so on.
    static func pace(_ kind: SignalKind) -> Double {
        switch kind {
        case .energy: 2 * Double.pi * 0.3 / 1.7
        case .sleep: 1.1
        case .focus: 1.5
        case .mood: 1.2
        case .digestion: 2 * Double.pi * 7 / 60
        case .stress: 1.6
        case .motivation: 1.3
        }
    }

    /// The lowest score breathes this much faster than a good one.
    static let hurry = 0.25

    mutating func advance(kind: SignalKind, score: Double, to time: Double) {
        let passed: Double = min(0.25, max(0, time - last))
        last = time
        unrest += (SignalPalette.bad(score) - unrest) * min(1, passed * 4)
        let pace = Self.pace(kind)
        phase += passed * pace * (1 + Self.hurry * unrest)
        // Calm again, it slips back into step with the instrument.
        let away: Double = (time * pace - phase).remainder(dividingBy: 2 * Double.pi)
        phase += away * (1 - unrest) * min(1, passed * 0.6)
    }

    /// −1 breathed out … 1 breathed in; `delay` lets one glow follow another.
    func swing(delay: Double = 0) -> Double { -cos(phase - delay) }
}
