import SwiftUI

/// A meal without a photo (owner, 2026-12-23): its own foods drawn in fine white lines on a plate, on the moving colour of the macro it has
/// most of. The plate's rim says the three of them: beads for protein, bars for carbs, a wave of oil for fats. The same meal always gives
/// the same plate; before anything is known it is a field of dots. Decorative: the page says the meal in words.
struct MealArt: View {
    enum Style: Sendable {
        /// The top of a page: its own colour, waves across the table.
        case page
        /// The plate alone, for a circle that already stands on a colour.
        case plate
    }

    let input: MealArtInput
    var style: Style = .page
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false
    @State private var keeper = MealArtKeeper()

    var body: some View {
        let plan = keeper.plan(input)
        let page = style == .page
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduceMotion || !onScreen || scenePhase != .active)) { timeline in
            let time: Double = reduceMotion ? 3 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
            Canvas { context, size in
                MealArtPainter(plan: plan, size: size, time: time, page: page).draw(in: context)
            }
        }
        .modifier(OnScreenModifier(visible: $onScreen))
        .onDisappear { onScreen = false }
        .mask { if page { fade } else { Color.black } }
        .background { if page { FuelGround(plan.tone.look).id(plan.tone).transition(.opacity) } }
        .animation(.easeInOut(duration: 0.8), value: plan.tone)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The lines melt away where the sheet begins.
    private var fade: LinearGradient {
        LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.8), .init(color: .black.opacity(0.3), location: 1)],
                       startPoint: .top, endPoint: .bottom)
    }
}

extension MealArtPlan.Tone {
    var look: FuelGround.Look {
        switch self {
        case .protein: .protein
        case .carbs: .carbs
        case .fat: .fat
        case .unknown: .green
        }
    }
}

/// Keeps the plate between two frames: finding every food's place is only done when the meal changes.
@MainActor
private final class MealArtKeeper {
    private var made: (input: MealArtInput, plan: MealArtPlan)?

    func plan(_ input: MealArtInput) -> MealArtPlan {
        if let made, made.input == input { return made.plan }
        let plan = MealArtPlan(input)
        made = (input, plan)
        return plan
    }
}

/// White lines and fills on whatever stands behind.
struct MealArtPen {
    let context: GraphicsContext

    func stroke(_ path: Path, _ alpha: Double, _ width: Double = 1.1) {
        context.stroke(path, with: .color(.white.opacity(alpha)), style: StrokeStyle(lineWidth: CGFloat(width), lineCap: .round, lineJoin: .round))
    }

    func fill(_ path: Path, _ alpha: Double) { context.fill(path, with: .color(.white.opacity(alpha))) }

    func moved(_ x: Double, _ y: Double, turn: Double = 0) -> MealArtPen {
        var next = context
        next.translateBy(x: x, y: y)
        next.rotate(by: .radians(turn))
        return MealArtPen(context: next)
    }
}

/// The table, the plate, its rim, and what lies on it.
struct MealArtPainter {
    let plan: MealArtPlan
    let size: CGSize
    let time: Double
    let page: Bool

    private var width: Double { Double(size.width) }
    private var height: Double { Double(size.height) }
    private var cx: Double { width / 2 }
    private var cy: Double { page ? height * 0.48 : height / 2 }
    private var radius: Double { page ? min(height * 0.31, width * 0.4) : min(width, height) * 0.44 }

    func draw(in context: GraphicsContext) {
        guard width > 40, height > 40 else { return }
        let pen = MealArtPen(context: context)
        if page { waves(context) }
        plate(pen)
        if !plan.rim.isEmpty { macros(pen) } else if page { waiting(pen) }
        for spot in plan.spots {
            let turn: Double = spot.tilt + sin(time * 0.22 + spot.seed * 1.7) * 0.02
            let place = pen.moved(cx + spot.x * radius, cy + spot.y * radius, turn: turn)
            MealArtDrawing(pen: place, r: spot.radius * radius, t: time + spot.seed * 3, s: spot.seed).draw(spot.motif)
        }
        if plan.spots.isEmpty { MealArtDrawing(pen: pen.moved(cx, cy), r: radius * 0.8, t: time, s: 1).draw(.dots) }
        dust(pen)
    }

    private func at(_ angle: Double, _ q: Double) -> CGPoint { CGPoint(x: cx + cos(angle) * q * radius, y: cy + sin(angle) * q * radius) }

    private func waves(_ context: GraphicsContext) {
        var table = context
        var around = Path(CGRect(origin: .zero, size: size))
        around.addEllipse(in: CGRect(x: cx - radius * 1.09, y: cy - radius * 1.09, width: radius * 2.18, height: radius * 2.18))
        table.clip(to: around, style: FillStyle(eoFill: true))
        let pen = MealArtPen(context: table)
        for k in 0..<9 {
            let level = Double(k)
            var path = Path()
            var x: Double = -4
            while x <= width + 4 {
                let q: Double = x / width
                let long: Double = sin(q * 5.2 + level * 0.42 + time * 0.28 + plan.seed * 6) * radius * 0.17
                let short: Double = sin(q * 11 - time * 0.2 + level * 0.8) * radius * 0.035
                let point = CGPoint(x: x, y: cy + (level - 4) * radius * 0.2 + long + short)
                if x < 0 { path.move(to: point) } else { path.addLine(to: point) }
                x += 5
            }
            pen.stroke(path, 0.34 - 0.045 * abs(level - 4), 1)
        }
    }

    private func plate(_ pen: MealArtPen) {
        var edge = Path(), lip = Path()
        edge.addEllipse(in: CGRect(x: cx - radius, y: cy - radius, width: radius * 2, height: radius * 2))
        lip.addEllipse(in: CGRect(x: cx - radius * 0.93, y: cy - radius * 0.93, width: radius * 1.86, height: radius * 1.86))
        pen.fill(edge, 0.055)
        pen.stroke(edge, 0.85, 1.2)
        pen.stroke(lip, 0.28, 0.8)
    }

    /// Nothing is known yet: a faint breath of ticks.
    private func waiting(_ pen: MealArtPen) {
        var path = Path()
        for i in 0..<120 {
            let angle: Double = Double(i) / 120 * 2 * .pi
            path.move(to: at(angle, 1.045))
            path.addLine(to: at(angle, 1.075 + 0.02 * sin(angle * 6 + time * 0.8)))
        }
        pen.stroke(path, 0.5, 1.2)
    }

    private func macros(_ pen: MealArtPen) {
        let gap: Double = 0.1
        let whole: Double = 2 * .pi - gap * 3
        var from: Double = -Double.pi / 2 + gap / 2
        for (index, share) in plan.rim.enumerated() {
            let span: Double = whole * share
            if span > 0.02 {
                switch index {
                case 0: beads(pen, from, span)
                case 1: bars(pen, from, span)
                default: film(pen, from, span)
                }
            }
            from += span + gap
        }
    }

    private func beads(_ pen: MealArtPen, _ from: Double, _ span: Double) {
        let count = max(1, Int(span / 0.062))
        var chain = Path(), beads = Path()
        for i in 0...count {
            let angle: Double = from + span * Double(i) / Double(count)
            let point = at(angle, 1.075 + 0.016 * sin(Double(i) * 0.9 + time * 0.8))
            if i == 0 { chain.move(to: point) } else { chain.addLine(to: point) }
            let size: CGFloat = i % 3 == 0 ? 2.7 : 1.7
            beads.addEllipse(in: CGRect(x: point.x - size, y: point.y - size, width: size * 2, height: size * 2))
        }
        pen.stroke(chain, 0.5, 1)
        pen.fill(beads, 0.98)
    }

    private func bars(_ pen: MealArtPen, _ from: Double, _ span: Double) {
        let count = max(1, Int(span / 0.036))
        var path = Path()
        for i in 0...count {
            let own = Double(i)
            let angle: Double = from + span * own / Double(count)
            let big: Double = 0.026 * abs(sin(own * 0.37 + sin(time * 0.4) * 0.3))
            let small: Double = 0.012 * abs(sin(own * 0.9 - time * 0.6))
            let half: Double = 0.022 + big + small
            path.move(to: at(angle, 1.075 - half))
            path.addLine(to: at(angle, 1.075 + half))
        }
        pen.stroke(path, 0.92, 1.7)
    }

    private func film(_ pen: MealArtPen, _ from: Double, _ span: Double) {
        let count = max(8, Int(span / 0.02))
        for layer in 0..<3 {
            let deep = Double(layer)
            var path = Path()
            for i in 0...count {
                let angle: Double = from + span * Double(i) / Double(count)
                let wave: Double = (0.024 - 0.006 * deep) * sin(Double(i) * 0.26 + time * 0.8 + deep * 0.5)
                if i == 0 { path.move(to: at(angle, 1.075 + wave)) } else { path.addLine(to: at(angle, 1.075 + wave)) }
            }
            pen.stroke(path, layer == 0 ? 1 : 0.45 - 0.12 * deep, layer == 0 ? 1.9 : 0.9)
        }
    }

    private func dust(_ pen: MealArtPen) {
        var path = Path()
        for (x, y, size) in plan.dust {
            let px: Double = cx + x * radius + sin(time * 0.3 + x * 9) * 2
            let py: Double = cy + y * radius + cos(time * 0.26 + y * 9) * 2
            path.addEllipse(in: CGRect(x: px - size, y: py - size, width: size * 2, height: size * 2))
        }
        pen.fill(path, 0.7)
    }
}
