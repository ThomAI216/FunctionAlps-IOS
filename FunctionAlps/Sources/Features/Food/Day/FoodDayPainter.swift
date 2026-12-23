import SwiftUI

/// The food day in lines and points (approved drawing, 2026-12-23): each meal rises in orange, its digestion follows, and protein, carbs
/// and fats run over it as three lines with points travelling on them. What is eaten is bright, what is still to come is fainter.
struct FoodDayPainter {
    let picture: FoodDayPicture
    let width: Double
    let height: Double
    let time: Double

    private let small: Bool
    private let inset: Double
    /// The line everything stands on, and the room above it.
    private let base: Double
    private let top: Double

    init(picture: FoodDayPicture, size: CGSize, time: Double) {
        self.picture = picture
        self.time = time
        width = Double(size.width)
        height = Double(size.height)
        small = Self.isSmall(height)
        inset = Self.inset(height)
        base = height * (small ? 0.8 : 0.74)
        top = base - (small ? 5 : 10)
    }

    static func isSmall(_ height: Double) -> Bool { height < 130 }
    static func inset(_ height: Double) -> Double { isSmall(height) ? 6 : 14 }
    /// Where the hours are written, under the digestion's dots of the fullest meal.
    static func hoursTop(_ height: Double) -> Double { height * 0.74 + 40 }

    private var room: Double { width - inset * 2 }
    private func x(_ hour: Double) -> Double { inset + picture.share(hour) * room }
    private func hour(_ x: Double) -> Double { picture.first + (x - inset) / room * (picture.last - picture.first) }

    private func dot(_ x: Double, _ y: Double, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    private func ink(_ color: FoodDayInk.RGB, _ alpha: Double) -> GraphicsContext.Shading { FoodDayInk.shade(color, alpha) }

    func draw(in context: inout GraphicsContext) {
        guard width > 60, height > 40 else { return }
        for band in picture.training { training(band, in: &context) }
        for meal in picture.meals { glow(meal, in: &context) }
        ticks(in: &context)
        for meal in picture.meals { mark(meal, in: &context) }
        for line in Line.all { draw(line, in: &context) }
        for mark in picture.marks { FoodMarkPainter(mark: mark, x: x(mark.hour), base: base, small: small, past: mark.hour <= picture.now, time: time).draw(in: context) }
        clock(in: &context)
    }

    // MARK: Training and the glow under a meal

    private func training(_ band: FoodDayPicture.Band, in context: inout GraphicsContext) {
        let from: Double = x(band.from)
        let to: Double = min(width - 2, x(band.to))
        let high: Double = small ? 4 : 14
        let tall: Double = (base - high) * (band.light ? 0.5 : 1)
        let rect = CGRect(x: from, y: base - tall, width: max(small ? 5 : 9, to - from), height: tall)
        let fade = Gradient(colors: [Color.white.opacity(0), Color.white.opacity(0.26)])
        let shading = GraphicsContext.Shading.linearGradient(fade, startPoint: CGPoint(x: from, y: base - tall), endPoint: CGPoint(x: from, y: base))
        context.fill(Path(roundedRect: rect, cornerRadius: small ? 4 : 8), with: shading)
    }

    private func glow(_ meal: FoodDayPicture.Meal, in context: inout GraphicsContext) {
        let size: Double = meal.size
        guard size > 0.02 else { return }
        let middle = CGPoint(x: x(meal.hour + 0.15), y: base)
        let radius: Double = (small ? 26 : 58) * (0.6 + 0.5 * size)
        let breath: Double = 0.07 * sin(time * 1.3 + meal.hour)
        let alpha: Double = (0.34 + 0.21 * meal.light + breath) * min(1, meal.presence)
        let fade = Gradient(colors: [FoodDayInk.color(FoodDayInk.meal, alpha), FoodDayInk.color(FoodDayInk.meal, 0)])
        let rect = CGRect(x: Double(middle.x) - radius, y: base - radius, width: radius * 2, height: radius)
        context.fill(Path(rect), with: .radialGradient(fade, center: middle, startRadius: 0, endRadius: CGFloat(radius)))
    }

    // MARK: Meals and digestion

    private struct Tick {
        var meal = 0.0
        var digestion = 0.0
        /// The digestion of a meal whose amounts are not known: only its hours are drawn.
        var hours = 0.0
        /// 1 where everything here was eaten, 0 where it is still to come.
        var light = 0.0
    }

    private func tick(at hour: Double) -> Tick {
        var tick = Tick()
        var sum = 0.0
        var lit = 0.0
        for meal in picture.meals {
            let away: Double = hour - meal.hour
            guard away > -1.5, away < meal.digestion else { continue }
            let size: Double = meal.size
            let near: Double = away / 0.42
            let rise: Double = exp(-near * near) * size
            var after = 0.0
            if away > 0 {
                let left: Double = 1 - away / meal.digestion
                let shape: Double = (1 - exp(-away * 3)) * pow(left, 1.25)
                after = shape * size
                let unknown: Double = (1 - meal.known) * meal.digests * meal.presence
                tick.hours = max(tick.hours, unknown * min(1, away * 3) * min(1, left * 4))
            }
            tick.meal += rise
            tick.digestion = max(tick.digestion, after)
            sum += rise + after
            lit += (rise + after) * meal.light
        }
        tick.light = sum > 0.0001 ? lit / sum : 0
        return tick
    }

    private func ticks(in context: inout GraphicsContext) {
        let count = Int((room / (small ? 4 : 4.4)).rounded())
        let pen = StrokeStyle(lineWidth: small ? 1.7 : 2.1, lineCap: .round)
        let least: Double = small ? 1.5 : 2.5
        var rest = Path()
        for i in 0...count {
            let q: Double = Double(i) / Double(count)
            let px: Double = inset + q * room
            let hour: Double = picture.first + q * (picture.last - picture.first)
            let tick = self.tick(at: hour)
            let sum: Double = tick.meal + tick.digestion
            // A meal is bright once it is eaten; the digestion still ahead of the clock a little less.
            let on: Double = 0.52 + tick.light * (hour <= picture.now ? 0.48 : 0.18)
            if sum < 0.03 {
                rest.move(to: CGPoint(x: px, y: base))
                rest.addLine(to: CGPoint(x: px, y: base - least))
            } else {
                let sway: Double = 1 + 0.07 * sin(time * 1.7 + Double(i) * 0.6)
                let tall: Double = min(1, tick.meal * 0.66 + tick.digestion * 0.36) * top * sway
                var path = Path()
                path.move(to: CGPoint(x: px, y: base))
                path.addLine(to: CGPoint(x: px, y: base - max(least, tall)))
                context.stroke(path, with: ink(FoodDayInk.tick(tick.meal / (sum + 0.0001)), on), style: pen)
            }
            digestion(tick, x: px, index: i, on: on, in: &context)
        }
        context.stroke(rest, with: ink(FoodDayInk.white, 0.3), style: pen)
    }

    /// Dots under the line, fewer as the meal goes down.
    private func digestion(_ tick: Tick, x: Double, index: Int, on: Double, in context: inout GraphicsContext) {
        let rows = Int((tick.digestion * (small ? 3 : 6)).rounded())
        let wave: Double = Double(index) * 0.35
        for row in 0..<max(rows, tick.hours > 0.02 ? 1 : 0) {
            let depth = Double(row)
            let twinkle: Double = 0.75 + 0.25 * sin(time * 2.2 - depth * 0.9 + wave)
            let strength: Double = row < rows ? on * (0.85 - depth * 0.12) : 0.5 * tick.hours
            let y: Double = base + (small ? 5 : 8) + depth * (small ? 4 : 5.6)
            let radius: Double = max(0.6, (small ? 1.15 : 1.5) - depth * 0.13)
            context.fill(dot(x, y, radius), with: ink(FoodDayInk.digestion, strength * twinkle))
        }
    }

    /// The hour of a meal whose amounts nobody knows: a point on the line, full once eaten.
    private func mark(_ meal: FoodDayPicture.Meal, in context: inout GraphicsContext) {
        let shown: Double = (1 - meal.known) * meal.presence
        guard shown > 0.02 else { return }
        let px: Double = x(meal.hour)
        let radius: Double = (small ? 2.6 : 4) + 0.4 * sin(time * 1.3 + meal.hour)
        let quiet: Double = meal.state == .passed ? 0.45 : 0.85
        context.fill(dot(px, base, radius), with: ink(FoodDayInk.meal, shown * meal.light))
        context.stroke(dot(px, base, radius), with: ink(FoodDayInk.meal, shown * quiet), lineWidth: small ? 1.2 : 1.6)
    }

    // MARK: Protein, carbs and fats

    private struct Line: Sendable {
        let color: FoodDayInk.RGB
        let grams: @Sendable (FoodDayPicture.Meal) -> Double
        /// The grams that fill its height, how wide it runs and how late it peaks: a drawing, not a measure.
        let full: Double
        let wide: Double
        let lag: Double
        let reach: Double
        let order: Double

        static let all: [Line] = [
            Line(color: FoodDayInk.protein, grams: { $0.protein }, full: 34, wide: 1.15, lag: 0.95, reach: 0.5, order: 0),
            Line(color: FoodDayInk.carbs, grams: { $0.carbs }, full: 78, wide: 0.85, lag: 0.8, reach: 0.62, order: 1),
            Line(color: FoodDayInk.fat, grams: { $0.fat }, full: 28, wide: 1.6, lag: 1.15, reach: 0.4, order: 2),
        ]
    }

    private func y(_ line: Line, at x: Double) -> Double {
        let hour = self.hour(x)
        var sum = 0.0
        for meal in picture.meals {
            let away: Double = hour - meal.hour - line.lag * 0.55
            let near: Double = away / (away < 0 ? line.wide * 0.55 : line.wide)
            sum += line.grams(meal) / line.full * meal.presence * exp(-near * near)
        }
        let rest: Double = base - (small ? 6 : 12) - line.order * (small ? 4 : 11)
        let float: Double = sin(x * 0.03 + time * 0.8 + line.order * 2) * (small ? 1.2 : 2.6)
        return rest - min(1.1, sum) * top * line.reach - float
    }

    /// Bright where the food was eaten, fainter where it is only planned, and gone around a meal whose amounts are not known.
    private func strength(_ hour: Double) -> Double {
        var gap = 1.0
        var eaten = 0.0
        var planned = 0.0
        for meal in picture.meals {
            let away: Double = (hour - meal.hour - 0.5) / 1.1
            let near: Double = exp(-away * away) * meal.presence
            gap *= 1 - near * (1 - meal.known) * (meal.state == .passed ? 0.6 : 0.95)
            planned += near * meal.known * (1 - meal.light)
            eaten += near * meal.known * meal.light
        }
        let past: Double = 0.95 - 0.35 * planned / (eaten + planned + 0.05)
        return (hour <= picture.now ? past : 0.6) * gap
    }

    private func fade(_ line: Line) -> GraphicsContext.Shading {
        let steps = 40
        let here: Double = picture.share(picture.now)
        var stops: [Gradient.Stop] = []
        for i in 0...steps {
            let q: Double = Double(i) / Double(steps)
            // The step from now to later stands exactly at the clock.
            if here > Double(i - 1) / Double(steps), here > 0, here <= q {
                stops.append(stop(line, at: here, hour: picture.now))
                stops.append(stop(line, at: here, hour: picture.now + 0.01))
            }
            stops.append(stop(line, at: q, hour: picture.first + q * (picture.last - picture.first)))
        }
        return .linearGradient(Gradient(stops: stops), startPoint: CGPoint(x: inset, y: 0), endPoint: CGPoint(x: width - inset, y: 0))
    }

    private func stop(_ line: Line, at place: Double, hour: Double) -> Gradient.Stop {
        Gradient.Stop(color: FoodDayInk.color(line.color, strength(hour)), location: CGFloat(place))
    }

    private func draw(_ line: Line, in context: inout GraphicsContext) {
        let pen = FoodLinePen(color: line.color, order: line.order, inset: inset, room: room, time: time, drift: small ? 1.6 : 4,
                              line: small ? 1.3 : 1.7, points: 4, radius: small ? 1.9 : 2.7, speed: 0.028)
        pen.draw(in: &context, shading: fade(line), y: { y(line, at: $0) }, light: { x in
            let hour = self.hour(x)
            return min(1, strength(hour) / 0.6) * (hour <= picture.now ? 1 : 0.8)
        })
    }

    // MARK: Now

    private func clock(in context: inout GraphicsContext) {
        let px: Double = x(picture.now)
        var path = Path()
        path.move(to: CGPoint(x: px, y: small ? 16 : 8))
        path.addLine(to: CGPoint(x: px, y: base))
        context.stroke(path, with: ink(FoodDayInk.white, 0.9), lineWidth: 1.2)
        context.fill(dot(px, base, small ? 2.6 : 3.8), with: ink(FoodDayInk.white, 1))
        context.fill(dot(px, base, small ? 6 : 9), with: ink(FoodDayInk.white, 0.22 + 0.12 * sin(time * 2.4)))
    }
}

/// What else the day held, small above the line with a dotted drop to its hour: a capsule for a supplement, a bean for a coffee, a drop
/// for another drink, a spark for how the member's energy was.
struct FoodMarkPainter {
    let mark: FoodDayPicture.Mark
    let x: Double
    let base: Double
    let small: Bool
    let past: Bool
    let time: Double

    private var white: GraphicsContext.Shading { FoodDayInk.shade(FoodDayInk.white, 1) }

    func draw(in context: GraphicsContext) {
        let y: Double = 20 + sin(time * 1.1 + mark.hour * 2) * (small ? 0.8 : 1.6)
        var layer = context
        layer.opacity = past ? 1 : 0.6
        var stem = Path()
        stem.move(to: CGPoint(x: x, y: y + (small ? 9 : 12)))
        stem.addLine(to: CGPoint(x: x, y: base - 4))
        layer.stroke(stem, with: FoodDayInk.shade(FoodDayInk.white, 0.5), style: StrokeStyle(lineWidth: 1.1, lineCap: .round, dash: [1.5, 4]))
        layer.translateBy(x: CGFloat(x), y: CGFloat(y))
        if small { layer.scaleBy(x: 0.72, y: 0.72) }
        switch mark.kind {
        case .supplement: capsule(&layer)
        case .coffee: bean(&layer)
        case .drink: drop(&layer)
        case .energy: spark(&layer)
        }
    }

    private func capsule(_ layer: inout GraphicsContext) {
        layer.rotate(by: .radians(0.7))
        layer.fill(Path(roundedRect: CGRect(x: -4.6, y: -9.5, width: 9.2, height: 19), cornerRadius: 4.6), with: white)
        var half = Path()
        half.move(to: CGPoint(x: -4.6, y: 0))
        half.addLine(to: CGPoint(x: 4.6, y: 0))
        half.addLine(to: CGPoint(x: 4.6, y: 4.9))
        half.addArc(center: CGPoint(x: 0, y: 4.9), radius: 4.6, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
        half.closeSubpath()
        layer.fill(half, with: FoodDayInk.shade((0.345, 0.769, 0.941), 1))
    }

    private func bean(_ layer: inout GraphicsContext) {
        layer.rotate(by: .radians(0.7))
        layer.fill(Path(ellipseIn: CGRect(x: -5.6, y: -8, width: 11.2, height: 16)), with: FoodDayInk.shade((0.914, 0.643, 0.361), 1))
        var fold = Path()
        fold.move(to: CGPoint(x: 0, y: -7))
        fold.addCurve(to: CGPoint(x: 0, y: 7), control1: CGPoint(x: -3.4, y: -2), control2: CGPoint(x: 3.4, y: 2))
        layer.stroke(fold, with: FoodDayInk.shade((0.42, 0.216, 0.078), 1), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
    }

    private func drop(_ layer: inout GraphicsContext) {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: -9))
        path.addCurve(to: CGPoint(x: 0, y: 8), control1: CGPoint(x: 5, y: -2), control2: CGPoint(x: 9, y: 8))
        path.addCurve(to: CGPoint(x: 0, y: -9), control1: CGPoint(x: -9, y: 8), control2: CGPoint(x: -5, y: -2))
        layer.fill(path, with: FoodDayInk.shade((0.745, 0.898, 1), 1))
    }

    private func spark(_ layer: inout GraphicsContext) {
        var path = Path()
        for i in 0..<4 {
            let angle: Double = Double(i) * Double.pi / 4
            let reach: Double = i % 2 == 0 ? 8 : 4.6
            let dx: Double = cos(angle) * reach
            let dy: Double = sin(angle) * reach
            path.move(to: CGPoint(x: -dx, y: -dy))
            path.addLine(to: CGPoint(x: dx, y: dy))
        }
        layer.stroke(path, with: FoodDayInk.shade(FoodDayInk.sun, 1), style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
    }
}
