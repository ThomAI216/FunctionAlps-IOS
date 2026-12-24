import Foundation

/// The stars over Home, a tile of the sky at a time: few, and alive (owner, 2026-12-24: they move a little, they shine a little). The
/// whole sky drifts, each star breathes at its own pace, and now and then a large one glints. As the evening goes on more are lit; every
/// star keeps its place among the others. Pure.
enum LivingStars {
    static let tile: Double = 560
    /// The clock of the drawings starts again after this long: whatever moves here is back where it was by then, so nothing jumps.
    static let turn: Double = 3_600
    /// The sky goes on this far past the left edge: a star leaves and comes back out of sight.
    static let margin: Double = 6

    struct Star: Sendable, Equatable {
        /// Its place in the sky's own width, which is wider than the screen.
        let x: Double
        let y: Double
        let radius: Double
        let strength: Double
        let large: Bool
        /// Breaths in one turn of the clock, a whole number, and where in one it starts.
        let breaths: Double
        let phase: Double
    }

    /// A star at one moment, on a page 390 wide. `glint`: 0, or up to 1 while it glints.
    struct Light: Sendable, Equatable {
        let x: Double
        let y: Double
        let radius: Double
        let strength: Double
        let large: Bool
        let glint: Double
    }

    /// The small stars, then the few large ones: a place every so many points, and how many side by side. The large ones have a wider sky,
    /// and cross it in the same time: they go a touch faster, 9 points a minute against 7.
    private static let layers: [(cell: Double, columns: Int)] = [(13, 31), (40, 13)]

    static func span(large: Bool) -> Double {
        let layer = layers[large ? 1 : 0]
        return layer.cell * Double(layer.columns)
    }

    /// `mountain`: they come out below it.
    static func stars(tile index: Int, sky: LivingSky, mountain: Bool) -> [Star] {
        guard sky.night > 0 else { return [] }
        let melt = LivingMountain.evening.melt
        var out: [Star] = []
        for (number, layer) in layers.enumerated() {
            let large = number == 1
            let lit: Double = (large ? 0.02 + 0.52 * sky.night : 0.08 + 0.32 * sky.night) * sky.stars
            let rows = Int(tile / layer.cell)
            for n in 0..<(layer.columns * rows) {
                let k = index * 40_000 + number * 20_000 + n
                guard LivingDice.at(k) < lit else { continue }
                let x: Double = (Double(n % layer.columns) + 0.12 + 0.76 * LivingDice.at(k + 7)) * layer.cell
                let y: Double = (Double(n / layer.columns) + 0.12 + 0.76 * LivingDice.at(k + 5_011)) * layer.cell
                let size: Double = LivingDice.at(k + 9_017)
                var strength: Double = (large ? 0.95 : 0.35 + 0.6 * LivingDice.at(k + 13_005)) * min(1, sky.night * 1.5)
                if mountain { strength *= LivingMath.smooth(melt.lowerBound + 10, melt.upperBound + 20, y + Double(index) * tile) }
                guard strength > 0.03 else { continue }
                // One breath in five to nine seconds.
                let breaths: Double = (400 + 320 * LivingDice.at(k + 17_011)).rounded()
                out.append(Star(x: x, y: y, radius: large ? 1 + 0.7 * size : 0.5 + 0.6 * size, strength: strength, large: large,
                                breaths: breaths, phase: LivingDice.at(k + 21_013) * 2 * .pi))
            }
        }
        return out
    }

    // MARK: One moment

    /// Where the drift has brought a star.
    static func place(_ star: Star, at time: Double) -> Double {
        let span: Double = span(large: star.large)
        let x: Double = star.x - span * time / turn
        return x - (x / span).rounded(.down) * span - margin
    }

    /// `mountain`: Orbi's question stands in the first tile, and the sky leaves it alone.
    static func lights(_ stars: [Star], tile index: Int, mountain: Bool, at time: Double) -> [Light] {
        let glinting = glint(stars, tile: index, at: time)
        return stars.enumerated().compactMap { i, star -> Light? in
            let x: Double = place(star, at: time)
            guard x < LivingPlan.width + margin else { return nil }
            let breath: Double = 0.62 + 0.38 * sin(time * star.breaths * 2 * .pi / turn + star.phase)
            var strength: Double = star.strength * breath
            if mountain, index == 0 { strength *= 1 - 0.62 * LivingMath.box(x, star.y, x0: 258, y0: 450, rx: 170, ry: 72) }
            var shine: Double = 0
            if let glinting, glinting.star == i { shine = glinting.strength }
            return Light(x: x, y: star.y, radius: star.radius, strength: strength, large: star.large, glint: shine)
        }
    }

    /// Every twelve seconds a tile may choose one of its large stars, for under three: rising and going softly. None in the still picture.
    static func glint(_ stars: [Star], tile index: Int, at time: Double) -> (star: Int, strength: Double)? {
        let every: Double = 12, long: Double = 2.8
        guard time != LivingTime.still else { return nil }
        let round: Double = (time / every).rounded(.down)
        let k = index * 977 + Int(round) * 13
        let since: Double = time - round * every - LivingDice.at(k + 31) * (every - long)
        guard since > 0, since < long else { return nil }
        let start: Double = round * every
        // Those well inside the screen.
        let large = stars.indices.filter { i in
            guard stars[i].large, stars[i].strength > 0.4 else { return false }
            let x: Double = place(stars[i], at: start)
            return x > 14 && x < LivingPlan.width - 10
        }
        guard !large.isEmpty else { return nil }
        let chosen = large[min(large.count - 1, Int(LivingDice.at(k) * Double(large.count)))]
        let wave: Double = sin(since / long * .pi)
        return (chosen, wave * wave)
    }
}
