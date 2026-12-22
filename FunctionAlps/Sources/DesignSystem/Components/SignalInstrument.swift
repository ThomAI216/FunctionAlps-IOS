import SwiftUI

/// The small instrument of a signal card: calm when the score is good; when it is low its shape comes apart, in larger, uneven steps, not faster ones. White on a coloured card; in grey ink,
/// at half speed, on one that waits for its answer.
struct SignalInstrument: View {
    let kind: SignalKind
    let score: Double
    var hours: Double? = nil
    /// Holds the drawing on one frame.
    var still = false
    /// The check-in's sleep card: the same wave, as wide as the card. Energy: only the light, along the slider's own fill.
    var wide = false
    /// No answer yet.
    var waiting = false
    var dark = false
    /// Another colour than white, for the light on the energy slider.
    var colour: Color? = nil
    /// Another canvas than the card's, for the head of a signal's page.
    var canvas: CGSize? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false

    static func size(for kind: SignalKind) -> CGSize {
        switch kind {
        case .focus: CGSize(width: 132, height: 132)
        case .energy: CGSize(width: 130, height: 30)
        case .sleep: CGSize(width: 130, height: 50)
        case .mood: CGSize(width: 134, height: 46)
        case .digestion: CGSize(width: 120, height: 120)
        case .stress: CGSize(width: 250, height: 122)
        case .motivation: CGSize(width: 134, height: 46)
        }
    }

    var body: some View {
        let frozen: Bool = still || reduceMotion || !visible || scenePhase != .active
        let size: CGSize = canvas ?? Self.size(for: kind)
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: frozen)) { timeline in
            let time: Double = frozen ? 2 : SignalClock.time(timeline.date)
            let kind = self.kind
            let score = self.score
            let hours = self.hours
            let wide = self.wide
            let pen = SignalDrawing(tint: colour ?? (waiting && !dark ? Color(.sRGB, red: 52 / 255, green: 68 / 255, blue: 60 / 255) : .white), strength: waiting ? 0.55 : 1, waiting: waiting)
            let pace: Double = waiting ? 0.5 : 1
            Canvas { context, drawn in
                pen.draw(&context, size: drawn, kind: kind, time: time * pace, score: score, hours: hours, wide: wide)
            }
        }
        .frame(width: wide && canvas == nil ? nil : size.width, height: wide && canvas == nil ? nil : size.height)
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct SignalDrawing: Sendable {
    let tint: Color
    let strength: Double
    let waiting: Bool

    func draw(_ context: inout GraphicsContext, size: CGSize, kind: SignalKind, time t: Double, score s: Double, hours: Double?, wide: Bool) {
        let w = Double(size.width)
        let h = Double(size.height)
        let bad: Double = SignalPalette.bad(s)
        switch kind {
        case .focus: focus(&context, w: w, h: h, t: t, bad: bad)
        case .energy where wide: shine(&context, from: 3, to: max(5, w - 3), y: h / 2, t: t, bad: bad, glow: false)
        case .energy: energy(&context, w: w, t: t, s: s, bad: bad)
        case .sleep: sleep(&context, w: w, h: h, t: t, bad: bad, hours: hours, wide: wide)
        case .mood: mood(&context, w: w, t: t, s: s, bad: bad)
        case .digestion: digestion(&context, w: w, t: t, s: s, bad: bad)
        case .stress: gauge(&context, w: w, t: t, s: s, bad: bad)
        case .motivation: sunrise(&context, w: w, h: h, t: t, s: s, bad: bad)
        }
    }

    private func ink(_ alpha: Double) -> GraphicsContext.Shading {
        .color(shade(alpha))
    }

    private func shade(_ alpha: Double) -> Color {
        tint.opacity(max(0, min(1, alpha * strength)))
    }

    private func style(_ width: Double) -> StrokeStyle {
        StrokeStyle(lineWidth: CGFloat(width), lineCap: .round, lineJoin: .miter, miterLimit: 8)
    }

    private func segment(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: x1, y: y1))
        path.addLine(to: CGPoint(x: x2, y: y2))
        return path
    }

    private func circle(_ x: Double, _ y: Double, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    }

    private func triangle(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint) -> Path {
        var path = Path()
        path.addLines([a, b, c])
        path.closeSubpath()
        return path
    }

    private func focus(_ context: inout GraphicsContext, w: Double, h: Double, t: Double, bad: Double) {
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

    private func tip(_ m: Int, seed: Double, t: Double) -> Double {
        let sign: Double = m % 2 == 0 ? -1 : 1
        return sign * (2 + 14 * SignalPalette.glide(Double(m) + seed, t * 1.3))
    }

    /// Only the line lives: a wide slow shine when energy is good, short restless flickers when it is low.
    private func energy(_ context: inout GraphicsContext, w: Double, t: Double, s: Double, bad: Double) {
        let x: Double = 7 + (s - 1) / 9 * (w - 14)
        let y: Double = 10
        let end: Double = max(5, x - 8)
        context.stroke(segment(min(w - 3, x + 8), y, w - 3, y), with: ink(0.26), style: style(5))
        shine(&context, from: 3, to: end, y: y, t: t, bad: bad, glow: true)
        let cursor = triangle(CGPoint(x: x, y: y - 4), CGPoint(x: x + 7, y: y + 10), CGPoint(x: x - 7, y: y + 10))
        context.fill(cursor, with: ink(1))
    }

    private func shine(_ context: inout GraphicsContext, from start: Double, to end: Double, y: Double, t: Double, bad: Double, glow glows: Bool) {
        let run: Double = (t * 0.3).truncatingRemainder(dividingBy: 1.7) - 0.35
        let n = 16
        var stops: [Gradient.Stop] = []
        for i in 0...n {
            let q = Double(i) / Double(n)
            let distance: Double = (q - run) * 4.5
            let shine: Double = exp(-distance * distance)
            let flick: Double = SignalPalette.glide(Double(i) + 30, t * 1.2)
            let calm: Double = (0.16 + 0.34 * q + 0.75 * shine) * (1 - bad)
            let restless: Double = (0.2 + 0.7 * flick) * bad
            stops.append(Gradient.Stop(color: shade(calm + restless), location: CGFloat(q)))
        }
        let glow: Double = !glows ? 0 : 16 * (1 - bad) * max(0, sin(min(1, max(0, run)) * Double.pi))
        var line = context
        if glow > 0 {
            line.addFilter(.shadow(color: shade(0.9 * (1 - bad)), radius: CGFloat(glow / 2)))
        }
        line.stroke(
            segment(start, y, end, y),
            with: .linearGradient(Gradient(stops: stops), startPoint: CGPoint(x: start, y: 0), endPoint: CGPoint(x: end, y: 0)),
            style: style(5)
        )
    }

    /// The night as a wave of bars, with a marker at the hours slept.
    private func sleep(_ context: inout GraphicsContext, w: Double, h: Double, t: Double, bad: Double, hours: Double?, wide: Bool) {
        let n = wide ? 45 : 19
        let inset: Double = wide ? 6 : 3
        let k: Double = h / 50
        let c: Double = 31 * k
        var mark = -1
        if let hours {
            let position: Double = hours / 10 * Double(n - 1)
            mark = Int(max(0, min(Double(n - 1), position)).rounded())
        }
        for i in 0..<n {
            let q = Double(i)
            let x: Double = inset + q * (w - 2 * inset) / Double(n - 1)
            if i == mark {
                context.stroke(segment(x, c - 14 * k, x, c + 16 * k), with: ink(1), style: style(2.2))
                let top: Double = c - 19 * k
                context.fill(triangle(CGPoint(x: x, y: top), CGPoint(x: x - 6, y: top - 10), CGPoint(x: x + 6, y: top - 10)), with: ink(1))
                continue
            }
            let wave: Double = sin(q * 0.55 - t * 1.1)
            let swell: Double = wide ? 3 * sin(q * 0.17 - t * 0.6) : 0
            let calm: Double = (12 + 2.5 * wave + swell) * (1 - bad)
            let restless: Double = (3 + 14 * SignalPalette.glide(q, t)) * bad
            let height: Double = (calm + restless) * k
            context.stroke(segment(x, c - height, x, c + height), with: ink(0.36 + 0.2 * wave), style: style(1.5))
        }
    }

    /// Motivation: the sun over a horizon, higher and longer-rayed the more there is.
    private func sunrise(_ context: inout GraphicsContext, w: Double, h: Double, t: Double, s: Double, bad: Double) {
        let y0: Double = h - 5
        let x: Double = w - 62
        let q: Double = (s - 1) / 9
        let r: Double = 11
        let cy: Double = y0 + 9 - q * 25
        let n = 21
        context.stroke(segment(3, y0, w - 3, y0), with: ink(0.45), style: style(1.5))
        var sky = context
        sky.clip(to: Path(CGRect(x: -20, y: -60, width: w + 40, height: y0 + 59)))
        for i in 0..<n {
            let p = Double(i)
            let a: Double = -Double.pi + p / Double(n - 1) * Double.pi * 1.16 - 0.25
            let wave: Double = 0.5 + 0.5 * sin(p * 0.6 - t * 1.3)
            let flick: Double = SignalPalette.glide(p + 40, t * 1.2)
            let len: Double = 3 + 9 * q + 7 * wave * (1 - bad) + 7 * flick * bad
            let alpha: Double = (0.4 + 0.5 * wave) * (1 - bad) + (0.15 + 0.6 * flick) * bad
            let ray = segment(x + cos(a) * (r + 5), cy + sin(a) * (r + 5), x + cos(a) * (r + 5 + len), cy + sin(a) * (r + 5 + len))
            sky.stroke(ray, with: ink(alpha), style: style(1.5))
        }
        sky.fill(circle(x, cy, r), with: ink(1))
    }

    private func mood(_ context: inout GraphicsContext, w: Double, t: Double, s: Double, bad: Double) {
        let n = 11
        let goal: Double = 36 - (s - 1) / 9 * 27
        for i in 0..<n {
            let q = Double(i) / Double(n - 1)
            let x: Double = 4 + Double(i) * (w - 16) / Double(n - 1)
            let last: Bool = i == n - 1
            let base: Double = 24 + (goal - 24) * q * q
            let calmSwing: Double = last ? 1.2 : 4.5
            let restlessSwing: Double = last ? 1 : 18
            let calm: Double = calmSwing * sin(Double(i) * 1.15 - t * 1.2) * (1 - bad)
            let restless: Double = restlessSwing * (SignalPalette.glide(Double(i) + 9, t * 0.7) - 0.5) * bad
            let y: Double = base + calm + restless
            context.fill(circle(x, y, 2 + 1.7 * q), with: ink(0.36 + 0.64 * q))
            if last {
                let p: Double = (t * 0.5).truncatingRemainder(dividingBy: 1)
                context.stroke(circle(x, y, 5 + 5 * p), with: ink(0.7 * (1 - p)), style: style(1))
            }
        }
    }

    /// Stress: digestion's dial cut in half. Calm, its bars roll in one slow wave; tense, they come apart in uneven spikes.
    /// `s` is how calm the member is, as stored; the needle reads the tension, calm on the left.
    private func gauge(_ context: inout GraphicsContext, w: Double, t: Double, s: Double, bad: Double) {
        let k: Double = w / 250
        let cx: Double = w / 2
        let cy: Double = 115 * k
        let radius: Double = 88 * k
        let n = w > 200 ? 61 : 39
        let shake: Double = 0.028 * bad * (SignalPalette.glide(5, t * 1.2) - 0.5)
        let sway: Double = 0.006 * (1 - bad) * sin(t * 1.1)
        let at: Double = max(0, min(1, (10 - s) / 9 + shake + sway))
        let run: Double = (t * 0.3).truncatingRemainder(dividingBy: 1.7) - 0.35
        for i in 0..<n {
            let q = Double(i) / Double(n - 1)
            let a: Double = Double.pi * (1 + q)
            let distance: Double = (q - run) * 7
            let glow: Double = exp(-distance * distance)
            let calm: Double = 9 + 5 * sin(q * 9.4 - t * 1.6) + 6 * glow
            let reach: Double = i % 2 == 0 ? 8 : 23
            let spike: Double = 3 + reach * SignalPalette.glide(Double(i), t * 1.2)
            let r: Double = radius - 7 * k * bad * SignalPalette.glide(Double(i) + 70, t)
            let len: Double = (calm * (1 - bad) + spike * bad) * k
            let lit: Bool = !waiting && q <= at + 0.004
            let alpha: Double = (lit ? 0.92 : 0.34) + 0.3 * glow * (1 - bad)
            let bar = segment(cx + cos(a) * r, cy + sin(a) * r, cx + cos(a) * (r + len), cy + sin(a) * (r + len))
            context.stroke(bar, with: ink(alpha), style: style(max(1.4, 1.6 * k)))
        }
        guard !waiting else { return }
        // The needle, short so the number keeps the middle.
        let angle: Double = Double.pi * (1 + at)
        let c: Double = cos(angle)
        let d: Double = sin(angle)
        let inner: Double = radius - 27 * k
        let outer: Double = radius - 7 * k
        let half: Double = 4.2 * max(0.8, k)
        let point = CGPoint(x: cx + c * outer, y: cy + d * outer)
        let left = CGPoint(x: cx + c * inner - d * half, y: cy + d * inner + c * half)
        let right = CGPoint(x: cx + c * inner + d * half, y: cy + d * inner - c * half)
        context.fill(triangle(point, left, right), with: ink(1))
    }

    private func digestion(_ context: inout GraphicsContext, w: Double, t: Double, s: Double, bad: Double) {
        let c: Double = w / 2
        let n = 60
        let lit = Int((s / 10 * Double(n)).rounded())
        let run: Double = (t * 7).truncatingRemainder(dividingBy: Double(n))
        for i in 0..<n {
            let a: Double = -Double.pi / 2 + Double(i) / Double(n) * 2 * Double.pi
            let gap: Double = abs(Double(i) - run)
            let near: Double = min(gap, Double(n) - gap)
            let glow: Double = exp(-near * near / 14)
            let jitter: Double = 7 * SignalPalette.glide(Double(i), t) * bad
            let len: Double = 4 + 3.5 * glow * (1 - bad) + jitter
            let r: Double = 48 - 8 * SignalPalette.glide(Double(i) + 70, t * 0.8) * bad
            let alpha: Double = (i < lit ? 0.92 : 0.34) + 0.3 * glow
            let tick = segment(c + cos(a) * r, c + sin(a) * r, c + cos(a) * (r + len), c + sin(a) * (r + len))
            context.stroke(tick, with: ink(alpha), style: style(1.5))
        }
    }
}
