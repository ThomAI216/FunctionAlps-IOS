import SwiftUI

// The drawings of the micronutrients page and its family pages: each family's molecule (or the minerals' lattice) gently moving,
// the number's line, and each nutrient's ticked line. All decoration: the words beside them say the figures.

/// A family's drawing inside whatever frame it is given: real structures, and a lattice for the minerals.
struct FamilyArt: View {
    let family: NutrientFamily
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sway = false

    /// The structures that stand for a family; none for the minerals, which are no molecules.
    nonisolated static func keys(_ family: NutrientFamily) -> [String] {
        switch family {
        case .vitamins: ["vitamin_a_mcg"]
        case .fattyAcids: ["ala_g", "la_g"]
        case .aminoAcids: ["tryptophan_g"]
        case .carotenoids: ["beta_carotene_mcg"]
        case .compounds: ["caffeine_mg"]
        case .minerals: []
        default: [family.emblem]
        }
    }

    var body: some View {
        Group {
            if family == .minerals {
                LatticeDrawing()
            } else {
                VStack(spacing: 8) {
                    ForEach(FamilyArt.keys(family), id: \.self) { NutrientGlyphDrawn(nutrientKey: $0, lineScale: 1.1) }
                }
                .rotationEffect(.degrees(sway ? 2.5 : -2.5))
                .offset(y: sway ? -3 : 3)
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(.easeInOut(duration: 6).repeatForever(autoreverses: true)) { sway = true }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A clock for one small drawing: it rests with Reduce Motion, off screen and in the background.
private struct MovingCanvas: View {
    let draw: @Sendable (GraphicsContext, CGSize, Double) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false

    private var rests: Bool { reduceMotion || !onScreen || scenePhase != .active }

    var body: some View {
        let draw = draw, still = reduceMotion
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: rests)) { timeline in
            let time: Double = still ? 0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
            Canvas { context, size in draw(context, size, time) }
        }
        .modifier(OnScreenModifier(visible: $onScreen))
        .accessibilityHidden(true)
    }
}

/// A small cubic lattice, slowly turning.
struct LatticeDrawing: View {
    var body: some View {
        MovingCanvas { context, size, time in LatticeDrawing.draw(context, size: size, time: time) }
    }

    nonisolated private static func draw(_ context: GraphicsContext, size: CGSize, time: Double) {
        let turn: Double = 0.5 + time * 0.12
        let scale: Double = Double(min(size.width / 2.3, size.height / 1.55)) * 0.84
        var points: [CGPoint] = []
        var bonds = Path()
        for index in 0..<27 {
            let x = index % 3, y = (index / 3) % 3, z = index / 9
            let across: Double = Double(x - 1) * 0.52, down: Double = Double(y - 1) * 0.52, deep: Double = Double(z - 1) * 0.52
            let turned: Double = across * cos(turn) + deep * sin(turn)
            let away: Double = deep * cos(turn) - across * sin(turn)
            let px: Double = Double(size.width) / 2 + turned * scale
            let py: Double = Double(size.height) / 2 + (down * 0.93 - away * 0.36) * scale
            let point = CGPoint(x: px, y: py)
            points.append(point)
            for (step, has) in [(1, x > 0), (3, y > 0), (9, z > 0)] where has {
                bonds.move(to: points[index - step])
                bonds.addLine(to: point)
            }
        }
        context.stroke(bonds, with: .color(.white.opacity(0.5)), lineWidth: 1.1)
        for (index, point) in points.enumerated() {
            let radius: CGFloat = CGFloat(scale * (index % 2 == 1 ? 0.034 : 0.055))
            let dot = Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
            context.stroke(dot, with: .color(.white.opacity(0.95)), lineWidth: 1.2)
            if index % 4 == 0 { context.fill(dot, with: .color(.white.opacity(0.95))) }
        }
    }
}

/// The page's number as a line: a thin track, a moving wave up to the share, a dot at its end.
struct WaveLine: View {
    let fraction: Double

    var body: some View {
        let share = min(1, max(0, fraction))
        MovingCanvas { context, size, time in
            let middle = size.height / 2
            var track = Path()
            track.move(to: CGPoint(x: 2, y: middle))
            track.addLine(to: CGPoint(x: size.width - 2, y: middle))
            context.stroke(track, with: .color(.white.opacity(0.24)), lineWidth: 1)
            let end: Double = 2 + Double(size.width - 4) * share
            var wave = Path()
            for step in 0...90 {
                let part: Double = Double(step) / 90
                let x: Double = 2 + part * (end - 2)
                let lift: Double = 2.6 * sin((x - 2) * 0.11 - time * 1.5) * sin(part * .pi)
                let point = CGPoint(x: x, y: Double(middle) + lift)
                if step == 0 { wave.move(to: point) } else { wave.addLine(to: point) }
            }
            context.stroke(wave, with: .color(.white), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            context.fill(Path(ellipseIn: CGRect(x: end - 2.8, y: Double(middle) - 2.8, width: 5.6, height: 5.6)), with: .color(.white))
        }
        .frame(height: 18)
    }
}

/// A nutrient's share of its reference as fine ticks, lit ones breathing in the family's colour, the rest short and grey.
struct TickLine: View {
    /// 0…1; 0 when there is no share to draw.
    let fraction: Double
    let colors: [Color]
    /// So the rows do not move together.
    var phase: Int = 0

    var body: some View {
        let share = min(1, max(0, fraction)), colors = colors, offset = Double(phase)
        MovingCanvas { context, size, time in
            let count = max(1, Int((size.width - 2) / 5))
            let lit = Int((Double(count) * share).rounded())
            var on = Path(), off = Path()
            for index in 0..<count {
                let x: CGFloat = 2 + CGFloat(index) * 5
                let wave: Double = 0.62 + 0.22 * sin(Double(index) * 0.42 - time * 1.2 + offset)
                let tall: CGFloat = size.height * CGFloat(index < lit ? wave : 0.26)
                let top = CGPoint(x: x, y: (size.height - tall) / 2), foot = CGPoint(x: x, y: (size.height + tall) / 2)
                if index < lit {
                    on.move(to: top)
                    on.addLine(to: foot)
                } else {
                    off.move(to: top)
                    off.addLine(to: foot)
                }
            }
            context.stroke(off, with: .color(HomeTheme.day.ink.opacity(0.13)), lineWidth: 2)
            context.stroke(on, with: .linearGradient(Gradient(colors: colors), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)), lineWidth: 2)
        }
        .frame(height: 18)
    }
}
