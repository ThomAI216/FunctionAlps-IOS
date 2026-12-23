import SwiftUI

/// The member's days as one floating line (approved mockups, 2026-12-22): it breathes a little, a light runs along it, a dotted
/// line marks the average and the last logged day is a dot with a halo. A day without data breaks the line; it is never a zero.
/// Still with Reduce Motion and off screen. VoiceOver skips it: the page says the values in words.
struct FuelCurve: View {
    let values: [Double?]
    /// White on a moving colour; a dark ink on the cream.
    var ink: Color = .white
    /// The smallest difference the full height stands for, so two almost equal days don't look like a cliff.
    var minSpan: Double = 1
    /// With fewer logged days than this the days stay points: two of them are not a trend.
    var joinFrom: Int = 2

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false

    var body: some View {
        FuelFrames(moving: !reduceMotion && onScreen && scenePhase == .active) { date in
            let time: Double = reduceMotion ? 0 : date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
            Canvas { context, size in
                let shape = FuelCurveShape(values: values, width: Double(size.width), height: Double(size.height), minSpan: minSpan, joinFrom: joinFrom)
                draw(shape, time: time, in: &context)
            }
        }
        .modifier(OnScreenModifier(visible: $onScreen))
        .onDisappear { onScreen = false }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(_ shape: FuelCurveShape, time: Double, in context: inout GraphicsContext) {
        guard let average = shape.average, let last = shape.runs.last?.last else { return }
        let level: Double = shape.y(average)
        var dotted = Path()
        dotted.move(to: CGPoint(x: shape.x(0), y: level))
        dotted.addLine(to: CGPoint(x: shape.width - shape.x(0), y: level))
        context.stroke(dotted, with: .color(ink.opacity(0.36)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [1, 6]))

        var line = Path(), alone = Path()
        for run in shape.runs {
            let points: [CGPoint] = run.compactMap { shape.point($0, time: time) }
            guard let first = points.first else { continue }
            if points.count == 1 {
                alone.addEllipse(in: Self.circle(first, 2.8))
            } else {
                line.move(to: first)
                for i in 1..<points.count { Self.bend(&line, from: points[i - 1], to: points[i]) }
            }
        }
        context.stroke(line, with: .color(ink.opacity(0.16)), style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
        context.stroke(line, with: light(time, width: shape.width), style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
        context.fill(alone, with: .color(ink.opacity(0.85)))

        guard let end = shape.point(last, time: time) else { return }
        context.fill(Path(ellipseIn: Self.circle(end, 5.5)), with: .color(ink))
        let halo: Double = 10 + 1.5 * sin(time * 1.4)
        context.stroke(Path(ellipseIn: Self.circle(end, halo)), with: .color(ink.opacity(0.5)), lineWidth: 1.2)
    }

    /// Brighter towards today, with a light that crosses the line every nine seconds or so.
    private func light(_ time: Double, width: Double) -> GraphicsContext.Shading {
        let run: Double = (time * 0.16).truncatingRemainder(dividingBy: 1.5) - 0.2
        let stops: [Gradient.Stop] = (0...14).map { i in
            let q: Double = Double(i) / 14
            let near: Double = (q - run) * 6
            let glow: Double = 0.5 * exp(-near * near)
            let alpha: Double = min(1, 0.55 + 0.25 * q + glow)
            return Gradient.Stop(color: ink.opacity(alpha), location: CGFloat(q))
        }
        return .linearGradient(Gradient(stops: stops), startPoint: .zero, endPoint: CGPoint(x: width, y: 0))
    }

    private static func bend(_ path: inout Path, from a: CGPoint, to b: CGPoint) {
        let middle: CGFloat = (a.x + b.x) / 2
        path.addCurve(to: b, control1: CGPoint(x: middle, y: a.y), control2: CGPoint(x: middle, y: b.y))
    }

    private static func circle(_ center: CGPoint, _ radius: Double) -> CGRect {
        CGRect(x: Double(center.x) - radius, y: Double(center.y) - radius, width: radius * 2, height: radius * 2)
    }
}

/// Where each day of a `FuelCurve` stands.
struct FuelCurveShape {
    let values: [Double?]
    let width: Double
    let height: Double
    let average: Double?
    /// The logged days, as stretches of days that follow each other.
    let runs: [[Int]]
    private let low: Double
    private let span: Double

    /// Room for the halo at the sides, the top and the bottom.
    private static let side = 14.0

    init(values: [Double?], width: Double, height: Double, minSpan: Double = 1, joinFrom: Int = 2) {
        self.values = values
        self.width = width
        self.height = height
        let logged: [Double] = values.compactMap { $0 }
        let least: Double = logged.min() ?? 0, most: Double = logged.max() ?? 0
        average = logged.isEmpty ? nil : logged.reduce(0, +) / Double(logged.count)
        span = max(most - least, minSpan, 0.001)
        low = (least + most) / 2 - span / 2
        var found: [[Int]] = [], open: [Int] = []
        for (i, value) in values.enumerated() {
            if value != nil { open.append(i) } else if !open.isEmpty { found.append(open); open = [] }
        }
        if !open.isEmpty { found.append(open) }
        runs = logged.count < joinFrom ? found.flatMap { $0.map { [$0] } } : found
    }

    func x(_ index: Int) -> Double {
        guard values.count > 1 else { return width / 2 }
        return Self.side + Double(index) / Double(values.count - 1) * (width - 2 * Self.side)
    }

    func y(_ value: Double) -> Double {
        let share: Double = (value - low) / span
        return height - Self.side - share * (height - 2 * Self.side)
    }

    /// The day's place, breathing a little with time; nil for a day without data.
    func point(_ index: Int, time: Double = 0) -> CGPoint? {
        guard values.indices.contains(index), let value = values[index] else { return nil }
        let breath: Double = time == 0 ? 0 : sin(time * 0.8 + Double(index) * 0.7) * 1.6
        return CGPoint(x: x(index), y: y(value) + breath)
    }
}
