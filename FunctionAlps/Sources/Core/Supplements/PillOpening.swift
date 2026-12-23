import CoreGraphics
import Foundation

/// The pill that opens at the top of the supplement pages, as pure numbers: where the pill, its two halves, its grains and the
/// molecules are at any moment. It arrives tilted up to the right, takes a breath, parts along its own axis, and what is inside
/// streams out of the opening to its place. Everything is a function of the clock, so a frame can be tested and drawn again.
struct PillOpening: Sendable, Equatable {
    /// The first time in a session plays from the arrival; after that the pill is there already and opens at once.
    enum Pace: Sendable { case full, brief }
    /// The lower left half and the upper right one.
    enum Side: Double, Sendable, CaseIterable { case left = -1, right = 1 }

    static let tilt = -0.46
    static let parts = 1.15, out = 1.22, step = 0.1, fly = 2.0
    static let recedes = 1.75, recedeFor = 2.5
    /// Arrived, and not yet drawing its breath.
    static let closed = 0.8

    let center: CGPoint
    let length: Double
    let radius: Double
    /// Nothing loose floats above this line: the title is there.
    let top: Double

    init(field: CGSize, clear: CGRect) {
        let zone = Double(clear.height)
        center = CGPoint(x: Double(field.width) / 2, y: Double(clear.minY) + zone * 0.5)
        length = max(0, min(Double(field.width) * 0.76, zone * 1.02, 330))
        radius = length / 5.2
        top = Double(clear.minY)
    }

    /// At a place of one's own, for a card.
    init(center: CGPoint, length: Double) {
        self.center = center
        self.length = length
        radius = length / 5.2
        top = -.infinity
    }

    // MARK: The clock

    /// The drawing's own clock, `seconds` after the page came.
    static func clock(_ seconds: Double, pace: Pace) -> Double {
        switch pace {
        case .full: max(0, seconds)
        case .brief: 0.86 + max(0, seconds) * 1.9
        }
    }

    /// When the last of `count` molecules has reached its place and the halves rest: what Reduce Motion shows.
    static func settled(_ count: Int) -> Double { max(recedes + recedeFor, out + leaves(count) + fly) }

    /// How long after the opening one leaves: the first ones one by one, the crowd behind them in a stream.
    static func leaves(_ index: Int) -> Double { Double(min(index, 9)) * step + Double(max(0, index - 9)) * step * 0.4 }

    // MARK: The pill

    struct Arrival: Sendable, Equatable { let scale, tilt, opacity, dx, dy: Double }

    /// It comes in from the lower right, where the card on the food page has it.
    func arrival(_ clock: Double) -> Arrival {
        let a = Self.spring(clock, damping: 0.8, speed: 5.4)
        return Arrival(scale: 0.6 + 0.4 * a, tilt: Self.tilt * (0.25 + 0.75 * a), opacity: Self.ease(clock / 0.45),
                       dx: length * 0.22 * (1 - a), dy: length * 0.2 * (1 - a))
    }

    /// The breath before it opens: a little shorter, a little rounder.
    static func squeeze(_ clock: Double) -> Double { sin(clamp((clock - 0.82) / 0.4) * .pi) * 0.035 }

    /// 0 closed, 1 open, a little more on the way: a soft spring.
    static func parted(_ clock: Double) -> Double { spring(clock - parts, damping: 0.52, speed: 6.4) }

    /// 0 while the pill is the subject, 1 when its halves rest at the edges.
    static func receded(_ clock: Double) -> Double { ease((clock - recedes) / recedeFor) }

    struct Half: Sendable, Equatable {
        /// Along the pill's axis, and its own turn.
        let shift, turn, opacity: Double
    }

    func half(_ side: Side, _ clock: Double) -> Half {
        let open = Self.parted(clock), away = Self.receded(clock)
        return Half(shift: side.rawValue * length * (0.17 * open + 0.37 * away), turn: side.rawValue * (0.05 * open + 0.2 * away),
                    opacity: 0.92 - 0.66 * away)
    }

    // MARK: The molecules

    struct Flight: Sendable, Equatable {
        let point: CGPoint
        /// Of its final size; how much of its lines is drawn; its turn away from how it will lie.
        let scale, drawn, turn: Double
        let opacity: Double
        /// It leaves as one bright grain.
        let bead: Double
    }

    /// The way of the molecule number `index` to `place`. Nil before it leaves. `chance` (0 to 1) is its place across the opening.
    func flight(_ index: Int, to place: CGPoint, opacity: Double, chance: Double, _ clock: Double) -> Flight? {
        let t = Self.clamp((clock - Self.out - Self.leaves(index)) / Self.fly)
        guard t > 0 else { return nil }
        let e = Self.glide(t), u = 1 - e
        let nx = -sin(Self.tilt), ny = cos(Self.tilt)   // across the axis: the two ways out
        let across = (chance * 2 - 1) * radius * 0.55
        let x0 = Double(center.x) + nx * across, y0 = Double(center.y) + ny * across
        let dx = Double(place.x - center.x), dy = Double(place.y - center.y)
        let way: Double = dx * nx + dy * ny >= 0 ? 1 : -1
        let reach = way * (radius * 0.7 + (dx * dx + dy * dy).squareRoot() * 0.55)
        let cx = Double(center.x) + nx * reach, cy = Double(center.y) + ny * reach
        let x: Double = u * u * x0 + 2 * u * e * cx + e * e * Double(place.x)
        let y: Double = u * u * y0 + 2 * u * e * cy + e * e * Double(place.y)
        return Flight(point: CGPoint(x: x, y: y), scale: 0.12 + 0.88 * Self.ease(t / 0.85), drawn: Self.ease((t - 0.15) / 0.58),
                      turn: (chance * 2 - 1) * 1.1 * u, opacity: opacity + (0.95 - opacity) * (1 - Self.ease((t - 0.45) / 0.55)),
                      bead: 1 - Self.ease((t - 0.1) / 0.17))
    }

    // MARK: Curves

    static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }

    static func ease(_ x: Double) -> Double {
        let x = clamp(x)
        return x * x * (3 - 2 * x)
    }

    static func slow(_ x: Double) -> Double {
        let left = 1 - clamp(x)
        return 1 - left * left * left
    }

    /// Leaves gently, then takes its time to arrive.
    static func glide(_ x: Double) -> Double {
        let x = clamp(x)
        let even: Double = x * x * x * (x * (x * 6 - 15) + 10)
        return even * 0.45 + slow(x) * 0.55
    }

    static func spring(_ t: Double, damping: Double, speed: Double) -> Double {
        guard t > 0 else { return 0 }
        let turn = speed * (1 - damping * damping).squareRoot()
        return 1 - exp(-damping * speed * t) * (cos(turn * t) + damping * speed / turn * sin(turn * t))
    }

    /// 0 to 1, always the same for the same number.
    static func scatter(_ n: Int) -> Double {
        let value: Double = sin(Double(n) * 12.9898) * 43_758.5453
        return value - value.rounded(.down)
    }
}

// MARK: - The pose at one moment

extension PillOpening {
    /// Everything that is the same for all grains of one frame.
    struct Pose: Sendable {
        let clock: Double
        let origin: CGPoint
        let arrival: Arrival
        let squeeze: Double
        let left: Half
        let right: Half
        /// The slow sway of the halves at rest, in radians.
        let leftSway, rightSway: Double

        func half(_ side: Side) -> Half { side == .left ? left : right }
        func sway(_ side: Side) -> Double { side == .left ? leftSway : rightSway }
    }

    /// `time` keeps running once everything has settled: the pill breathes on.
    func pose(_ clock: Double, time: Double) -> Pose {
        let arrival = arrival(clock), away = Self.receded(clock)
        let bob: Double = sin(time * 2 * .pi / 9) * 2.2
        return Pose(clock: clock, origin: CGPoint(x: Double(center.x) + arrival.dx, y: Double(center.y) + arrival.dy + bob), arrival: arrival,
                    squeeze: Self.squeeze(clock), left: half(.left, clock), right: half(.right, clock),
                    leftSway: away * sin(time * 2 * .pi / 14) * 0.03, rightSway: away * sin(time * 2 * .pi / 20) * 0.03)
    }

    /// From the pill's own axis to the field.
    func place(_ x: Double, _ y: Double, _ pose: Pose) -> CGPoint {
        let c = cos(pose.arrival.tilt), s = sin(pose.arrival.tilt), k = pose.arrival.scale
        return CGPoint(x: Double(pose.origin.x) + (x * c - y * s) * k, y: Double(pose.origin.y) + (x * s + y * c) * k)
    }

    /// The same for something that belongs to one of the halves.
    func place(_ x: Double, _ y: Double, in side: Side, _ pose: Pose) -> CGPoint {
        let half = pose.half(side), middle = side.rawValue * length / 4
        let turn = half.turn + pose.sway(side)
        let c = cos(turn), s = sin(turn), from = x - middle
        let rx: Double = from * c - y * s + middle + half.shift
        let ry: Double = from * s + y * c
        return place(rx * (1 - pose.squeeze), ry * (1 + pose.squeeze * 0.6), pose)
    }

    // MARK: Grains

    /// One grain at rest in the closed pill, and what becomes of it.
    struct Grain: Sendable {
        let index: Int
        let x, y: Double
        let alpha, radius: Double
        let phase: Double
        /// It leaves with the molecules; the others stay in their half.
        let free: Bool
        /// 0 at the ends, 1 at the opening.
        let near: Double
        var side: Side { x >= 0 ? .right : .left }
    }

    private static let looks: [(alpha: Double, radius: Double)] = [(0.95, 1.7), (0.55, 1.15), (0.8, 2.1), (0.42, 1.45), (0.7, 1.0)]

    var grains: [Grain] {
        guard length > 60 else { return [] }
        let count = Int((length * radius * 2 / 74).rounded())
        let straight: Double = length / 2 - radius, inner: Double = radius - 5
        return (0..<count).compactMap { i in
            let a = Self.scatter(i * 2 + 7919), b = Self.scatter(i * 2 + 7920)
            let x: Double = (a - 0.5) * (length - 8), y: Double = (b - 0.5) * (radius * 2 - 8)
            let beyond: Double = max(0, abs(x) - straight)
            guard beyond * beyond + y * y <= inner * inner else { return nil }
            let look = Self.looks[min(4, Int(Self.scatter(i * 3 + 17) * 5))]
            let near: Double = 1 - abs(x) / (length / 2)
            return Grain(index: i, x: x, y: y, alpha: look.alpha, radius: look.radius * (0.75 + 0.5 * b), phase: a * 40,
                         free: Self.scatter(i * 5 + 3) < near * 0.95, near: near)
        }
    }

    struct Speck: Sendable, Equatable { let point: CGPoint; let radius, alpha: Double }

    func speck(_ grain: Grain, _ pose: Pose, time: Double) -> Speck {
        let turn: Double = time * 0.35 + grain.phase
        let x: Double = grain.x + cos(turn) * 1.6, y: Double = grain.y + sin(turn * 1.2) * 2
        let half = pose.half(grain.side)
        let since: Double = pose.clock - Self.parts - 0.05 - (1 - grain.near) * 0.5
        guard grain.free, since > 0 else {
            let resting = grain.alpha * half.opacity / 0.92 * pose.arrival.opacity
            return Speck(point: place(x, y, in: grain.side, pose), radius: grain.radius, alpha: resting)
        }
        // First to the opening, then out of it on both sides. A few stay afloat as dust.
        let gone = Self.slow(since / 2.6), inside = 1 - Self.ease(since / 0.45)
        let reach: Double = length * (0.04 + 0.72 * Self.scatter(grain.index * 7 + 1)) * gone
        let spread: Double = (Self.scatter(grain.index * 11 + 5) - 0.5) * 2.5
        let way: Double = grain.y >= 0 ? 1 : -1
        let along: Double = (x + half.shift) * inside + sin(spread) * reach * 1.1
        let point = place(along, y + way * cos(spread) * reach, pose)
        let kept: Double = Self.scatter(grain.index * 17 + 9) < 0.16 ? 0.42 : 0
        let fading: Double = 1 - (1 - kept) * Self.ease((since - 0.7) / 1.7)
        let clear: Double = Self.ease((Double(point.y) - top + 18) / 40)
        return Speck(point: point, radius: grain.radius * (1 - 0.35 * gone), alpha: grain.alpha * fading * clear)
    }
}
