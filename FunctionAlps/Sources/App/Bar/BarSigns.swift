import SwiftUI

/// The four signs of the bottom bar, drawn like the app's own pictures: bars, waves and dots, never a stock symbol.
enum BarSign {
    /// The member's day as a ring of bars, lit up to now.
    case day
    /// Three lines that climb and weave through each other, a few dots on them.
    case lines
    /// The website's first orb: its dots scattered, drifting.
    case scattered
    /// The orb with its dots connected, as on the website.
    case orb
}

/// One sign in a box of 24 by 24. They all move, like Orbi between them.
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
                case .lines: Self.lines(&context, ink, time)
                case .scattered: Self.scattered(&context, ink, time)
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

    private static func climb(_ lane: Int, _ u: Double, _ time: Double) -> Double {
        let j = Double(lane)
        let base: Double = 19 - u * 12.5 - (j - 1) * 2.2 * (1 - u * 0.7)
        let phase: Double = u * (6.2 + j * 1.3) + j * 2.1 + time * (0.5 + j * 0.13)
        let open: Double = 0.45 + 0.55 * sin(u * .pi)
        return base + (4.4 - 0.7 * j) * sin(phase) * open
    }

    private static func lines(_ context: inout GraphicsContext, _ ink: Color, _ time: Double) {
        let strength: [Double] = [0.5, 1, 0.62]
        for lane in 0..<3 {
            var path = Path()
            for step in 0...40 {
                let u: Double = Double(step) / 40
                let point = CGPoint(x: 1.5 + u * 21, y: climb(lane, u, time))
                if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            line(&context, ink, path, strength[lane], width: lane == 1 ? 1.5 : 1.1)
        }
        let marks: [(lane: Int, u: Double, radius: Double)] = [(0, 0.3, 1.15), (1, 0.56, 1.3), (2, 0.78, 1.15), (1, 1, 1.9)]
        for mark in marks { dot(&context, ink, 1.5 + mark.u * 21, climb(mark.lane, mark.u, time), mark.radius, 1) }
    }

    private struct Speck: Sendable { let x: Double; let y: Double; let depth: Double; let turn: Double; let lift: Double; let pace: Double; let radius: Double }

    private static let specks: [Speck] = {
        var seed = 11
        func next() -> Double {
            seed = seed * 16807 % 2_147_483_647
            return Double(seed) / 2_147_483_647
        }
        return (0..<46).map { index in
            let i = Double(index)
            let y: Double = 1 - 2 * (i + 0.5) / 46
            let ring: Double = (1 - y * y).squareRoot()
            let angle: Double = i * 2.39996
            let reach: Double = 0.5 + next() * 0.55
            let turn: Double = next() * 6.28
            let lift: Double = next() * 6.28
            let pace: Double = 0.6 + next() * 0.8
            let large = next() < 0.2
            let depth: Double = (ring * sin(angle) * reach + 1) / 2
            return Speck(x: ring * cos(angle) * reach, y: y * reach, depth: depth, turn: turn, lift: lift, pace: pace, radius: (large ? 1.45 : 0.62) + 0.45 * depth)
        }
    }()

    private static func scattered(_ context: inout GraphicsContext, _ ink: Color, _ time: Double) {
        for speck in specks {
            let x: Double = speck.x + 0.13 * sin(time * speck.pace + speck.turn)
            let y: Double = speck.y + 0.13 * sin(time * speck.pace * 0.8 + speck.lift)
            dot(&context, ink, 12 + x * 10.8, 12 + y * 10.8, speck.radius, 0.35 + 0.65 * speck.depth)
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
