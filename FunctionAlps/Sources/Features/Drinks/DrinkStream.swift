import SwiftUI

/// Today's drawing with its own look at the clock: standing still on the hour the page was opened at, it hid what was drunk since.
struct DrinkStreamToday: View {
    let points: [DrinkPoint]
    let service: DrinksService

    var body: some View {
        TimelineView(.everyMinute) { _ in DrinkStream(points: points, now: DrinkLogic.minute(of: service.now())) }
    }
}

/// The day's drinks as one white drawing: fine strokes from morning to midnight whose level rises with every drink, and a warm
/// drop at the hour of each one with caffeine, larger with more of it. No line says how high it should stand.
struct DrinkStream: View {
    let points: [DrinkPoint]
    /// Minutes from midnight; nil = the whole day has passed.
    var now: Int?
    var hours = true
    @State private var visible = true
    @State private var began = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private static let warm = Color(hex: 0xFFC98A)
    /// Room above the highest level for the drops.
    private static let head: CGFloat = 34
    private static let foot: CGFloat = 20

    var body: some View {
        let still = reduceMotion || !visible || scenePhase != .active
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: still)) { context in
            let age: Double = context.date.timeIntervalSince(began)
            let grown: Double = still ? 1 : min(1, max(0, age / 1.4))
            Canvas { ctx, size in
                draw(&ctx, size: size, time: context.date.timeIntervalSinceReferenceDate, grown: grown * (2 - grown))
            }
        }
        .modifier(OnScreenModifier(visible: $visible))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(_ ctx: inout GraphicsContext, size: CGSize, time: Double, grown: Double) {
        let floor: CGFloat = size.height - (hours ? Self.foot : 0)
        let room: CGFloat = max(10, floor - Self.head)
        let end: Double = now.map { DrinkLogic.place($0) } ?? 1

        func surface(_ place: Double) -> CGFloat {
            let level: Double = DrinkLogic.level(points, at: place)
            let wave: Double = 0.016 * sin(place * 21 - time * 1.1) + 0.009 * sin(place * 47 + time * 0.7)
            let share: Double = level <= 0 ? 0 : max(0, level + wave * min(1, level * 4))
            return floor - room * CGFloat(share * grown)
        }

        let count = max(24, Int(size.width / 4.6))
        for index in 0..<count {
            let place: Double = (Double(index) + 0.5) / Double(count)
            let x: CGFloat = size.width * CGFloat(place)
            // The stroke that holds the minute now belongs to what has passed.
            let passed = place - 0.5 / Double(count) <= end
            let top: CGFloat = passed ? min(surface(place), floor - 3) : floor - 3
            var stroke = Path()
            stroke.move(to: CGPoint(x: x, y: floor))
            stroke.addLine(to: CGPoint(x: x, y: top))
            if passed {
                let fade = Gradient(colors: [Color.white.opacity(0.95), Color.white.opacity(0.28)])
                let shade = GraphicsContext.Shading.linearGradient(fade, startPoint: CGPoint(x: x, y: top), endPoint: CGPoint(x: x, y: floor))
                ctx.stroke(stroke, with: shade, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            } else {
                ctx.stroke(stroke, with: .color(Color.white.opacity(0.32)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            }
        }

        for (index, point) in points.enumerated() where point.caffeineMg >= 1 {
            let place = DrinkLogic.place(point.minute)
            let bob: Double = 2.2 * sin(time * 0.9 + Double(index) * 1.7)
            let radius: CGFloat = 4 + 4 * CGFloat(min(1, point.caffeineMg / 160))
            let x: CGFloat = min(size.width - radius - 1, max(radius + 1, size.width * CGFloat(place)))
            let y: CGFloat = max(radius * 2 + 3, surface(place) - radius - 9 + CGFloat(bob))
            drop(&ctx, at: CGPoint(x: x, y: y), radius: radius)
        }
        if hours { labels(&ctx, size: size) }
    }

    private func drop(_ ctx: inout GraphicsContext, at center: CGPoint, radius: CGFloat) {
        let halo = CGRect(x: center.x - radius * 2.4, y: center.y - radius * 2.4, width: radius * 4.8, height: radius * 4.8)
        let glow = Gradient(colors: [Self.warm.opacity(0.42), Self.warm.opacity(0)])
        ctx.fill(Path(ellipseIn: halo), with: .radialGradient(glow, center: center, startRadius: 0, endRadius: radius * 2.4))
        var shape = Path()
        let tip = CGPoint(x: center.x, y: center.y - radius * 1.9)
        shape.move(to: tip)
        shape.addCurve(to: CGPoint(x: center.x, y: center.y + radius), control1: CGPoint(x: center.x + radius * 0.5, y: center.y - radius * 0.9),
                       control2: CGPoint(x: center.x + radius * 1.7, y: center.y + radius))
        shape.addCurve(to: tip, control1: CGPoint(x: center.x - radius * 1.7, y: center.y + radius),
                       control2: CGPoint(x: center.x - radius * 0.5, y: center.y - radius * 0.9))
        ctx.fill(shape, with: .color(Self.warm))
    }

    private func labels(_ ctx: inout GraphicsContext, size: CGSize) {
        for hour in [6, 12, 18, 24] {
            let x: CGFloat = size.width * CGFloat(DrinkLogic.place(hour * 60))
            let text = Text(verbatim: String(hour)).font(.system(size: 12)).foregroundStyle(Color.white.opacity(0.85))
            ctx.draw(text, at: CGPoint(x: min(size.width - 8, max(8, x)), y: size.height - 6), anchor: .center)
        }
    }
}
