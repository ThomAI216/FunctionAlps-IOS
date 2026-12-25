import SwiftUI

/// The colours of the food day: the same in the drawings, their legend and the five small instruments.
enum FoodDayInk {
    typealias RGB = (r: Double, g: Double, b: Double)

    static let meal: RGB = (1, 0.541, 0.239)
    static let sun: RGB = (1, 0.808, 0.431)
    static let white: RGB = (1, 1, 1)
    static let protein: RGB = (1, 0.588, 0.667)
    static let carbs: RGB = (0.478, 0.729, 1)
    static let fat: RGB = (1, 0.886, 0.361)
    static let fibre: RGB = (0.627, 0.886, 0.549)
    static let micros: RGB = (0.839, 0.627, 1)
    /// What runs under the curve: the warm yellow of the drinks, and the supplements' own blue.
    static let caffeine: RGB = (1, 0.788, 0.541)
    static let supplement: RGB = (0.604, 0.824, 1)
    /// Digestion is the day's circle's own colour.
    static var digestion: RGB { DialTint.rgb(.digesting) }

    static func color(_ ink: RGB, _ alpha: Double = 1) -> Color {
        Color(.sRGB, red: ink.r, green: ink.g, blue: ink.b, opacity: min(1, max(0, alpha)))
    }

    static func shade(_ ink: RGB, _ alpha: Double) -> GraphicsContext.Shading { .color(color(ink, alpha)) }

    static func mix(_ a: RGB, _ b: RGB, _ share: Double) -> RGB {
        (a.r + (b.r - a.r) * share, a.g + (b.g - a.g) * share, a.b + (b.b - a.b) * share)
    }

    /// A tick's colour: digestion, then sun, then the meal itself, by how much of it is the meal (0 to 1).
    static func tick(_ warm: Double) -> RGB {
        warm > 0.5 ? mix(sun, meal, (warm - 0.5) * 2) : mix(digestion, sun, warm * 2)
    }
}

/// One of the living lines of protein, carbs or fats: three faint echoes, the line itself, and points travelling on it.
struct FoodLinePen {
    let color: FoodDayInk.RGB
    /// 0, 1, 2: the lines never move in step.
    let order: Double
    let inset: Double
    let room: Double
    let time: Double
    /// The echoes' drift, the line's width, how many points travel, how large, and how fast.
    let drift: Double
    let line: Double
    let points: Int
    let radius: Double
    let speed: Double

    func dot(_ x: Double, _ y: Double, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    /// `y` gives the line's height at a point across, `light` how bright a travelling point is there (0 to 1).
    func draw(in context: inout GraphicsContext, shading: GraphicsContext.Shading, y: (Double) -> Double, light: (Double) -> Double) {
        let count = max(2, Int(room / 2.5))
        var spots: [CGPoint] = []
        for i in 0...count {
            let x: Double = inset + Double(i) / Double(count) * room
            spots.append(CGPoint(x: x, y: y(x)))
        }
        for echo in 1..<4 {
            let far = Double(echo)
            let ghost: [CGPoint] = spots.map { spot in
                let x = Double(spot.x)
                let sway: Double = sin(x * 0.022 + time * 0.5 + far * 1.3 + order) * far * drift
                return CGPoint(x: x, y: Double(spot.y) + sway)
            }
            var path = Path()
            path.addLines(ghost)
            // The echoes fade where the line fades.
            var faint = context
            faint.opacity = 0.21 - far * 0.045
            faint.stroke(path, with: shading, lineWidth: 1)
        }
        var path = Path()
        path.addLines(spots)
        context.stroke(path, with: shading, style: StrokeStyle(lineWidth: CGFloat(line), lineCap: .round, lineJoin: .round))
        for i in 0..<points {
            let way: Double = time * speed * (1 + order * 0.16) + Double(i) / Double(points) + order * 0.09
            let q: Double = way.truncatingRemainder(dividingBy: 1)
            let x: Double = inset + q * room
            let alpha: Double = min(1, q * 12, (1 - q) * 12) * light(x)
            let height = y(x)
            context.fill(dot(x, height, radius * 2.8), with: FoodDayInk.shade(color, 0.2 * alpha))
            context.fill(dot(x, height, radius), with: FoodDayInk.shade(FoodDayInk.white, alpha))
        }
    }
}
