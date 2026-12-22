import SwiftUI

extension Color {
    init(_ rgb: SignalRGB) {
        self.init(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: 1)
    }
}

/// One clock for the instruments and the grounds behind them, so they keep the same beat.
enum SignalClock {
    private static let zero = Date()
    /// Everything on the cards runs at this share of its first speed (owner, 2026-12-22: slower, also in the red).
    private static let tempo = 0.7
    static func time(_ date: Date) -> Double { date.timeIntervalSince(zero) * tempo }
}

/// Holds a card's breath between two frames.
@MainActor
final class SignalBreathKeeper {
    private var breath: SignalBreath?

    func now(_ kind: SignalKind, score: Double, at time: Double) -> SignalBreath {
        var next = breath ?? SignalBreath(kind: kind, score: score, at: time)
        next.advance(kind: kind, score: score, to: time)
        breath = next
        return next
    }
}

/// The coloured ground of a signal card: a linear base with soft elliptical glows that drift slowly, and breathe: they swell and come
/// together, then part, at the pace of the card's instrument (`SignalBreath`).
struct SignalField: View {
    let kind: SignalKind
    let score: Double
    var dark = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false
    @State private var keeper = SignalBreathKeeper()

    var body: some View {
        let paused: Bool = reduceMotion || !visible || scenePhase != .active
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: paused)) { timeline in
            let time: Double = SignalClock.time(timeline.date)
            let still: Bool = reduceMotion
            let kind = self.kind
            let score = self.score
            let dark = self.dark
            let breath: SignalBreath? = still ? nil : keeper.now(kind, score: score, at: time)
            Canvas { context, size in
                SignalFieldDrawing.draw(&context, size: size, kind: kind, score: score, dark: dark, time: still ? nil : time, breath: breath)
            }
        }
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private enum SignalFieldDrawing {
    /// One elliptical glow, in percent of the drifting layer (140 % of the card), as the CSS writes it.
    struct Glow {
        let w: Double
        let h: Double
        let x: Double
        let y: Double
        /// (glow colour index, opacity, location)
        let stops: [(Int, Double, Double)]
    }

    static func draw(_ context: inout GraphicsContext, size: CGSize, kind: SignalKind, score: Double, dark: Bool, time: Double?, breath: SignalBreath?) {
        let colors = SignalPalette.field(kind, score: score, dark: dark)
        base(&context, size: size, kind: kind, colors: colors.edges)

        var layer = context
        if let time {
            drift(&layer, size: size, kind: kind, time: time)
        }
        // The first CSS layer is on top, so paint from the last.
        for (index, glow) in glows(kind).enumerated().reversed() {
            let swing: Double = breath?.swing(delay: Double(index) * 0.45) ?? 0
            paint(breathing(glow, swing: swing, unrest: breath?.unrest ?? 0), in: layer, size: size, colors: colors.glows)
        }
    }

    /// Breathed in, a glow is larger, stronger and nearer the middle, where the colours meet; gently when all is well, deeper when it is not.
    private static func breathing(_ glow: Glow, swing: Double, unrest: Double) -> Glow {
        let swell: Double = 1 + swing * (0.09 + 0.06 * unrest)
        let pull: Double = swing * (0.10 + 0.05 * unrest)
        let light: Double = 1 - (0.10 + 0.08 * unrest) * (1 - swing) / 2
        return Glow(w: glow.w * swell, h: glow.h * swell, x: glow.x + (50 - glow.x) * pull, y: glow.y + (50 - glow.y) * pull,
                    stops: glow.stops.map { ($0.0, $0.1 * light, $0.2) })
    }

    private static func base(_ context: inout GraphicsContext, size: CGSize, kind: SignalKind, colors: [SignalRGB]) {
        let degrees: Double
        let locations: [Double]
        switch kind {
        case .focus, .motivation:
            degrees = 172
            locations = [0, 0.27, 0.62, 1]
        case .digestion:
            degrees = 174
            locations = [0, 0.38, 0.68, 1]
        case .stress:
            degrees = 174
            locations = [0, 0.34, 0.72, 1]
        case .energy, .sleep, .mood:
            degrees = 150
            locations = [0, 0.45, 1]
        }
        let angle: Double = degrees * Double.pi / 180
        let dx: Double = sin(angle)
        let dy: Double = -cos(angle)
        let w = Double(size.width)
        let h = Double(size.height)
        let half: Double = (abs(w * dx) + abs(h * dy)) / 2
        let from = CGPoint(x: w / 2 - dx * half, y: h / 2 - dy * half)
        let to = CGPoint(x: w / 2 + dx * half, y: h / 2 + dy * half)
        let stops: [Gradient.Stop] = zip(colors, locations).map { Gradient.Stop(color: Color($0), location: CGFloat($1)) }
        context.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .linearGradient(Gradient(stops: stops), startPoint: from, endPoint: to)
        )
    }

    /// Back and forth over 13 s (17 s, reversed, on every second card).
    private static func drift(_ context: inout GraphicsContext, size: CGSize, kind: SignalKind, time: Double) {
        let even: Bool = kind == .energy || kind == .mood
        let duration: Double = even ? 17 : 13
        var u: Double = (1 - cos(Double.pi * time / duration)) / 2
        if even { u = 1 - u }
        let w: Double = Double(size.width) * 1.4
        let h: Double = Double(size.height) * 1.4
        let tx: Double = (-0.04 + 0.09 * u) * w
        let ty: Double = (-0.03 + 0.07 * u) * h
        let scale = CGFloat(1 + 0.08 * u)
        context.translateBy(x: size.width / 2 + CGFloat(tx), y: size.height / 2 + CGFloat(ty))
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -size.width / 2, y: -size.height / 2)
    }

    private static func paint(_ glow: Glow, in context: GraphicsContext, size: CGSize, colors: [SignalRGB]) {
        let w = Double(size.width)
        let h = Double(size.height)
        let cx: Double = -0.2 * w + glow.x / 100 * 1.4 * w
        let cy: Double = -0.2 * h + glow.y / 100 * 1.4 * h
        let rx: Double = glow.w / 100 * 1.4 * w
        let ry: Double = glow.h / 100 * 1.4 * h
        guard rx > 0, ry > 0 else { return }
        var ellipse = context
        ellipse.translateBy(x: CGFloat(cx), y: CGFloat(cy))
        ellipse.scaleBy(x: CGFloat(rx), y: CGFloat(ry))
        let stops: [Gradient.Stop] = glow.stops.map { index, opacity, location in
            Gradient.Stop(color: Color(colors[index]).opacity(opacity), location: CGFloat(location))
        }
        ellipse.fill(
            Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)),
            with: .radialGradient(Gradient(stops: stops), center: .zero, startRadius: 0, endRadius: 1)
        )
    }

    private static func soft(_ w: Double, _ h: Double, _ x: Double, _ y: Double, _ index: Int, _ alpha: Double, hold: Double = 0) -> Glow {
        Glow(w: w, h: h, x: x, y: y, stops: [(index, alpha, 0), (index, alpha, hold), (index, 0, 1)])
    }

    private static func glows(_ kind: SignalKind) -> [Glow] {
        switch kind {
        case .focus, .motivation:
            return [soft(46, 52, 88, 88, 0, 0.7), soft(44, 44, 78, 6, 1, 0.55), soft(40, 46, 22, 78, 2, 0.6)]
        case .digestion:
            return [soft(40, 32, 50, 54, 0, 0.88), soft(34, 26, 8, 72, 1, 0.55), soft(66, 42, 78, 90, 2, 0.8)]
        case .stress:
            return [soft(30, 38, 50, 66, 0, 0.85), soft(36, 40, 14, 14, 1, 0.5), soft(50, 40, 84, 88, 2, 0.7)]
        case .energy, .sleep, .mood:
            let core = Glow(w: 43, h: 39, x: 47, y: 50, stops: [(1, 0.97, 0), (2, 0.92, 0.46), (3, 0.5, 0.8), (3, 0, 1)])
            return [soft(42, 18, 30, 24, 0, 0.94, hold: 0.42), soft(53, 21, 49, 75, 0, 0.95, hold: 0.64), core]
        }
    }
}
