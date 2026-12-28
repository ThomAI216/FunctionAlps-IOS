import CoreGraphics
import Foundation

/// An orb on the screen: its middle and how wide its box is.
struct OpeningOrb: Sendable, Equatable {
    var x: Double
    var y: Double
    var side: Double

    init(x: Double, y: Double, side: Double) {
        self.x = x
        self.y = y
        self.side = side
    }

    init(_ rect: CGRect) {
        self.init(x: Double(rect.midX), y: Double(rect.midY), side: Double(min(rect.width, rect.height)))
    }

    func mixed(with other: OpeningOrb, _ u: Double) -> OpeningOrb {
        OpeningOrb(x: FineMath.lerp(x, other.x, u), y: FineMath.lerp(y, other.y, u), side: FineMath.lerp(side, other.side, u))
    }
}

/// One of the opening's dots as it is drawn.
struct OpeningMark: Sendable, Equatable {
    var x: Double
    var y: Double
    var radius: Double
    var tone: SignalRGB
    var alpha: Double
    /// Out of focus: near the eye, large and soft.
    var soft = false
}

/// The dots that are loose first and weave after. There are two for each dot of the brand's orb: the first half becomes Orbi beside his
/// question, the second the orb in the bottom bar. Pure: the same moment gives the same picture.
enum OpeningDots {
    struct Seed: Sendable {
        let lane: Int
        let segment: Int
        let second: Bool
        /// Its place among its own half, 0…1.
        let order: Double
        /// Where it floats, in shares of half the screen, and how near it is.
        let x: Double
        let y: Double
        let near: Double
        let group: Double
        let hue: SignalRGB?
        let phase: SIMD2<Double>
        let pace: Double
    }

    /// The website's scattered orb: eleven groups around a sphere larger than the screen.
    private static let groups: [SIMD2<Double>] = [
        [0.68, -0.53], [-1.03, -0.41], [0.59, 0.61], [-0.36, 0.75], [-0.92, 0.56], [0.39, -0.95], [1.06, 0.26], [-0.91, 0], [0.17, 1.01], [1.11, -0.18], [-0.19, -0.84],
    ]
    /// The colours of the six signals: thoughts of every kind, which become one.
    private static let hues: [SignalRGB] = [0x8EA2F2, 0xC08CE0, 0xF5A93F, 0xF0967A, 0xF0C860, 0x7FD0A4].map { SignalRGB(hex: $0) }
    static let green = SignalRGB(r: FAOrbMath.tint.r / 255, g: FAOrbMath.tint.g / 255, b: FAOrbMath.tint.b / 255)
    static let white = SignalRGB(r: 1, g: 1, b: 1)

    static let seeds: [Seed] = makeSeeds()

    private static func makeSeeds() -> [Seed] {
        var state = 11
        func next() -> Double {
            state = (state * 16807) % 2147483647
            return Double(state) / 2147483647
        }
        let (lanes, segments, _) = FAOrbMath.lanes(.medium)
        let count = lanes * segments
        return (0..<(count * 2)).map { k in
            let i = k % count, g = k % groups.count
            let near: Double = pow(next(), 1.7), far: Double = 0.25 + next() * 0.75, turn: Double = next() * FineMath.tau
            let alone = next() < 0.26
            let spread: Double = (-2 * log(next() + 1e-6)).squareRoot() * 0.19
            let colored = next() < 0.42
            let away = SIMD2<Double>(cos(turn), sin(turn))
            let place: SIMD2<Double> = alone ? away * (far * 1.2) : groups[g] + away * spread
            return Seed(lane: i / segments, segment: i % segments, second: k >= count, order: Double(i) / Double(count), x: place.x, y: place.y, near: near,
                        group: Double(g) * 1.7, hue: colored ? hues[g % hues.count] : nil,
                        phase: SIMD2<Double>(next() * FineMath.tau, next() * FineMath.tau), pace: 0.5 + next() * 0.8)
        }
    }

    /// Slow, quick, slow.
    static func travel(_ u: Double) -> Double {
        let v = FineMath.clamp(u)
        if v < 0.5 { return 16 * v * v * v * v * v }
        let back: Double = 2 - 2 * v
        return 1 - back * back * back * back * back / 2
    }

    /// Where a loose dot floats. `breath` 0…1: they come a little closer, as one breathes in, before they gather.
    static func loose(_ seed: Seed, since: Double, breath: Double, size: CGSize) -> OpeningMark {
        let w = Double(size.width), h = Double(size.height), k: Double = w / 402
        let reach: Double = 1.04 - 0.1 * breath
        let gx: Double = seed.x + 0.1 * sin(since * 0.42 + seed.group)
        let gy: Double = seed.y + 0.1 * cos(since * 0.37 + seed.group * 1.3)
        let sway: Double = (5 + 16 * seed.near) * k
        let x: Double = w / 2 + gx * reach * 0.622 * w + sin(since * seed.pace * 0.8 + seed.phase.x) * sway
        let y: Double = h * 0.469 + gy * reach * 0.458 * h + cos(since * seed.pace * 0.7 + seed.phase.y) * sway
        let alpha: Double = 0.3 + 0.5 * (1 - abs(seed.near - 0.35))
        return OpeningMark(x: x, y: y, radius: (1.1 + seed.near * 9.5) * k, tone: white, alpha: alpha, soft: seed.near > 0.55)
    }

    /// The brand's own shading: `light` 0 = green on a light page, 1 = white on a dark one. At both ends it is `FAOrbMark.Tone.shade`.
    static func shade(whiteness w: Double, alpha a: Double, light: Double) -> (tone: SignalRGB, alpha: Double) {
        let tint: SignalRGB = green.mixed(with: white, FineMath.clamp(w * 0.8)).mixed(with: white, light)
        return (tint, FineMath.lerp(a, a * (1 - 0.75 * FineMath.clamp(w)), light))
    }

    /// The orb's way to Home.
    struct Landing: Sendable, Equatable {
        var orbi: OpeningOrb
        /// nil: no bar on this page; those dots go out.
        var bar: OpeningOrb?
        /// Seconds since it began.
        var time: Double
        var glide: OpeningScript.Span
        var tone: OpeningScript.Span
        /// Orbi is white on a dark ground, green on a light one.
        var light: Double
    }

    /// Every dot at one moment. `since`: seconds since the opening began. `clock`: seconds on the wall, which every orb on screen shares.
    static func marks(since: Double, clock: Double, gather: OpeningScript.Span, centre: OpeningOrb, landing: Landing?, size: CGSize) -> [OpeningMark] {
        let wave: Double = FAOrbMath.moment(clock)
        let breath: Double = sin(FineMath.clamp(since / max(0.01, gather.start)) * Double.pi / 2)
        let come: Double = FineMath.smooth(FineMath.clamp(since / 0.5))
        let tone: Double = landing.map { FineMath.smooth($0.tone.part($0.time)) } ?? 0
        var middle = centre
        middle.side *= 1 + 0.025 * sin(since * 1.6)
        return seeds.map { seed in
            let late: Double = 0.22 * (1 - seed.near) + 0.16 * seed.order
            let k: Double = travel((since - gather.start - late * gather.length * 0.6) / (gather.length * (1 - late * 0.6)))
            var orb = middle, moved: Double = 0, light: Double = 1, there: Double = 1
            if let landing {
                // Each strand follows a little after the one before: the orb trails like water.
                let start: Double = landing.glide.start + seed.order * 0.13 + (seed.second ? 0.05 : 0)
                moved = travel((landing.time - start) / landing.glide.length)
                if seed.second {
                    if let bar = landing.bar { orb = middle.mixed(with: bar, moved) } else { there = 1 - moved }
                    // On its way down it crosses the light part of the page, and is white again in the bar.
                    light = FineMath.lerp(1, landing.light, tone * (1 - moved))
                } else {
                    orb = middle.mixed(with: landing.orbi, moved)
                    orb.y -= sin(Double.pi * moved) * 26
                    light = FineMath.lerp(1, landing.light, tone)
                }
            }
            // The two halves stand between each other's dots until they part.
            let p = FAOrbMath.dot(lane: seed.lane, segment: seed.segment, t: wave, shift: seed.second ? 0.5 * (1 - moved) : 0)
            let scale: Double = orb.side / FAOrbMath.box
            let shown = shade(whiteness: p.w, alpha: p.a, light: light)
            let x: Double = orb.x + p.x * scale, y: Double = orb.y + p.y * scale
            guard k < 1 else { return OpeningMark(x: x, y: y, radius: p.r * scale, tone: shown.tone, alpha: shown.alpha * there * come) }
            let from = loose(seed, since: since, breath: breath, size: size)
            // On the way in they turn around the middle: one movement, not six hundred.
            let turn: Double = sin(Double.pi * k) * 0.85, c = cos(turn), s = sin(turn)
            let vx: Double = FineMath.lerp(from.x, x, k) - orb.x, vy: Double = FineMath.lerp(from.y, y, k) - orb.y
            let first: SignalRGB = seed.hue?.mixed(with: white, 0.25) ?? white
            let soft = from.soft && k < 0.75
            let alpha: Double = FineMath.lerp(from.alpha, shown.alpha, k) * come * (soft ? 0.8 : 1)
            return OpeningMark(x: orb.x + vx * c - vy * s, y: orb.y + vx * s + vy * c, radius: FineMath.lerp(from.radius, p.r * scale, k),
                               tone: first.mixed(with: shown.tone, k), alpha: alpha, soft: soft)
        }
    }

    /// Dots that run from the orb to the upper edge and the sides of a card and draw it.
    static func outline(_ card: CGRect, floor: Double, from: OpeningOrb, time: Double, start: Double, length: Double) -> [OpeningMark] {
        let count = 150
        let x0 = Double(card.minX), x1 = Double(card.maxX), top = Double(card.minY), side: Double = max(0, floor - top)
        let whole: Double = side * 2 + (x1 - x0)
        guard whole > 0, side > 0 else { return [] }
        return (0..<count).compactMap { i in
            let u: Double = Double((i * 7) % count) / Double(count)
            let k: Double = FineMath.clamp((time - start - u * 0.35) / length)
            guard k > 0 else { return nil }
            let e: Double = 1 - pow(1 - k, 4)
            let s: Double = Double(i) / Double(count) * whole
            let place: (x: Double, y: Double) = s < side ? (x0, top + side - s) : s < side + (x1 - x0) ? (x0 + s - side, top) : (x1, top + s - side - (x1 - x0))
            return OpeningMark(x: FineMath.lerp(from.x, place.x, e), y: FineMath.lerp(from.y, place.y, e) - sin(Double.pi * e) * 40, radius: 1.6, tone: white, alpha: e)
        }
    }
}
