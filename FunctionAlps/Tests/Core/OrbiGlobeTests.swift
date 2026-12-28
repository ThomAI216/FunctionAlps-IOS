import Foundation
import Testing
@testable import FunctionAlps

/// Orbi's globe: always the same points, on their way from one state to the next without a jump.
@Suite("Orbi's globe")
struct OrbiGlobeTests {
    private typealias Model = OrbiGlobeModel

    private func away(_ a: FAOrbMath.Dot, _ b: FAOrbMath.Dot) -> Double {
        hypot(a.x - b.x, a.y - b.y)
    }

    /// The furthest any point that can be seen moved between two pictures.
    private func jump(_ a: OrbiGlobeFrame, _ b: OrbiGlobeFrame) -> Double {
        var furthest: Double = 0
        for i in a.dots.indices where a.dots[i].a > 0.05 || b.dots[i].a > 0.05 {
            furthest = max(furthest, away(a.dots[i], b.dots[i]))
        }
        return furthest
    }

    private func isSound(_ frame: OrbiGlobeFrame) -> Bool {
        frame.threads.isFinite && frame.dots.count == Model.lattice.count && frame.dots.allSatisfy { dot in
            let all: [Double] = [dot.x, dot.y, dot.z, dot.r, dot.w, dot.a]
            return all.allSatisfy(\.isFinite) && dot.r > 0 && dot.a >= 0 && dot.a < 1.0001
        }
    }

    // MARK: The points

    @Test("Few enough points for a phone, and threads known in advance")
    func points() {
        #expect(Model.lattice.count > 500 && Model.lattice.count <= 700)
        #expect(!Model.threads.isEmpty && Model.threads.count < 600)
        #expect(Model.threads.allSatisfy { $0.from < $0.to && Model.seeds[$0.from].node && Model.seeds[$0.to].node })
    }

    @Test("Every dot of the wave belongs to one point of the globe")
    func ribbon() {
        let owned: [Int] = Model.ribbonOf.compactMap { $0 }
        #expect(owned.sorted() == Array(0..<(7 * 44)))
    }

    @Test("Each quarter turn lands on the lattice: the slice's places, each taken once, none across the globe")
    func turnsLand() {
        for move in 0..<12 {
            let turn = FineOrbMath.turn(move)
            let slice: [Int] = Model.lattice.indices.filter { turn.contains(Model.lattice[$0]) }
            let plan = Model.plans[move]
            #expect(plan.filter { $0 >= 0 }.sorted() == slice)
            for i in slice {
                #expect(plan[i] >= 0)
                let turned = turn.rotate(Model.lattice[i], by: turn.direction * Double.pi / 2)
                #expect(Model.gap(turned, Model.lattice[plan[i]]) < 0.16)
            }
        }
    }

    // MARK: The modes

    @Test("Same points in every mode, no NaN, whatever the voice says", arguments: OrbiGlobeMode.allCases)
    func sound(mode: OrbiGlobeMode) {
        for level in [0, 0.5, 1, 7] {
            for t in [0, 3.3, 812_000_123.4] {
                #expect(isSound(OrbiGlobeMath.frame(mode, at: t, age: 1.1, moves: 4.35, level: level)))
            }
        }
        #expect(isSound(OrbiGlobeMath.still(mode)))
    }

    @Test("The wave is the globe the app already had, dot for dot")
    func wave() {
        let t: Double = 812_000_123.4
        let dots = OrbiGlobeMath.frame(.wave, at: t, age: 9, moves: 0, level: 0).dots.filter { $0.a > 0 }
        let ordered = dots.sorted { $0.z < $1.z }
        #expect(ordered == FAOrbMath.wave(t: FAOrbMath.moment(t)))
    }

    @Test("Connecting: no thread at first, then they hold; the voice makes them stronger and carries the points out")
    func connecting() {
        func frame(_ age: Double, _ level: Double) -> OrbiGlobeFrame { OrbiGlobeMath.frame(.connecting, at: 40, age: age, moves: 0, level: level) }
        func reach(_ f: OrbiGlobeFrame) -> Double { f.dots.map { hypot($0.x, $0.y) }.reduce(0, +) / Double(f.dots.count) }
        #expect(frame(0, 0).threads == 0)
        #expect(frame(4, 0).threads > 0.7)
        #expect(frame(4, 1).threads > frame(4, 0).threads)
        #expect(reach(frame(4, 1)) > reach(frame(4, 0)))
        #expect(OrbiGlobeMath.frame(.connecting, at: 41, age: 5, moves: 0, level: 0) != frame(4, 0))
    }

    @Test("Threads fade with the distance and never reach far")
    func thread() {
        func dot(_ x: Double) -> FAOrbMath.Dot { .init(x: x, y: 0, z: 0, r: 3, w: 0, a: 1) }
        #expect(OrbiGlobeMath.thread(dot(0), dot(20), strength: 1) > OrbiGlobeMath.thread(dot(0), dot(90), strength: 1))
        #expect(OrbiGlobeMath.thread(dot(0), dot(OrbiGlobeMath.threadReach), strength: 1) == 0)
    }

    // MARK: The passages

    @Test("From any mode to any other: it leaves from where it is, moves without a jump and arrives", arguments: OrbiGlobeMode.allCases)
    func passages(from: OrbiGlobeMode) {
        for to in OrbiGlobeMode.allCases where to != from {
            var motion = OrbiGlobeMotion(from, at: 0)
            // The cube stands still at that moment, so every passage leaves at once.
            let start: Double = FineOrbMath.movePeriod * 5.8
            let before = motion.frame(at: start)
            motion.go(to: to, at: start)
            var last = motion.frame(at: start)
            #expect(jump(before, last) < 1e-6)
            for step in 1...100 {
                let next = motion.frame(at: start + Double(step) / 60)
                #expect(jump(last, next) < 45, "\(from) → \(to), step \(step)")
                last = next
            }
            #expect(motion.arrived(at: start + 1.7))
            #expect(last.dots.count == Model.lattice.count)
        }
    }

    @Test("Interrupted halfway, it goes on from where the points are")
    func interrupted() {
        var motion = OrbiGlobeMotion(.wave, at: 0)
        motion.go(to: .connecting, at: 5)
        let halfway = motion.frame(at: 5.5, level: 0.4)
        motion.go(to: .wave, at: 5.5, level: 0.4)
        #expect(motion.frame(at: 5.5, level: 0.4) == halfway)
        #expect(jump(halfway, motion.frame(at: 5.52, level: 0.4)) < 45)
        #expect(motion.arrived(at: 7))
    }

    @Test("The quarter turn under way finishes before the wave comes")
    func finishesItsTurn() {
        var motion = OrbiGlobeMotion(.solving, at: 0)
        // Half through the turn of the third move.
        let period = FineOrbMath.movePeriod
        let middle: Double = period * 2.35
        let landed: Double = period * 2.7
        var kept = motion
        motion.go(to: .wave, at: middle)
        #expect(motion.mode == .wave)
        #expect(motion.frame(at: middle + 0.3) == kept.frame(at: middle + 0.3))
        // Landed, the points are the lattice again: each stands where the plan sent it.
        let end = motion.frame(at: landed - 1e-6)
        let rest = motion.frame(at: landed + 1e-6)
        for (i, place) in Model.plans[2].enumerated() {
            #expect(away(end.dots[i], rest.dots[place >= 0 ? place : i]) < 0.1)
        }
        #expect(!motion.arrived(at: landed + 0.5))
        #expect(motion.arrived(at: landed + 1.5))
        // Asked to think again before the turn ends, the cube never stopped.
        motion = kept
        motion.go(to: .wave, at: middle)
        motion.go(to: .solving, at: middle + 0.1)
        kept.go(to: .solving, at: middle + 0.1)
        #expect(motion.frame(at: middle + 3) == kept.frame(at: middle + 3))
    }

    @Test("The cube turns only once it stands")
    func cubeStandsFirst() {
        var motion = OrbiGlobeMotion(.connecting, at: 0)
        motion.go(to: .solving, at: 4)
        let stood: Double = 4 + OrbiGlobeMotion.travel(to: .solving)
        let lattice = OrbiGlobeMath.frame(.solving, at: stood, age: 0, moves: 0, level: 0)
        #expect(jump(motion.frame(at: stood), lattice) < 1e-6)
        #expect(jump(motion.frame(at: stood + 0.5), lattice) > 20)
    }

    // MARK: The voice

    @Test("The voice rises fast, falls slowly and stays within bounds")
    func loudness() {
        let up = OrbiGlobeClock.follow(0, toward: 1, over: 0.05)
        let down = 1 - OrbiGlobeClock.follow(1, toward: 0, over: 0.05)
        #expect(up > down && up < 1)
        #expect(OrbiGlobeClock.follow(0.5, toward: .nan, over: 0.05).isFinite)
        #expect(OrbiGlobeClock.follow(0, toward: 9, over: 5) <= 1)
        #expect(OrbiGlobeClock.follow(0.3, toward: 1, over: 0) == 0.3)
        let meter = VoiceMeter()
        #expect(meter.level == 0 && meter.near())
        meter.hear(decibels: -Double.infinity, seconds: 0.1)
        #expect(meter.level == 0)
        meter.hear(decibels: 0, seconds: 0.1)
        #expect(meter.level == 1)
        meter.rest()
        #expect(meter.level == 0 && meter.bars.isEmpty)
    }
}

/// What the conversation does → what the globe shows.
@Suite("A small globe")
struct SmallGlobeTests {
    private let points = OrbiGlobePoints.small

    @Test("Every state is drawn with the same few points, inside its canvas", arguments: OrbiGlobeMode.allCases)
    func sound(mode: OrbiGlobeMode) {
        #expect(points.lattice.count < OrbiGlobePoints.full.lattice.count / 3)
        for t in [0.0, 7.3, 500] {
            let dots = OrbiGlobeMath.frame(mode, at: t, age: 1, moves: 2.35, level: 0, points: points).dots
            #expect(dots.count == points.lattice.count)
            #expect(dots.allSatisfy { ($0.x * $0.x + $0.y * $0.y).squareRoot() + $0.r <= FAOrbMath.box / 2 * OrbiGlobePainter.room })
        }
    }

    @Test("Each quarter turn lands on the lattice again, and the whole weave has its points")
    func turns() {
        for plan in points.plans {
            let moved = plan.indices.filter { plan[$0] >= 0 }
            #expect(!moved.isEmpty)
            #expect(Set(moved.map { plan[$0] }) == Set(moved))
        }
        let (lanes, segments, _) = FAOrbMath.lanes(points.detail)
        #expect(Set(points.ribbonOf.compactMap { $0 }).count == lanes * segments)
    }

    @Test("A day of the trial: scattered until it is done, the cube today, the weave when done")
    func day() {
        #expect(OrbiGlobeMode.trialDay(9, current: 4, whole: false) == .scattered)
        #expect(OrbiGlobeMode.trialDay(4, current: 4, whole: false) == .solving)
        #expect(OrbiGlobeMode.trialDay(4, current: 4, whole: true) == .wave)
        #expect(OrbiGlobeMode.trialDay(2, current: 4, whole: true) == .wave)
        #expect(OrbiGlobeMode.trialDay(3, current: 4, whole: false) == .scattered)
    }
}

@Suite("Orbi's mood")
struct OrbiMoodTests {
    /// The mode `seconds` into a mood that began on `shown`.
    private func mode(_ mood: OrbiMood, from shown: OrbiGlobeMode, after seconds: Double) -> OrbiGlobeMode {
        mood.steps(from: shown).last(where: { $0.after <= seconds })?.mode ?? shown
    }

    @Test("Listening connects at once, and wins over an answer still on its way")
    func listening() {
        #expect(OrbiMood(listening: true, waiting: true) == .listening)
        for shown in OrbiGlobeMode.allCases { #expect(mode(.listening, from: shown, after: 0) == .connecting) }
    }

    @Test("A quick answer never shows the cube, a longer one does")
    func waiting() {
        #expect(OrbiMood(listening: false, waiting: true) == .waiting)
        #expect(mode(.waiting, from: .connecting, after: 1.1) == .connecting)
        #expect(mode(.waiting, from: .connecting, after: 1.2) == .solving)
        #expect(mode(.waiting, from: .wave, after: 0.5) == .connecting)
        #expect(OrbiMood.waiting.steps(from: .solving).isEmpty)
    }

    @Test("The answer is there: the wave, but not for the instant between writing down and sending")
    func answered() {
        #expect(OrbiMood(listening: false, waiting: false) == .idle)
        #expect(mode(.idle, from: .solving, after: 0.05) == .solving)
        #expect(mode(.idle, from: .solving, after: 0.2) == .wave)
        #expect(OrbiMood.idle.steps(from: .wave).isEmpty)
    }
}
