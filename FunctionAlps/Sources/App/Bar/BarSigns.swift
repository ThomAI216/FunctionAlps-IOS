import SwiftUI

/// The four signs of the bottom bar, drawn like the app's own pictures: bars, waves and dots, never a stock symbol.
enum BarSign {
    /// The member's day as a ring of bars, lit up to now.
    case day
    /// A curve over its days.
    case curve
    /// A bowl made of bars, two warm waves over it.
    case bowl
    /// The orb with its dots connected, as on the website.
    case orb
}

/// One sign in a box of 24 by 24. Only the page one is on moves.
struct BarSignView: View {
    let sign: BarSign
    let ink: Color
    var moves = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    /// The moment a still sign shows, and where a moving one starts from.
    private static let rest = 1.3

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !moves || reduceMotion || scenePhase != .active)) { timeline in
            let now = timeline.date
            let time: Double = moves && !reduceMotion ? now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000) : Self.rest
            Canvas { context, size in
                let scale = min(size.width, size.height) / 24
                context.scaleBy(x: scale, y: scale)
                switch sign {
                case .day: Self.day(&context, ink, time, now)
                case .curve: Self.curve(&context, ink, time)
                case .bowl: Self.bowl(&context, ink, time)
                case .orb: Self.orb(&context, ink, time)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private static func line(_ context: inout GraphicsContext, _ ink: Color, _ path: Path, _ opacity: Double, width: Double = 1.45) {
        context.stroke(path, with: .color(ink.opacity(opacity)), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    private static func dot(_ context: inout GraphicsContext, _ ink: Color, _ x: Double, _ y: Double, _ radius: Double, _ opacity: Double) {
        let box = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: box), with: .color(ink.opacity(opacity)))
    }

    /// Midnight at the top, as on the dial of "Your day": the night waves, the meals stand out, the hours to come are pale.
    private static func day(_ context: inout GraphicsContext, _ ink: Color, _ time: Double, _ date: Date) {
        let clock = Calendar.current.dateComponents([.hour, .minute], from: date)
        let now: Double = (Double(clock.hour ?? 0) * 60 + Double(clock.minute ?? 0)) / 1440
        let bars = 28
        let meals: Set<Int> = [10, 15, 22]
        for index in 0..<bars {
            let place = Double(index) / Double(bars)
            let angle: Double = place * 2 * .pi - .pi / 2
            let night: Double = 2.2 + 1.1 * sin(place * 75 + time * 1.6)
            let length: Double = place < 0.27 ? night : (meals.contains(index) ? 4.6 : 1.9)
            let inner: Double = 11.2 - length
            var path = Path()
            path.move(to: CGPoint(x: 12 + cos(angle) * 11.2, y: 12 + sin(angle) * 11.2))
            path.addLine(to: CGPoint(x: 12 + cos(angle) * inner, y: 12 + sin(angle) * inner))
            line(&context, ink, path, place <= now ? 1 : 0.38)
        }
        let angle: Double = now * 2 * .pi - .pi / 2
        dot(&context, ink, 12 + cos(angle) * 3.4, 12 + sin(angle) * 3.4, 1.5, 1)
    }

    private static func height(_ x: Double, _ time: Double) -> Double {
        let hill: Double = 4.6 * sin(x * 0.44 - 0.6) * (0.55 + x / 46)
        let breath: Double = 0.5 * sin(time * 1.4 + x * 0.5)
        return 15 - hill - x * 0.16 + breath
    }

    private static func curve(_ context: inout GraphicsContext, _ ink: Color, _ time: Double) {
        for index in 0..<8 {
            let x: Double = 1.6 + Double(index) * 2.75
            let top: Double = min(height(x, time) + 3.6, 20.6)
            var bar = Path()
            bar.move(to: CGPoint(x: x, y: 22.6))
            bar.addLine(to: CGPoint(x: x, y: top))
            line(&context, ink, bar, 0.42)
        }
        var path = Path()
        path.move(to: CGPoint(x: 1.2, y: height(1.2, time)))
        for step in stride(from: 1.6, through: 20.0, by: 0.4) { path.addLine(to: CGPoint(x: step, y: height(step, time))) }
        line(&context, ink, path, 1)
        dot(&context, ink, 21, height(21, time), 2, 1)
    }

    private static func bowl(_ context: inout GraphicsContext, _ ink: Color, _ time: Double) {
        for index in 0..<9 {
            let step = Double(index - 4)
            let u: Double = step / 4.45
            let depth: Double = max(0.6, 9.6 * (1 - u * u).squareRoot())
            let x: Double = 12 + step * 2.6
            var bar = Path()
            bar.move(to: CGPoint(x: x, y: 12.4))
            bar.addLine(to: CGPoint(x: x, y: 12.4 + depth))
            line(&context, ink, bar, 1)
        }
        let waves: [(y: Double, half: Double, opacity: Double)] = [(8.4, 8.6, 1), (4.4, 5.6, 0.5)]
        for wave in waves {
            var path = Path()
            for step in stride(from: -wave.half, through: wave.half, by: 0.4) {
                let y: Double = wave.y + 1.25 * sin(step * 0.85 + time * 1.5 + wave.y)
                let point = CGPoint(x: 12 + step, y: y)
                if path.isEmpty { path.move(to: point) } else { path.addLine(to: point) }
            }
            line(&context, ink, path, wave.opacity)
        }
    }

    private static func orb(_ context: inout GraphicsContext, _ ink: Color, _ time: Double) {
        let turn: Double = time * 0.35
        let cosine = cos(turn), sine = sin(turn)
        let seen: [(x: Double, y: Double, near: Double)] = ConnectedOrb.points.map { point in
            let x: Double = point.x * cosine + point.z * sine
            let z: Double = point.z * cosine - point.x * sine
            let y: Double = point.y * 0.95 - z * 0.3
            return (12 + x * 10.6, 12 - y * 10.6, (z * 0.95 + point.y * 0.3 + 1) / 2)
        }
        for thread in ConnectedOrb.threads {
            let a = seen[thread.0], b = seen[thread.1]
            var path = Path()
            path.move(to: CGPoint(x: a.x, y: a.y))
            path.addLine(to: CGPoint(x: b.x, y: b.y))
            line(&context, ink, path, 0.2 + 0.25 * (a.near + b.near), width: 0.8)
        }
        for point in seen { dot(&context, ink, point.x, point.y, 0.65 + 0.75 * point.near, 0.35 + 0.65 * point.near) }
    }
}

/// Points spread evenly on a sphere, and the threads between neighbours.
enum ConnectedOrb {
    typealias Point = (x: Double, y: Double, z: Double)

    static let points: [Point] = (0..<22).map { index in
        let y: Double = 1 - 2 * (Double(index) + 0.5) / 22
        let radius: Double = (1 - y * y).squareRoot()
        let angle: Double = Double(index) * 2.39996
        return (radius * cos(angle), y, radius * sin(angle))
    }

    static let threads: [(Int, Int)] = {
        var out: [(Int, Int)] = []
        for a in points.indices {
            for b in points.indices where b > a {
                let dx: Double = points[a].x - points[b].x
                let dy: Double = points[a].y - points[b].y
                let dz: Double = points[a].z - points[b].z
                if dx * dx + dy * dy + dz * dz < 0.74 { out.append((a, b)) }
            }
        }
        return out
    }()
}
