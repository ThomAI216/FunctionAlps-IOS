import CoreGraphics
import Foundation

/// Home's mountain in dots: each takes its colour from the real picture of the hour and flies out of the orb to its own place, where the
/// picture then stands. The picture is read away from the main thread.
struct MountainGrains: Sendable, Equatable {
    struct Place: Sendable, Equatable {
        let mountain: LivingMountain
        let width: Double
        /// How much taller than usual the top of Home is.
        let extra: Double
        let hour: Double
    }

    struct Grain: Sendable, Equatable {
        let x: Double
        let y: Double
        /// Which of `tones` it wears.
        let tone: Int
        /// Its own small delay and where on the orb it sets off.
        let wait: Double
        let turn: Double
        /// It is fainter where the picture melts into the ground.
        let share: Double
    }

    let place: Place
    let grains: [Grain]
    let tones: [SignalRGB]

    static let gap: Double = 8.2
    static let radius: Double = 4.7

    /// `rows`: the picture as it lies at the top of Home, `width` by `height` points, four bytes a point.
    static func make(_ place: Place, pixels: [UInt8], width: Int, height: Int) -> MountainGrains {
        let sky = LivingSky.at(place.hour)
        let shade = SignalRGB(hex: place.mountain.shade)
        let melt = place.mountain.melt.lowerBound + place.extra...place.mountain.melt.upperBound + place.extra
        let shadeEnd: Double = 290 + place.extra
        var tones: [SignalRGB] = [], index: [Int: Int] = [:], grains: [Grain] = []
        var y: Double = gap / 2, row = 0, n = 0
        while Int(y) < height {
            var x: Double = row.isMultiple(of: 2) ? gap / 2 : gap
            while Int(x) < width {
                let at: Int = (Int(y) * width + Int(x)) * 4
                let r: Double = min(1, Double(pixels[at]) / 255 * sky.tint.r), g: Double = min(1, Double(pixels[at + 1]) / 255 * sky.tint.g)
                let b: Double = min(1, Double(pixels[at + 2]) / 255 * sky.tint.b)
                // The shade behind the words, as the picture has it.
                let dim: Double = 0.28 * (1 - FineMath.clamp((y / shadeEnd - 0.68) / 0.32))
                let seen = SignalRGB(r: r, g: g, b: b).mixed(with: shade, dim)
                // Close colours are one, so a whole tone is drawn at once.
                let key: Int = Int(seen.r * 20) * 10_000 + Int(seen.g * 20) * 100 + Int(seen.b * 20)
                let tone: Int
                if let known = index[key] { tone = known } else { tone = tones.count; index[key] = tone; tones.append(seen) }
                let share: Double = 1 - FineMath.clamp((y - melt.lowerBound) / (melt.upperBound - melt.lowerBound))
                if share > 0.02 {
                    let own: Double = Double(n) * 0.618034
                    grains.append(Grain(x: x, y: y, tone: tone, wait: own - own.rounded(.down), turn: Double(n) * 2.39996, share: share))
                }
                n += 1
                x += gap
            }
            y += gap
            row += 1
        }
        return MountainGrains(place: place, grains: grains, tones: tones)
    }

    /// Where a grain is `time` seconds after the first one left, on a way that takes `length`. nil before it leaves.
    static func seen(_ grain: Grain, from orb: OpeningOrb, time: Double, length: Double) -> (x: Double, y: Double, radius: Double, alpha: Double)? {
        let dx: Double = grain.x - orb.x, dy: Double = grain.y - orb.y
        let far: Double = (dx * dx + dy * dy).squareRoot() / 620
        let k: Double = FineMath.clamp((time - far * length * 0.45 - grain.wait * 0.12) / (length * 0.55))
        guard k > 0 else { return nil }
        let e: Double = 1 - pow(1 - k, 4), turn: Double = sin(Double.pi * e) * 0.7, c = cos(turn), s = sin(turn), rim: Double = orb.side * 0.42
        let vx: Double = FineMath.lerp(cos(grain.turn) * rim, dx, e), vy: Double = FineMath.lerp(sin(grain.turn) * rim, dy, e)
        return (orb.x + vx * c - vy * s, orb.y + vx * s + vy * c, FineMath.lerp(1.2, radius, e), min(1, k * 5) * grain.share)
    }
}
