import Foundation

/// Where a film stands after a number of seconds. Plain sums: the player holds the clock.
struct ExplainTimeline: Sendable, Equatable {
    let beats: [Double]

    var total: Double { beats.reduce(0, +) }
    var seconds: Int { Int(total.rounded()) }

    func start(of beat: Int) -> Double { beats.prefix(max(0, beat)).reduce(0, +) }

    /// The beat at a moment and the seconds since it began. The end belongs to the last beat.
    func place(at elapsed: Double) -> (beat: Int, time: Double) {
        var left: Double = max(0, elapsed)
        for (i, long) in beats.enumerated() {
            if left < long { return (i, left) }
            left -= long
        }
        return (max(0, beats.count - 1), beats.last ?? 0)
    }

    /// How full the little line of a beat is, 0 to 1.
    func progress(of beat: Int, at elapsed: Double) -> Double {
        guard beats.indices.contains(beat), beats[beat] > 0 else { return 0 }
        return min(1, max(0, (elapsed - start(of: beat)) / beats[beat]))
    }

    func isOver(_ elapsed: Double) -> Bool { elapsed >= total }

    /// Going back within the first second goes to the beat before, later to the start of this one, as in any player.
    func back(from elapsed: Double) -> Double {
        let now = place(at: elapsed)
        return start(of: now.time > 1 ? now.beat : max(0, now.beat - 1))
    }

    /// The next beat, or the end from the last one.
    func forward(from elapsed: Double) -> Double { min(total, start(of: place(at: elapsed).beat + 1)) }

    /// A drawing comes in softly and goes out before the next one. The film's last picture stays.
    func fade(beat: Int, time: Double) -> Double {
        guard beats.indices.contains(beat) else { return 1 }
        let comes: Double = beat == 0 ? 1 : ExplainMath.ease(time, 0, 0.4)
        let goes: Double = beat == beats.count - 1 ? 0 : ExplainMath.ease(time, beats[beat] - 0.3, beats[beat])
        return comes * (1 - goes)
    }

    /// The moment of a beat that says the most without moving.
    func still(of beat: Int) -> Double { beats.indices.contains(beat) ? beats[beat] * 0.86 : 0 }
}

/// Time that runs, stops and jumps.
struct ExplainClock: Sendable, Equatable {
    private(set) var base: Double = 0
    private(set) var since: Date?

    var running: Bool { since != nil }

    func elapsed(at now: Date) -> Double { base + (since.map { max(0, now.timeIntervalSince($0)) } ?? 0) }

    mutating func run(at now: Date) { if since == nil { since = now } }

    mutating func pause(at now: Date) {
        base = elapsed(at: now)
        since = nil
    }

    mutating func jump(to seconds: Double, at now: Date) {
        base = max(0, seconds)
        if since != nil { since = now }
    }
}

/// What a touch on the picture means: the sides turn the page, the middle stops and starts.
enum ExplainTouch: Equatable, Sendable {
    case back, forward, toggle

    static func tap(x: Double, width: Double) -> ExplainTouch {
        guard width > 0 else { return .toggle }
        if x < width * 0.28 { return .back }
        return x > width * 0.72 ? .forward : .toggle
    }

    /// Nil when the finger went up or down, or hardly moved.
    static func swipe(dx: Double, dy: Double) -> ExplainTouch? {
        guard abs(dx) > 40, abs(dx) > abs(dy) * 1.3 else { return nil }
        return dx < 0 ? .forward : .back
    }
}
