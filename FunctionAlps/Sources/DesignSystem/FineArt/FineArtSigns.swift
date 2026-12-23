import SwiftUI

/// What a meal brings enough of, one small moving sign each (owner, 2026-12-23, approved picture `MealSigns`). When a meal shows one, its
/// colour and its name live with the meals (`MealSignPicker`, `MealInk`); here they are only drawn, with the same maths as the mockup.
enum MealSign: String, CaseIterable, Hashable, Sendable {
    case protein, fibre, antioxidants, omega3, carbs, vitamins, minerals, plants, fats
}

/// The drawings of the signs, made to be told apart at 44 points.
enum FineSigns {
    /// `tips` colours the six ends of the plants, in turn; the other signs have one ink.
    static func draw(_ sign: MealSign, with brush: FineBrush, tips: [Color] = []) {
        let pen = SignPen(brush: brush)
        switch sign {
        case .protein: protein(pen)
        case .fibre: fibre(pen)
        case .antioxidants: antioxidants(pen)
        case .omega3: omega3(pen)
        case .carbs: carbs(pen)
        case .vitamins: vitamins(pen)
        case .minerals: minerals(pen)
        case .plants: plants(pen, tips: tips)
        case .fats: fats(pen)
        }
    }

    /// Places run from -1 to 1 around the middle, sizes in parts of the radius.
    struct SignPen {
        let brush: FineBrush
        let r: Double
        let line: Double
        var t: Double { brush.t }

        init(brush: FineBrush) {
            self.brush = brush
            r = brush.radius
            line = 1.3 * (brush.width / 44).squareRoot()
        }

        func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: brush.cx + x * r, y: brush.cy + y * r) }
        func at(_ p: SIMD2<Double>) -> CGPoint { at(p.x, p.y) }

        func segment(_ a: SIMD2<Double>, _ b: SIMD2<Double>, _ alpha: Double, _ width: Double? = nil) {
            brush.segment(at(a), at(b), alpha, width ?? line)
        }

        func dot(_ p: SIMD2<Double>, _ size: Double, _ alpha: Double) {
            brush.dot(brush.cx + p.x * r, brush.cy + p.y * r, size * r, alpha)
        }
    }

    static func turned(_ p: SIMD2<Double>, _ angle: Double) -> SIMD2<Double> {
        let c: Double = cos(angle), s: Double = sin(angle)
        return SIMD2<Double>(p.x * c - p.y * s, p.x * s + p.y * c)
    }

    /// A light that comes and goes once a turn: 1 half way through it, 0 far from there.
    private static func bump(_ share: Double, _ width: Double) -> Double {
        let away: Double = (FineMath.frac(share) - 0.5) / width
        return exp(-away * away)
    }

    // MARK: Protein

    /// A chain of beads that curls into two loops and breathes.
    private static func protein(_ pen: SignPen) {
        let t = pen.t
        let loop: Double = 0.33 * (1 + 0.08 * sin(t * 0.8))
        let swell: Double = 0.34 * (1 + 0.06 * sin(t * 0.8))
        func place(_ v: Double) -> SIMD2<Double> {
            let turn: Double = v * 4 * Double.pi
            let a: Double = Double.pi + turn
            let x: Double = -0.86 + 0.137 * turn - loop * sin(a)
            let y: Double = swell * cos(a) - 0.02
            return turned(SIMD2<Double>(x * 0.9, y * 0.9), -0.42)
        }
        pen.brush.line(120, 0.85, pen.line * 1.15) { pen.at(place($0)) }
        for i in 0...16 {
            let v: Double = Double(i) / 16
            let light: Double = bump(v - t * 0.16, 0.12)
            pen.dot(place(v), 0.08 + 0.035 * light, 0.8 + 0.2 * light)
        }
    }

    // MARK: Fibre

    /// A loose weave: three strands one way, three the other, sliding, each passing over and under in turn.
    private static func fibre(_ pen: SignPen) {
        let t = pen.t
        let slide: Double = 0.35 * sin(t * 0.6)
        for way in 0..<2 {
            for strand in 0..<3 {
                let j = Double(strand)
                let phase: Double = j * Double.pi + Double(way) * Double.pi / 2 + slide
                let lift: Double = (j - 1) * 0.44 + 0.03 * sin(t * 0.8 + j * 2)
                pen.brush.line(48, way == 0 ? 1 : 0.75, pen.line * 1.15) { v in
                    let x: Double = -0.8 + 1.6 * v
                    let y: Double = lift + 0.11 * sin(x * 7.14 + phase)
                    let p = way == 0 ? SIMD2<Double>(x, y) : SIMD2<Double>(y, x)
                    return pen.at(turned(p, Double.pi / 4))
                }
            }
        }
    }

    // MARK: Antioxidants

    /// A core that holds a ring; a stray spark comes, meets it and goes calm.
    private static func antioxidants(_ pen: SignPen) {
        let t = pen.t
        let way: Double = t / 4.2 + 0.25
        let round: Double = way.rounded(.down)
        let q: Double = way - round
        let side: Double = -0.7 + round * 2.4
        let met: Double = q < 0.42 ? 0 : exp(-(q - 0.42) * 5)
        pen.dot(SIMD2<Double>(0, 0), 0.17 + 0.015 * sin(t * 1.3), 1)
        pen.brush.ring(pen.brush.cx, pen.brush.cy, pen.r * 0.32, 0.45, pen.line * 0.8)
        for i in 0..<12 {
            let a: Double = Double(i) / 12 * FineMath.tau + t * 0.12
            let turns: Double = (a - side) / FineMath.tau
            let apart: Double = abs(turns - turns.rounded()) * FineMath.tau
            let light: Double = met * exp(-apart * apart * 2.5)
            let out: Double = 0.62 - 0.07 * light
            pen.dot(SIMD2<Double>(cos(a) * out, sin(a) * out), 0.07 + 0.05 * light, 0.75 + 0.25 * light)
        }
        spark(pen, q: q, side: side)
    }

    private static func spark(_ pen: SignPen, q: Double, side: Double) {
        let coming = q < 0.42
        let go: Double = min(1, q / 0.42)
        let out: Double = coming ? 0.9 - 0.16 * go * go : 0.74 + 0.14 * min(1, (q - 0.42) * 2)
        let alpha: Double = coming ? 1 : max(0, 1 - (q - 0.42) * 1.4)
        let far: Double = min(0.97, out + 0.2)
        let head = SIMD2<Double>(cos(side) * out, sin(side) * out)
        let tail = SIMD2<Double>(cos(side) * far, sin(side) * far)
        pen.segment(head, tail, alpha * 0.8, pen.line * 1.2)
        pen.dot(head, 0.1, alpha)
    }

    // MARK: Omega-3

    /// One long zigzag of carbons with its three double lines.
    private static func omega3(_ pen: SignPen) {
        let points: [SIMD2<Double>] = (0..<8).map { i in
            let n = Double(i)
            let x: Double = -1 + n * 2 / 7
            let y: Double = (i % 2 == 1 ? -0.19 : 0.19) + 0.045 * sin(pen.t * 0.9 + n * 0.8)
            return turned(SIMD2<Double>(x, y), -0.55)
        }
        for i in 0..<7 {
            let a = points[i], b = points[i + 1]
            pen.segment(a, b, 0.95)
            guard i % 2 == 1 else { continue }
            let along: SIMD2<Double> = b - a
            let squared: Double = along.x * along.x + along.y * along.y
            let apart: Double = 0.19 / max(0.001, squared.squareRoot())
            let beside = SIMD2<Double>(-along.y * apart, along.x * apart)
            let inset = SIMD2<Double>(along.x * 0.14, along.y * 0.14)
            let from: SIMD2<Double> = a + inset + beside
            let to: SIMD2<Double> = b - inset + beside
            pen.segment(from, to, 0.95)
        }
        for p in points { pen.dot(p, 0.065, 1) }
    }

    // MARK: Carbs

    private static let grains: [SIMD2<Double>] = [SIMD2(-0.6, -0.36), SIMD2(0, -0.36), SIMD2(0.6, -0.36), SIMD2(-0.3, 0.38), SIMD2(0.3, 0.38)]

    /// Grains lighting one after another, slowly and evenly.
    private static func carbs(_ pen: SignPen) {
        let half = CGSize(width: pen.r * 0.15, height: pen.r * 0.32)
        for (i, grain) in grains.enumerated() {
            let light: Double = bump(pen.t * 0.28 - Double(i) * 0.17, 0.16)
            let middle = pen.at(grain)
            let path = Path(ellipseIn: CGRect(x: middle.x - half.width, y: middle.y - half.height, width: half.width * 2, height: half.height * 2))
            pen.brush.fill(path, 0.3 + 0.7 * light)
            pen.brush.stroke(path, 0.95, pen.line * 0.8)
        }
    }

    // MARK: Vitamins

    /// A ring of six with a tail.
    private static func vitamins(_ pen: SignPen) {
        let sway: Double = 0.22 * sin(pen.t * 0.5)
        let ring: [SIMD2<Double>] = (0..<6).map { i in
            let a: Double = Double(i) * FineMath.tau / 6
            let x: Double = -0.34 + 0.5 * cos(a)
            let y: Double = 0.14 + 0.5 * sin(a)
            return turned(SIMD2<Double>(x, y), sway)
        }
        let near = turned(SIMD2<Double>(0.47, -0.3), sway)
        let end = turned(SIMD2<Double>(0.76, -0.6), sway)
        for i in 0..<6 { pen.segment(ring[i], ring[(i + 1) % 6], 0.9) }
        pen.segment(ring[5], near, 0.9)
        pen.segment(near, end, 0.9)
        for p in ring { pen.dot(p, 0.09, 1) }
        pen.dot(near, 0.09, 1)
        pen.dot(end, 0.15, 1)
    }

    // MARK: Minerals

    /// A small cubic lattice, turning.
    private static func minerals(_ pen: SignPen) {
        let yaw: Double = pen.t * 0.22
        let cy: Double = cos(yaw), sy: Double = sin(yaw), cp: Double = cos(0.52), sp: Double = sin(0.52)
        let corners: [SIMD3<Double>] = (0..<8).map { i in
            let x: Double = i & 1 != 0 ? 0.56 : -0.56
            let y: Double = i & 2 != 0 ? 0.56 : -0.56
            let z: Double = i & 4 != 0 ? 0.56 : -0.56
            let wide: Double = x * cy + z * sy
            let deep: Double = z * cy - x * sy
            return SIMD3<Double>(wide, y * cp - deep * sp, y * sp + deep * cp)
        }
        for i in 0..<8 {
            for bit in [1, 2, 4] where i & bit == 0 {
                let a = corners[i], b = corners[i | bit]
                let near: Double = FineMath.clamp((a.z + b.z) / 2 + 0.6)
                pen.segment(SIMD2<Double>(a.x, a.y), SIMD2<Double>(b.x, b.y), 0.35 + 0.6 * near)
            }
        }
        for p in corners { pen.dot(SIMD2<Double>(p.x, p.y), 0.07 + 0.035 * (p.z + 0.8), 0.7 + 0.3 * max(0, p.z)) }
    }

    // MARK: Plants

    /// A branching of points that opens, each tip its own hue.
    private static func plants(_ pen: SignPen, tips: [Color]) {
        let t = pen.t
        let open: Double = 0.85 + 0.15 * sin(t * 0.7)
        var tip = 0
        for i in 0..<3 {
            let a: Double = -Double.pi / 2 + Double(i) * FineMath.tau / 3 + 0.1 * sin(t * 0.3)
            let fork = SIMD2<Double>(cos(a) * 0.42, sin(a) * 0.42)
            pen.segment(SIMD2<Double>(0, 0), fork, 0.85)
            for side in [-1.0, 1.0] {
                let b: Double = a + side * 0.56 * open
                let reach: Double = 0.46 * open
                let end = SIMD2<Double>(fork.x + cos(b) * reach, fork.y + sin(b) * reach)
                pen.segment(fork, end, 0.85)
                let ink = tips.isEmpty ? pen.brush.tint : tips[tip % tips.count]
                let middle = pen.at(end)
                pen.brush.context.fill(FineBrush.disc(Double(middle.x), Double(middle.y), pen.r * 0.14), with: .color(ink))
                tip += 1
            }
            pen.dot(fork, 0.06, 1)
        }
        pen.dot(SIMD2<Double>(0, 0), 0.09, 1)
    }

    // MARK: Fats

    /// Three soft parallel S curves, a bead gliding along the middle one.
    private static func fats(_ pen: SignPen) {
        let t = pen.t
        let sway: Double = 0.25 * sin(t * 0.5)
        func place(_ v: Double, _ aside: Double) -> SIMD2<Double> {
            let x: Double = -0.9 + 1.8 * v
            let y: Double = aside + 0.27 * sin(x * 3 + sway)
            return turned(SIMD2<Double>(x, y), -0.95)
        }
        for aside in [-0.38, 0, 0.38] {
            pen.brush.line(50, aside == 0 ? 1 : 0.7, pen.line * 1.6) { pen.at(place($0, aside)) }
        }
        pen.dot(place(0.5 + 0.34 * sin(t * 0.6), 0), 0.17, 1)
    }
}

/// How a meal sat, small beside its word: calm waves, sagging waves, a tight contour, a question, an estimate.
enum FineFelt: Hashable, Sendable {
    case calm, sagging, tight, ask, estimate
}

enum FineFelts {
    static func draw(_ felt: FineFelt, with brush: FineBrush) {
        switch felt {
        case .calm: calm(brush)
        case .sagging: sagging(brush)
        case .tight: tight(brush)
        case .ask: ask(brush)
        case .estimate: estimate(brush)
        }
    }

    private static func calm(_ brush: FineBrush) {
        for i in 0..<3 {
            let n = Double(i)
            brush.line(60, 0.95 - abs(n - 1) * 0.2, 1.3) { u in
                let wave: Double = sin(u * 6.6 - brush.t * 0.7 + n * 0.16) * sin(u * Double.pi)
                let y: Double = brush.cy + (n - 1) * brush.height * 0.2 + brush.height * 0.13 * wave
                return CGPoint(x: u * brush.width, y: y)
            }
        }
    }

    private static func sagging(_ brush: FineBrush) {
        let breath: Double = 0.9 + 0.1 * sin(brush.t * 0.9)
        for i in 0..<3 {
            let low: Double = Double(i) / 2
            let top: Double = brush.height * (0.1 + 0.42 * low)
            let sag: Double = brush.height * (0.46 - 0.14 * low) * breath
            brush.line(60, 0.35 + 0.65 * low, 1.3) { u in
                let deep: Double = max(0, sin(u * Double.pi))
                let y: Double = top + sag * deep * deep * deep
                return CGPoint(x: u * brush.width, y: y)
            }
        }
    }

    private static func tight(_ brush: FineBrush) {
        let breath: Double = 0.95 + 0.05 * sin(brush.t * 1.1)
        for i in 0..<2 {
            let n = Double(i)
            let size: Double = brush.radius * (0.5 + 0.42 * n) * breath
            brush.line(72, 0.95 - n * 0.25, 1.4) { u in
                let a: Double = u * FineMath.tau
                let q: Double = size * (1 + 0.045 * sin(a * 4 + brush.t * 0.8 + n))
                return CGPoint(x: brush.cx + q * cos(a) * 1.08, y: brush.cy + q * sin(a) * 0.94)
            }
        }
    }

    private static func ask(_ brush: FineBrush) {
        let r = brush.radius
        for i in 0..<26 {
            let a: Double = Double(i) / 26 * FineMath.tau + brush.t * 0.12
            let light: Double = 0.5 + 0.5 * sin(a * 2 - brush.t * 1.4)
            brush.dot(brush.cx + r * 0.78 * cos(a), brush.cy + r * 0.78 * sin(a), 1 + 1.1 * light, 0.35 + 0.65 * light)
        }
        let arm: Double = r * 0.24
        brush.segment(CGPoint(x: brush.cx - arm, y: brush.cy), CGPoint(x: brush.cx + arm, y: brush.cy), 0.95, 1.6)
        brush.segment(CGPoint(x: brush.cx, y: brush.cy - arm), CGPoint(x: brush.cx, y: brush.cy + arm), 0.95, 1.6)
    }

    private static func estimate(_ brush: FineBrush) {
        for row in 0..<3 {
            let j = Double(row)
            for i in 0..<9 {
                let u: Double = Double(i) / 8
                let fall: Double = brush.height * 0.5 * u * u * (1 - j * 0.22)
                let y: Double = brush.height * (0.18 + j * 0.2) + fall + 0.7 * sin(brush.t * 1.2 + Double(i) + j)
                brush.dot(1.5 + u * (brush.width - 3), y, 1.15, 1 - j * 0.25)
            }
        }
    }
}
