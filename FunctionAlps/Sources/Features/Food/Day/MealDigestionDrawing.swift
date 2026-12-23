import SwiftUI

/// The estimated way of one meal through digestion, as the server gives it (`member_meal_digestion`), made ready to draw. The drawing only
/// shows it: how long it takes and why is said by the page.
struct MealDigestion: Equatable, Sendable {
    /// The first bite, in hours after midnight.
    let start: Double
    /// Hours from the first bite to the end of the estimate, and between two values.
    let length: Double
    let step: Double
    /// Each from 0 to about 1, from the first bite on: the share still being digested, then how high each line stands.
    let going: [Double]
    let protein: [Double]
    let carbs: [Double]
    let fat: [Double]

    /// The grams of a usual meal: a line reaches its full height there, and is lower when there is less.
    static let usual: (protein: Double, carbs: Double, fat: Double) = (34, 78, 28)

    /// `digestion` and the three curves are the lists of the answer, every `stepMinutes` from the meal's hour. The curves tell only when each
    /// one arrives; how high it stands comes from the grams.
    init(start: Double, drawnMinutes: Int, stepMinutes: Int, digestion: [Double], protein: [Double], carbs: [Double], fat: [Double],
         grams: (protein: Double, carbs: Double, fat: Double)) {
        self.start = start
        length = Double(max(15, drawnMinutes)) / 60
        step = Double(max(1, stepMinutes)) / 60
        going = digestion.map { min(1, max(0, $0)) }
        self.protein = Self.scaled(protein, to: grams.protein / Self.usual.protein)
        self.carbs = Self.scaled(carbs, to: grams.carbs / Self.usual.carbs)
        self.fat = Self.scaled(fat, to: grams.fat / Self.usual.fat)
    }

    private static func scaled(_ curve: [Double], to share: Double) -> [Double] {
        guard let peak = curve.max(), peak > 0, share.isFinite else { return [] }
        let full: Double = min(1.05, max(0, share))
        return curve.map { max(0, $0) / peak * full }
    }

    /// The hours at the two ends of the line.
    var first: Double { start - 0.5 }
    var last: Double { start + length + 0.5 }

    /// The value `away` hours after the first bite, drawn smoothly through the steps; nothing before it and after the last one.
    func value(_ samples: [Double], at away: Double) -> Double {
        let place: Double = away / step
        guard place > -1, place < Double(samples.count) else { return 0 }
        let left = Int(place.rounded(.down))
        func at(_ i: Int) -> Double { samples.indices.contains(i) ? samples[i] : 0 }
        let t: Double = place - Double(left)
        // Catmull-Rom: through every step without a corner.
        let a: Double = at(left - 1)
        let b: Double = at(left)
        let c: Double = at(left + 1)
        let d: Double = at(left + 2)
        let line: Double = (c - a) * 0.5 * t
        let square: Double = (a - b * 2.5 + c * 2 - d * 0.5) * t * t
        let cube: Double = ((d - a) * 0.5 + (b - c) * 1.5) * t * t * t
        return max(0, b + line + square + cube)
    }

    struct HourLabel: Equatable, Sendable, Identifiable {
        let text: String
        /// Its middle, in points.
        let x: Double
        var id: String { text }
    }

    /// The first bite, then round hours: as many as stand apart from each other, five at most.
    func labels(width: Double, inset: Double, label: Double) -> [HourLabel] {
        guard width > label + 8 else { return [] }
        func place(_ hour: Double) -> Double { inset + (hour - first) / (last - first) * (width - inset * 2) }
        func text(_ hour: Double) -> String { DialClock.text(Int((hour * 60).rounded())) }
        let bite = HourLabel(text: text(start), x: max(label / 2 + 4, place(start)))
        for every in [0.5, 1, 2, 3] {
            var hour: Double = ((start / every).rounded(.down) + 1) * every
            var round: [HourLabel] = []
            while hour < last {
                let x = place(hour)
                if x >= bite.x + label + 6, x + label / 2 <= width - 4 { round.append(HourLabel(text: text(hour), x: x)) }
                hour += every
            }
            let apart: Double = every / (last - first) * (width - inset * 2)
            if round.count <= 4, apart >= label + 6 { return [bite] + round }
        }
        return [bite]
    }
}

/// One meal going through (approved drawing, 2026-12-23): it rises in orange, digestion fades behind it, and carbs, protein and fats pass
/// one after the other. The hours stand under it. It fills its frame and takes no touches; the page says the estimate in words.
struct MealDigestionDrawing: View {
    let digestion: MealDigestion
    @ScaledMetric(relativeTo: .caption) private var label: CGFloat = 38

    var body: some View {
        VStack(spacing: 2) {
            FoodLivingCanvas { context, size, time, _ in
                MealDigestionPainter(digestion: digestion, size: size, time: time).draw(in: &context)
            }
            GeometryReader { geo in
                ForEach(digestion.labels(width: Double(geo.size.width), inset: MealDigestionPainter.inset, label: Double(label))) { hour in
                    Text(hour.text).font(FATypography.sans(12.5, relativeTo: .caption)).monospacedDigit()
                        .lineLimit(1).fixedSize()
                        .position(x: CGFloat(hour.x), y: label * 0.21)
                }
            }
            .frame(height: label * 0.42)
        }
        .foregroundStyle(Color.white)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct MealDigestionPainter {
    let digestion: MealDigestion
    let width: Double
    let height: Double
    let time: Double

    static let inset: Double = 16

    init(digestion: MealDigestion, size: CGSize, time: Double) {
        self.digestion = digestion
        self.time = time
        width = Double(size.width)
        height = Double(size.height)
    }

    private var room: Double { width - Self.inset * 2 }
    private var span: Double { digestion.last - digestion.first }
    /// Room for four rows of dots under the line.
    private var base: Double { height * 0.84 }
    private var top: Double { base - 8 }

    /// Hours after the first bite at a point across.
    private func away(_ x: Double) -> Double { digestion.first + (x - Self.inset) / room * span - digestion.start }

    func draw(in context: inout GraphicsContext) {
        guard width > 60, height > 60, span > 0 else { return }
        glow(in: &context)
        ticks(in: &context)
        line(digestion.carbs, FoodDayInk.carbs, order: 0, reach: 0.94, in: &context)
        line(digestion.protein, FoodDayInk.protein, order: 1, reach: 0.66, in: &context)
        line(digestion.fat, FoodDayInk.fat, order: 2, reach: 0.56, in: &context)
    }

    private func glow(in context: inout GraphicsContext) {
        let x: Double = Self.inset + (digestion.start - digestion.first) / span * room + 10
        let alpha: Double = 0.5 + 0.08 * sin(time * 1.2)
        let fade = Gradient(colors: [FoodDayInk.color(FoodDayInk.meal, alpha), FoodDayInk.color(FoodDayInk.meal, 0)])
        let rect = CGRect(x: 0, y: base - 120, width: x + 120, height: 120)
        context.fill(Path(rect), with: .radialGradient(fade, center: CGPoint(x: x, y: base), startRadius: 0, endRadius: 120))
    }

    private func ticks(in context: inout GraphicsContext) {
        let count = max(1, Int((room / 5.2).rounded()))
        let pen = StrokeStyle(lineWidth: 2.3, lineCap: .round)
        for i in 0...count {
            let x: Double = Self.inset + Double(i) / Double(count) * room
            let hours: Double = away(x)
            let near: Double = (hours - 0.12) / 0.24
            let meal: Double = exp(-near * near)
            // The stomach fills with the first bites.
            let going: Double = hours > 0 ? digestion.value(digestion.going, at: hours) * (1 - exp(-hours * 3)) : 0
            let quiet: Bool = meal + going < 0.03
            let sway: Double = 1 + 0.06 * sin(time * 1.7 + Double(i) * 0.6)
            let tall: Double = max(2.5, min(1, meal * 0.74 + going * 0.5) * top * sway)
            let color = quiet ? FoodDayInk.white : FoodDayInk.tick(meal / (meal + going + 0.0001))
            var path = Path()
            path.move(to: CGPoint(x: x, y: base))
            path.addLine(to: CGPoint(x: x, y: base - tall))
            context.stroke(path, with: FoodDayInk.shade(color, quiet ? 0.32 : 0.95), style: pen)
            dots(going, x: x, index: i, in: &context)
        }
    }

    private func dots(_ going: Double, x: Double, index: Int, in context: inout GraphicsContext) {
        for row in 0..<Int((going * 4).rounded()) {
            let depth = Double(row)
            let twinkle: Double = 0.75 + 0.25 * sin(time * 2.2 - depth * 0.9 + Double(index) * 0.35)
            let radius: Double = 1.5 - depth * 0.15
            let y: Double = base + 8 + depth * 5.6
            let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: rect), with: FoodDayInk.shade(FoodDayInk.digestion, (0.85 - depth * 0.16) * twinkle))
        }
    }

    private func line(_ samples: [Double], _ color: FoodDayInk.RGB, order: Double, reach: Double, in context: inout GraphicsContext) {
        let pen = FoodLinePen(color: color, order: order, inset: Self.inset, room: room, time: time, drift: 3.6, line: 2, points: 3, radius: 2.9, speed: 0.034)
        // Past the end of the estimate a line goes on, but fades.
        let end: Double = (digestion.start + digestion.length - digestion.first) / span
        let fade = Gradient(stops: [
            .init(color: FoodDayInk.color(color, 0.97), location: 0),
            .init(color: FoodDayInk.color(color, 0.97), location: CGFloat(end)),
            .init(color: FoodDayInk.color(color, 0.2), location: 1),
        ])
        let shading = GraphicsContext.Shading.linearGradient(fade, startPoint: CGPoint(x: Self.inset, y: 0), endPoint: CGPoint(x: width - Self.inset, y: 0))
        pen.draw(in: &context, shading: shading, y: { x in
            let rise: Double = digestion.value(samples, at: away(x)) * reach * (top - 34)
            let float: Double = sin(x * 0.03 + time * 0.8 + order * 2) * 2
            let rest: Double = base - 12 - order * 5
            return rest - rise - float
        }, light: { _ in 1 })
    }
}
