import Foundation

/// One drawing at one place of a page: it rests by itself once it has left the screen.
struct LivingRegion: Identifiable, Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        /// A sheet of linked points. `titled`: it dims behind the page's title.
        case net(strength: Double, seed: Double, titled: Bool)
        case tide(seed: Double)
        case meal(tile: Int)
        case stars(tile: Int)
    }

    let kind: Kind
    /// In points of a page 390 wide, from the very top of the page.
    let top: Double
    let height: Double

    var id: Double { top }
}

/// Which drawings live on which page, and where. Pure: the page and its length in, places out.
enum LivingPlan {
    /// Everything is laid out for a page this wide, and scaled to the phone.
    static let width: Double = 390

    static func regions(_ page: LivingPage, length: Double) -> [LivingRegion] {
        switch page {
        case .library: nets(length)
        case .trends: tides(length)
        case .food: tiles(length, high: LivingMeal.tile, margin: LivingMeal.margin) { .meal(tile: $0) }
        case .home(let hour):
            LivingHour.isDark(hour) ? tiles(length, high: LivingStars.tile, margin: 0) { .stars(tile: $0) } : []
        }
    }

    /// The first from the very top to about 440, then a fainter one roughly every screen and a half.
    private static func nets(_ length: Double) -> [LivingRegion] {
        var out = [LivingRegion(kind: .net(strength: 1, seed: 0, titled: true), top: 0, height: LivingNet.height)]
        var y: Double = 1080, seed: Double = 2.1
        while y < length - 420 {
            out.append(LivingRegion(kind: .net(strength: 0.4, seed: seed, titled: false), top: y, height: LivingNet.height))
            y += 760
            seed += 2.1
        }
        return out
    }

    /// The tide of the score is the page's own (`LivingTide`, under the curve, to about 850): these come back further on, all the way down.
    private static func tides(_ length: Double) -> [LivingRegion] {
        var out: [LivingRegion] = []
        var y: Double = 1_000, seed: Double = 9.3
        while y < length - 260 {
            out.append(LivingRegion(kind: .tide(seed: seed), top: y, height: LivingSea.height))
            y += 400
            seed += 9.3
        }
        return out
    }

    /// Side by side down the page; `margin` lets what drifts cross from one to the next.
    private static func tiles(_ length: Double, high: Double, margin: Double, _ kind: (Int) -> LivingRegion.Kind) -> [LivingRegion] {
        let count: Int = max(1, Int((length / high).rounded(.up)))
        return (0..<min(count, 40)).map { LivingRegion(kind: kind($0), top: Double($0) * high - margin, height: high + 2 * margin) }
    }
}

/// Chance that is the same every time: 0 to 1 for a number.
enum LivingDice {
    static func at(_ i: Int) -> Double {
        let x: Double = sin(Double(i) * 127.1 + 11.7) * 43758.5453
        return x - x.rounded(.down)
    }
}

/// Small sums the drawings share.
enum LivingMath {
    static func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let u: Double = min(1, max(0, (x - a) / (b - a)))
        return u * u * (3 - 2 * u)
    }

    /// 1 in the middle of a box, 0 outside it, soft at its edge.
    static func box(_ x: Double, _ y: Double, x0: Double, y0: Double, rx: Double, ry: Double) -> Double {
        let dx: Double = pow((x - x0) / rx, 4), dy: Double = pow((y - y0) / ry, 4)
        return exp(-dx - dy)
    }
}
