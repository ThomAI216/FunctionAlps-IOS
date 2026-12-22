import SwiftUI

/// The small white instrument of a signal card: calm when the score is good, restless when it is low.
struct SignalInstrument: View {
    let kind: SignalKind
    let score: Double
    var hours: Double? = nil
    /// Holds the drawing on one frame.
    var still = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false
    @State private var start = Date()

    static func size(for kind: SignalKind) -> CGSize {
        switch kind {
        case .focus: CGSize(width: 132, height: 132)
        case .energy: CGSize(width: 130, height: 30)
        case .sleep: CGSize(width: 130, height: 50)
        case .mood: CGSize(width: 134, height: 46)
        case .digestion: CGSize(width: 120, height: 120)
        }
    }

    var body: some View {
        let frozen: Bool = still || reduceMotion || !visible || scenePhase != .active
        let size: CGSize = Self.size(for: kind)
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: frozen)) { timeline in
            let time: Double = frozen ? 2 : timeline.date.timeIntervalSince(start)
            let kind = self.kind
            let score = self.score
            let hours = self.hours
            Canvas { context, canvas in
                SignalDrawing.draw(&context, size: canvas, kind: kind, time: time, score: score, hours: hours)
            }
        }
        .frame(width: size.width, height: size.height)
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .accessibilityHidden(true)
    }
}

private enum SignalDrawing {
    static func draw(_ context: inout GraphicsContext, size: CGSize, kind: SignalKind, time t: Double, score s: Double, hours: Double?) {
        let w = Double(size.width)
        let h = Double(size.height)
        let bad: Double = SignalPalette.bad(s)
        switch kind {
        case .focus: focus(&context, w: w, h: h, t: t, bad: bad)
        case .energy: energy(&context, w: w, t: t, s: s, bad: bad)
        case .sleep: sleep(&context, w: w, t: t, bad: bad, hours: hours)
        case .mood: mood(&context, w: w, t: t, s: s, bad: bad)
        case .digestion: digestion(&context, w: w, t: t, s: s, bad: bad)
        }
    }

    private static func ink(_ alpha: Double) -> GraphicsContext.Shading {
        .color(white(alpha))
    }

    private static func white(_ alpha: Double) -> Color {
        Color.white.opacity(max(0, min(1, alpha)))
    }

    private static func style(_ width: Double) -> StrokeStyle {
        StrokeStyle(lineWidth: CGFloat(width), lineCap: .round, lineJoin: .miter, miterLimit: 8)
    }

    private static func segment(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: x1, y: y1))
        path.addLine(to: CGPoint(x: x2, y: y2))
        return path
    }

    private static func circle(_ x: Double, _ y: Double, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    }

    private static func triangle(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint) -> Path {
        var path = Path()
        path.addLines([a, b, c])
        path.closeSubpath()
        return path
    }

    private static func focus(_ context: inout GraphicsContext, w: Double, h: Double, t: Double, bad: Double) {
        let radius: Double = 46
        let n = 240
        let teeth: Double = 34
        context.stroke(circle(w / 2, h / 2, radius), with: ink(0.3), style: style(1.6))
        let rot: Double = -0.8 + t * 0.22
        let span: Double = 2.6 + 3.68 * bad
        let waves: [(phase: Double, alpha: Double, width: Double)] = [(2.2, 0.28, 1.3), (3.6, 0.45, 1.4), (0, 1, 2.2)]
        for (index, wave) in waves.enumerated() {
            let seed = Double(index) * 50
            var path = Path()
            for i in 0...n {
                let q = Double(i) / Double(n)
                let angle: Double = rot + (q - 0.5) * span
                let env: Double = pow(max(0, sin(q * Double.pi)), 0.8)
                let calm: Double = 8.5 * sin(q * 9.4 + wave.phase - t * 1.5)
                let k: Double = q * teeth
                let j = Int(k)
                let f: Double = k - Double(j)
                let spike: Double = tip(j, seed: seed, t: t) * (1 - f) + tip(j + 1, seed: seed, t: t) * f
                let r: Double = radius + env * (calm * (1 - bad) + spike * bad)
                let point = CGPoint(x: w / 2 + cos(angle) * r, y: h / 2 + sin(angle) * r)
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            context.stroke(path, with: ink(wave.alpha), style: style(wave.width - 0.5 * bad))
        }
    }

    private static func tip(_ m: Int, seed: Double, t: Double) -> Double {
        let sign: Double = m % 2 == 0 ? -1 : 1
        return sign * (2 + 11 * SignalPalette.glide(Double(m) + seed, t * 2.6))
    }

    /// Only the line lives: a wide slow shine when energy is good, short restless flickers when it is low.
    private static func energy(_ context: inout GraphicsContext, w: Double, t: Double, s: Double, bad: Double) {
        let x: Double = 7 + (s - 1) / 9 * (w - 14)
        let y: Double = 10
        let end: Double = max(5, x - 8)
        context.stroke(segment(min(w - 3, x + 8), y, w - 3, y), with: ink(0.26), style: style(5))

        let run: Double = (t * 0.3).truncatingRemainder(dividingBy: 1.7) - 0.35
        let n = 16
        var stops: [Gradient.Stop] = []
        for i in 0...n {
            let q = Double(i) / Double(n)
            let distance: Double = (q - run) * 4.5
            let shine: Double = exp(-distance * distance)
            let flick: Double = SignalPalette.glide(Double(i) + 30, t * 2.4)
            let calm: Double = (0.16 + 0.34 * q + 0.75 * shine) * (1 - bad)
            let restless: Double = (0.2 + 0.7 * flick) * bad
            stops.append(Gradient.Stop(color: white(calm + restless), location: CGFloat(q)))
        }
        let glow: Double = 16 * (1 - bad) * max(0, sin(min(1, max(0, run)) * Double.pi))
        var line = context
        if glow > 0 {
            line.addFilter(.shadow(color: white(0.9 * (1 - bad)), radius: CGFloat(glow / 2)))
        }
        line.stroke(
            segment(3, y, end, y),
            with: .linearGradient(Gradient(stops: stops), startPoint: CGPoint(x: 3, y: 0), endPoint: CGPoint(x: end, y: 0)),
            style: style(5)
        )

        let cursor = triangle(CGPoint(x: x, y: y - 4), CGPoint(x: x + 7, y: y + 10), CGPoint(x: x - 7, y: y + 10))
        context.fill(cursor, with: ink(1))
    }

    private static func sleep(_ context: inout GraphicsContext, w: Double, t: Double, bad: Double, hours: Double?) {
        let n = 19
        var mark = -1
        if let hours {
            let position: Double = hours / 10 * Double(n - 1)
            mark = Int(max(0, min(Double(n - 1), position)).rounded())
        }
        for i in 0..<n {
            let x: Double = 3 + Double(i) * (w - 6) / Double(n - 1)
            let wave: Double = sin(Double(i) * 0.55 - t * 1.1)
            if i == mark {
                context.stroke(segment(x, 17, x, 47), with: ink(1), style: style(2.2))
                context.fill(triangle(CGPoint(x: x, y: 12), CGPoint(x: x - 6, y: 2), CGPoint(x: x + 6, y: 2)), with: ink(1))
                continue
            }
            let calm: Double = (12 + 2.5 * wave) * (1 - bad)
            let restless: Double = (3 + 11 * SignalPalette.glide(Double(i), t * 1.3)) * bad
            let height: Double = calm + restless
            context.stroke(segment(x, 31 - height, x, 31 + height), with: ink(0.36 + 0.2 * wave), style: style(1.5))
        }
    }

    private static func mood(_ context: inout GraphicsContext, w: Double, t: Double, s: Double, bad: Double) {
        let n = 11
        let goal: Double = 36 - (s - 1) / 9 * 27
        for i in 0..<n {
            let q = Double(i) / Double(n - 1)
            let x: Double = 4 + Double(i) * (w - 16) / Double(n - 1)
            let last: Bool = i == n - 1
            let base: Double = 24 + (goal - 24) * q * q
            let calmSwing: Double = last ? 1.2 : 4.5
            let restlessSwing: Double = last ? 1 : 15
            let calm: Double = calmSwing * sin(Double(i) * 1.15 - t * 1.2) * (1 - bad)
            let restless: Double = restlessSwing * (SignalPalette.glide(Double(i) + 9, t * 0.9) - 0.5) * bad
            let y: Double = base + calm + restless
            context.fill(circle(x, y, 2 + 1.7 * q), with: ink(0.36 + 0.64 * q))
            if last {
                let p: Double = (t * 0.5).truncatingRemainder(dividingBy: 1)
                context.stroke(circle(x, y, 5 + 5 * p), with: ink(0.7 * (1 - p)), style: style(1))
            }
        }
    }

    private static func digestion(_ context: inout GraphicsContext, w: Double, t: Double, s: Double, bad: Double) {
        let c: Double = w / 2
        let n = 60
        let lit = Int((s / 10 * Double(n)).rounded())
        let run: Double = (t * 7).truncatingRemainder(dividingBy: Double(n))
        for i in 0..<n {
            let a: Double = -Double.pi / 2 + Double(i) / Double(n) * 2 * Double.pi
            let gap: Double = abs(Double(i) - run)
            let near: Double = min(gap, Double(n) - gap)
            let glow: Double = exp(-near * near / 14)
            let jitter: Double = 7 * SignalPalette.glide(Double(i), t * 1.4) * bad
            let len: Double = 4 + 3.5 * glow * (1 - bad) + jitter
            let wobble: Double = SignalPalette.glide(Double(i) + 70, t) - 0.5
            let r: Double = 48 - 3 * wobble * bad * 2
            let alpha: Double = (i < lit ? 0.92 : 0.34) + 0.3 * glow
            let tick = segment(c + cos(a) * r, c + sin(a) * r, c + cos(a) * (r + len), c + sin(a) * (r + len))
            context.stroke(tick, with: ink(alpha), style: style(1.5))
        }
    }
}
