import Foundation

/// How long he waits before a turn is over (owner, 2026-12-24: "a bit too fast, he should wait a bit longer after I have finished something"): longer after an
/// unfinished sentence or in a list, and as long as this person pauses inside their own sentences. Meanwhile the work is on its way already (`LiveSpeech.onLive`).
struct SpokenPatience: Sendable, Equatable {
    /// The longest pause inside each of the last turns, in seconds.
    private(set) var pauses: [Double]

    static let usual = 3.0, unfinished = 4.5
    static let shortest = 2.5, longest = 5.0
    /// "Yes", "the second one": there is nothing to wait for.
    static let command = 1.4
    /// "That's all."
    static let done = 0.5
    static let kept = 8
    /// Beyond their own longest pause.
    static let margin = 0.7

    init(pauses: [Double] = []) { self.pauses = Array(pauses.suffix(Self.kept)) }

    /// A turn is over: its longest pause. One without a pause says nothing.
    mutating func learn(_ pause: Double) {
        guard pause > 0.35 else { return }
        pauses = Array((pauses + [min(pause, Self.longest)]).suffix(Self.kept))
    }

    var rest: Double {
        guard pauses.count >= 3, let most = pauses.max() else { return max(Self.usual, (pauses.max() ?? 0) + Self.margin).clamped(Self.shortest, Self.longest) }
        return (most + Self.margin).clamped(Self.shortest, Self.longest)
    }

    func rest(after words: String, command: Bool = false) -> Double {
        if SpokenTurns.isDone(words) { return Self.done }
        if command { return Self.command }
        return SpokenTurns.goesOn(words) || SpokenTurns.lists(words) ? max(Self.unfinished, rest + 1) : rest
    }

    private static let key = "orbi.speech.pauses"
    static func read(_ defaults: UserDefaults = .standard) -> SpokenPatience { SpokenPatience(pauses: defaults.array(forKey: key) as? [Double] ?? []) }
    func write(_ defaults: UserDefaults = .standard) { defaults.set(pauses, forKey: Self.key) }
}

private extension Double {
    func clamped(_ low: Double, _ high: Double) -> Double { min(high, max(low, self)) }
}
