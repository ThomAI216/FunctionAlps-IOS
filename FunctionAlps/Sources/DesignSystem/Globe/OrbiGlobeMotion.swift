import Foundation

/// The globe in time: the mode it is in, and the passage from what it was. The points are always the same ones; a passage carries each
/// from where it is to where it goes, and one that is interrupted sets off from where the points are. Pure: times are given, in seconds.
struct OrbiGlobeMotion: Sendable {
    /// A mode since a moment. `cube`: when its first quarter turn begins.
    private struct Stay: Sendable {
        var mode: OrbiGlobeMode
        var since: Double
        var cube: Double
    }

    private enum Origin: Sendable {
        case stay(Stay)
        case points(OrbiGlobeFrame)
    }

    private var stay: Stay
    private let points: OrbiGlobePoints
    /// Where the passage comes from; it begins at `stay.since`, which is ahead of now while a quarter turn finishes.
    private var origin: Origin?

    var mode: OrbiGlobeMode { stay.mode }

    init(_ mode: OrbiGlobeMode, at now: Double, points: OrbiGlobePoints = .full) {
        self.points = points
        stay = Stay(mode: mode, since: now, cube: now)
    }

    /// Seconds a passage takes.
    static func travel(to mode: OrbiGlobeMode) -> Double {
        switch mode {
        case .connecting, .solving: 1.0
        case .scattered, .wave: 1.4
        }
    }

    /// The passage is over.
    func arrived(at now: Double) -> Bool {
        origin == nil || now >= stay.since + Self.travel(to: stay.mode)
    }

    // MARK: The picture

    func frame(at now: Double, level: Double = 0) -> OrbiGlobeFrame {
        guard let origin, !arrived(at: now) else { return live(stay, at: now, level: level) }
        let start: OrbiGlobeFrame = switch origin {
        case .stay(let earlier): live(earlier, at: now, level: level, until: stay.since)
        case .points(let left): left
        }
        guard now > stay.since else { return start }
        let progress: Double = FineMath.clamp((now - stay.since) / Self.travel(to: stay.mode))
        return blend(start, live(stay, at: now, level: level), progress, to: stay.mode)
    }

    private func live(_ stay: Stay, at now: Double, level: Double, until end: Double? = nil) -> OrbiGlobeFrame {
        // Once its last turn has landed, the cube stands: every point is a point of the lattice again.
        let rests: Bool = end.map { now >= $0 } ?? false
        let moves: Double = rests ? 0 : (now - stay.cube) / FineOrbMath.movePeriod
        return OrbiGlobeMath.frame(stay.mode, at: now, age: now - stay.since, moves: moves, level: level, points: points)
    }

    private func blend(_ a: OrbiGlobeFrame, _ b: OrbiGlobeFrame, _ progress: Double, to mode: OrbiGlobeMode) -> OrbiGlobeFrame {
        let dots: [FAOrbMath.Dot] = a.dots.indices.map { i in
            OrbiGlobeMath.between(a.dots[i], b.dots[i], OrbiGlobeMath.share(i, of: progress, to: mode, points: points))
        }
        // The threads let go before the points arrive.
        let old: Double = a.threads * (1 - FineMath.smooth(FineMath.clamp(progress / 0.55)))
        let new: Double = b.threads * FineMath.smooth(progress)
        return OrbiGlobeFrame(dots: dots, threads: old + new)
    }

    // MARK: Changing

    mutating func go(to mode: OrbiGlobeMode, at now: Double, level: Double = 0) {
        guard mode != stay.mode else { return }
        if let origin, now < stay.since {
            // A quarter turn is still finishing: only what comes after it changes.
            if case .stay(let earlier) = origin, earlier.mode == mode {
                stay = earlier
                self.origin = nil
            } else {
                enter(mode, at: stay.since)
            }
            return
        }
        if arrived(at: now) {
            origin = .stay(stay)
            enter(mode, at: turnLands(after: now))
        } else {
            origin = .points(frame(at: now, level: level))
            enter(mode, at: now)
        }
    }

    private mutating func enter(_ mode: OrbiGlobeMode, at start: Double) {
        stay = Stay(mode: mode, since: start, cube: start + Self.travel(to: mode))
    }

    /// The moment the quarter turn under way has landed; now when none is.
    private func turnLands(after now: Double) -> Double {
        guard stay.mode == .solving else { return now }
        let moves: Double = (now - stay.cube) / FineOrbMath.movePeriod
        guard moves > 0 else { return now }
        let landed: Double = moves.rounded(.down) + OrbiGlobeMath.turning
        return moves < landed ? stay.cube + landed * FineOrbMath.movePeriod : now
    }
}
