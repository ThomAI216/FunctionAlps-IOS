import SwiftUI

/// The white drawing on a food page's moving colour, one per thing we count (approved mockups, 2026-12-22): a folding chain
/// for protein, grain for carbs, a film of oil for fats, strands for fibre, a field of dots, a ring of ticks and drops. The bright
/// part is `value` (0 to 1). It fills the frame it is given; the page says the number in words, so VoiceOver skips it.
struct FuelInstrument: View {
    enum Kind: Sendable, Equatable { case beads, grain, oil, strands, dots, ticks, drops }

    let kind: Kind
    let value: Double
    let tint: Color
    /// Finer marks, for a drawing about 34 points high.
    let small: Bool
    /// It fills up to its value the first time it is seen.
    let fills: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false
    @State private var seenAt: Date?

    init(kind: Kind, value: Double, tint: Color = .white, small: Bool = false, fills: Bool = false) {
        self.kind = kind
        self.tint = tint
        self.small = small
        self.fills = fills
        self.value = value.isFinite ? min(1, max(0, value)) : 0
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduceMotion || !onScreen || scenePhase != .active)) { timeline in
            let time: Double = reduceMotion ? 1 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
            Canvas { context, size in
                FuelInstrumentPainter(size: size, value: shown(at: timeline.date), time: time, tint: tint, small: small).draw(kind, in: &context)
            }
        }
        .modifier(OnScreenModifier(visible: $onScreen))
        .onChange(of: onScreen) { _, now in if now, seenAt == nil { seenAt = Date() } }
        .onDisappear { onScreen = false }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func shown(at date: Date) -> Double {
        guard fills, !reduceMotion else { return value }
        guard let seenAt else { return 0 }
        return value * Self.filled(after: date.timeIntervalSince(seenAt))
    }

    /// How full it is so many seconds after it was first seen: a breath, then a second and a half.
    static func filled(after seconds: Double) -> Double {
        let share: Double = min(1, max(0, (seconds - 0.25) / 1.5))
        return 1 - pow(1 - share, 3)
    }
}

/// The drawings themselves. Marks of one strength go into one path, so a frame costs a handful of strokes.
struct FuelInstrumentPainter {
    let width: Double
    let height: Double
    let value: Double
    let time: Double
    let tint: Color
    let small: Bool

    init(size: CGSize, value: Double, time: Double, tint: Color = .white, small: Bool = false) {
        width = Double(size.width)
        height = Double(size.height)
        self.value = value
        self.time = time
        self.tint = tint
        self.small = small
    }

    func draw(_ kind: FuelInstrument.Kind, in context: inout GraphicsContext) {
        guard width > 20, height > 4 else { return }
        switch kind {
        case .beads: beads(&context)
        case .grain: grain(&context)
        case .oil: oil(&context)
        case .strands: strands(&context)
        case .dots: dots(&context)
        case .ticks: ticks(&context)
        case .drops: drops(&context)
        }
    }

    private func ink(_ alpha: Double) -> GraphicsContext.Shading { .color(tint.opacity(min(1, max(0, alpha)))) }

    private func circle(_ x: Double, _ y: Double, _ radius: Double) -> CGRect {
        CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
    }

    private func pen(_ width: Double) -> StrokeStyle { StrokeStyle(lineWidth: CGFloat(width), lineCap: .round, lineJoin: .round) }

    // MARK: Protein

    private func beads(_ context: inout GraphicsContext) {
        let count = max(14, Int((width / 9.5).rounded()))
        // Nothing eaten lights nothing: the first bead is not a gram.
        let lit = value <= 0 ? -1 : Int((value * Double(count - 1)).rounded())
        let points: [CGPoint] = (0..<count).map { bead($0, of: count) }
        var bright = Path(), faint = Path()
        for i in 1..<count {
            if i <= lit {
                bright.move(to: points[i - 1]); bright.addLine(to: points[i])
            } else {
                faint.move(to: points[i - 1]); faint.addLine(to: points[i])
            }
        }
        context.stroke(faint, with: ink(0.2), style: pen(1.2))
        context.stroke(bright, with: ink(0.55), style: pen(1.2))
        let scale: Double = small ? 0.62 : min(1.7, max(1, height / 60))
        var on = Path(), off = Path()
        for (i, point) in points.enumerated() {
            let radius: Double = (i % 3 == 0 ? 3.7 : 2.5) * scale
            let drawn: Double = i == lit ? radius * 1.35 : radius
            let spot = circle(Double(point.x), Double(point.y), drawn)
            if i <= lit { on.addEllipse(in: spot) } else { off.addEllipse(in: spot) }
            if i == lit {
                context.stroke(Path(ellipseIn: circle(Double(point.x), Double(point.y), radius * 2.3)), with: ink(0.7), lineWidth: 1.2)
            }
        }
        context.fill(off, with: ink(0.34))
        context.fill(on, with: ink(1))
    }

    private func bead(_ index: Int, of count: Int) -> CGPoint {
        let q: Double = Double(index) / Double(count - 1)
        let swell: Double = 0.6 + 0.4 * sin(q * 4 + 1)
        let wave: Double = sin(q * 11 + time * 0.7) * height * 0.27 * swell
        let slow: Double = sin(q * 5 - time * 0.4) * height * 0.1
        return CGPoint(x: 7 + q * (width - 14), y: height / 2 + wave + slow)
    }

    // MARK: Carbs

    private func grain(_ context: inout GraphicsContext) {
        let count = max(2, Int((width / 6.4).rounded()))
        let step: Double = (width - 4) / Double(count - 1)
        var on = Path(), off = Path()
        for i in 0..<count {
            let q: Double = Double(i) / Double(count - 1)
            let big: Double = abs(sin(q * 7.5 + 1 + sin(time * 0.5) * 0.25))
            let small: Double = abs(sin(q * 19 - time * 0.8))
            let tall: Double = height * (0.3 + 0.3 * big + 0.2 * small)
            let x: Double = 2 + Double(i) * step
            let from = CGPoint(x: x, y: height / 2 - tall / 2), to = CGPoint(x: x, y: height / 2 + tall / 2)
            if value > 0, q <= value { on.move(to: from); on.addLine(to: to) } else { off.move(to: from); off.addLine(to: to) }
        }
        context.stroke(off, with: ink(0.3), style: pen(2.1))
        context.stroke(on, with: ink(0.95), style: pen(2.1))
    }

    // MARK: Fats

    private func oil(_ context: inout GraphicsContext) {
        let split: Double = value * (width - 16) + 8
        for k in 0..<4 {
            let layer = Double(k)
            let y: (Double) -> Double = { x in
                let q: Double = x / width
                let film: Double = sin(q * 6.4 + layer * 0.55 + time * 0.8) * height * (0.27 - layer * 0.035)
                let ripple: Double = sin(q * 11 - time * 0.5 + layer) * height * 0.06
                return height / 2 + film + ripple
            }
            let line = pen(k == 0 ? 2.2 : 1.1)
            context.stroke(curve(from: split, to: width - 8, y: y), with: ink(k == 0 ? 0.36 : 0.12), style: line)
            guard value > 0 else { continue }
            context.stroke(curve(from: 8, to: split, y: y), with: ink(k == 0 ? 1 : 0.5 - layer * 0.08), style: line)
            if k == 0 { context.fill(Path(ellipseIn: circle(split, y(split), small ? 3.2 : 5.5)), with: ink(1)) }
        }
    }

    private func curve(from start: Double, to end: Double, y: (Double) -> Double) -> Path {
        var path = Path()
        guard end > start else { return path }
        path.move(to: CGPoint(x: start, y: y(start)))
        var x = start + 3
        while x < end {
            path.addLine(to: CGPoint(x: x, y: y(x)))
            x += 3
        }
        path.addLine(to: CGPoint(x: end, y: y(end)))
        return path
    }

    // MARK: Fibre

    private func strands(_ context: inout GraphicsContext) {
        let split: Double = value * width
        for k in 0..<7 {
            let strand = Double(k)
            let way: Double = k % 2 == 1 ? 1 : -1
            let y: (Double) -> Double = { x in
                let q: Double = x / width
                let belly: Double = 0.4 + 0.6 * sin(q * Double.pi)
                let wave: Double = sin(q * 9 + strand * 0.9 + time * 0.35 * way) * height * 0.32 * belly
                return height / 2 + wave + (strand - 3) * height * 0.035
            }
            context.stroke(curve(from: max(2, split), to: width - 2, y: y), with: ink(0.2), style: pen(1.25))
            guard value > 0 else { continue }
            context.stroke(curve(from: 2, to: min(split, width - 2), y: y), with: ink(0.85 - strand * 0.06), style: pen(1.25))
        }
    }

    // MARK: Vitamins and minerals

    private func dots(_ context: inout GraphicsContext) {
        let step: Double = small ? 7 : 12
        let columns = max(1, Int(width / step)), rows = max(1, Int(height / step))
        let count = columns * rows
        let left: Double = (width - Double(columns) * step) / 2 + step / 2
        let top: Double = (height - Double(rows) * step) / 2 + step / 2
        var off = Path()
        for i in 0..<count {
            let x = i % columns, y = i / columns
            let px: Double = left + Double(x) * step, py: Double = top + Double(y) * step
            let on: Bool = value > 0 && (Double(x) + 0.5) / Double(columns) <= value
            if on {
                let seed: Double = Double((x * 7 + y * 13 + x * y * 3) % count) / Double(count)
                context.fill(Path(ellipseIn: circle(px, py, small ? 1.9 : 2.8)), with: ink(0.7 + 0.3 * sin(time * 1.6 + seed * 40)))
            } else {
                off.addEllipse(in: circle(px, py, small ? 1.2 : 1.8))
            }
        }
        context.fill(off, with: ink(0.26))
    }

    private func ticks(_ context: inout GraphicsContext) {
        let count = 60
        let radius: Double = min(width, height) / 2 - 2
        let length: Double = max(7, radius * 0.15)
        var on = Path(), off = Path()
        for i in 0..<count {
            let share: Double = Double(i) / Double(count)
            let angle: Double = share * 2 * Double.pi - Double.pi / 2
            let lit: Bool = value > 0 && share <= value
            let reach: Double = length * (lit ? 1 + 0.12 * sin(time * 1.4 + Double(i) * 0.5) : 0.8)
            let outer = CGPoint(x: width / 2 + cos(angle) * radius, y: height / 2 + sin(angle) * radius)
            let inner = CGPoint(x: width / 2 + cos(angle) * (radius - reach), y: height / 2 + sin(angle) * (radius - reach))
            if lit { on.move(to: outer); on.addLine(to: inner) } else { off.move(to: outer); off.addLine(to: inner) }
        }
        let line = pen(max(1.5, radius / 34))
        context.stroke(off, with: ink(0.32), style: line)
        context.stroke(on, with: ink(0.98), style: line)
    }

    // MARK: Plants

    /// Two rows of small circles that swell; the filled ones are the plants on the plate.
    private func drops(_ context: inout GraphicsContext) {
        let columns = 12, count = 24
        let step: Double = width / Double(columns)
        let most: Double = min(step * 0.36, height * 0.19)
        let lit = Int((value * Double(count)).rounded())
        var on = Path(), off = Path()
        for i in 0..<count {
            let x: Double = (Double(i % columns) + 0.5) * step
            let y: Double = height * (i / columns == 0 ? 0.26 : 0.74)
            if i < lit {
                on.addEllipse(in: circle(x, y, most * (0.82 + 0.16 * sin(time * 1.1 + Double(i) * 0.9))))
            } else {
                off.addEllipse(in: circle(x, y, most * 0.6))
            }
        }
        context.stroke(off, with: ink(0.32), lineWidth: 1.2)
        context.fill(on, with: ink(0.92))
    }
}
