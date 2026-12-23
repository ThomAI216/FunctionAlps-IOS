import SwiftUI

// The body's own drawings: a muscle for strength, a heart for what Apple Health and the devices say.
extension FineScene {
    private static let fibres = 46

    /// How far the muscle is gathered (0…1): it takes a second, holds one, lets go slowly.
    private static func effort(_ t: Double) -> Double {
        let phase: Double = FineMath.frac(t / 5.2)
        if phase < 0.26 { return FineMath.smooth(phase / 0.26) }
        if phase < 0.46 { return 1 }
        return 1 - FineMath.smooth((phase - 0.46) / 0.54)
    }

    /// Strength: the fibres of one muscle, twisted together, light running along them.
    static func move(_ brush: FineBrush) {
        let t = brush.t
        let r = brush.radius
        let held = effort(t)
        let long: Double = min(brush.width * 0.98, r * 3) * (1 - 0.13 * held)
        let thick: Double = r * (0.44 + 0.3 * held)
        let ca: Double = cos(-0.3)
        let sa: Double = sin(-0.3)

        func place(_ i: Int, _ u: Double) -> (point: CGPoint, near: Double) {
            let n = Double(i)
            let out: Double = ((n + 0.5) / Double(fibres)).squareRoot()
            let turn: Double = n * 2.39996 + 1.5 * (u - 0.5) + t * 0.16
            let belly: Double = pow(max(0, sin(Double.pi * u)), 1.6) * (1 - 0.12 * sin(Double.pi * 2 * u)) + 0.05
            let x: Double = (u - 0.5) * long
            let y: Double = thick * belly * out * cos(turn)
            let point = CGPoint(x: brush.cx + x * ca - y * sa, y: brush.cy + x * sa + y * ca)
            return (point, 0.5 + 0.5 * out * sin(turn))
        }

        for i in 0..<fibres {
            let near = place(i, 0.5).near
            brush.line(36, 0.1 + 0.42 * near, 0.8) { place(i, $0).point }
        }
        var dots = FineBuckets()
        let scale: Double = max(0.7, r / 62)
        for i in 0..<fibres {
            for m in 1..<22 {
                let u: Double = Double(m) / 22
                let spot = place(i, u)
                let run: Double = (FineMath.frac(u - t * 0.3 + Double(i) * 0.013) - 0.5) / 0.13
                let light: Double = exp(-run * run)
                let size: Double = (0.35 + 0.75 * spot.near) * (1 + 0.7 * light * (0.4 + 0.6 * held)) * scale
                let alpha: Double = 0.12 + 0.5 * spot.near + 0.5 * light * spot.near
                dots.dot(Double(spot.point.x), Double(spot.point.y), size, alpha)
            }
        }
        dots.fill(brush)
    }

    /// One layer's point of the heart, before it turns.
    private struct HeartPoint: Sendable { let x: Double; let y: Double; let z: Double }

    private static let heartPoints: [HeartPoint] = {
        var out: [HeartPoint] = []
        for layer in -8...8 {
            let q: Double = Double(layer) / 8.6
            let wide: Double = (1 - q * q).squareRoot()
            let count = Int((24 + 66 * wide).rounded())
            let shift: Double = layer % 2 == 0 ? 0 : 0.5
            for i in 0..<count {
                let a: Double = (Double(i) + shift) / Double(count) * FineMath.tau
                let s: Double = sin(a)
                let lobes: Double = 13 * cos(a) - 5 * cos(2 * a) - 2 * cos(3 * a) - cos(4 * a)
                out.append(HeartPoint(x: s * s * s * wide, y: (lobes / 16 + 0.12) * wide, z: q * 0.62))
            }
        }
        return out
    }()

    /// What the body says: a heart in fine layers, two beats and a rest, and the signals circling it.
    static func heart(_ brush: FineBrush) {
        let t = brush.t
        let r = brush.radius
        let beat: Double = FineMath.frac(t * 0.95)
        func peak(_ middle: Double, _ width: Double) -> Double {
            let d: Double = (beat - middle) / width
            return exp(-d * d)
        }
        let push: Double = peak(0.12, 0.055) + 0.55 * peak(0.32, 0.07)
        let sway: Double = 0.55 * sin(t * 0.35)
        let cs: Double = cos(sway)
        let sn: Double = sin(sway)
        let size: Double = r * 0.66 * (1 + 0.055 * push)
        let grain: Double = max(0.8, r / 90)

        var dots = FineBuckets()
        for p in heartPoints {
            let x: Double = p.x * cs + p.z * sn
            let z: Double = p.z * cs - p.x * sn
            let near: Double = FineMath.clamp((z + 0.8) / 1.6)
            let wave: Double = ((p.y + 1) / 2 - (beat * 1.5 - 0.15)) / 0.13
            let light: Double = exp(-wave * wave)
            let px: Double = brush.cx + x * size
            let py: Double = brush.cy - (p.y * 0.97 - z * 0.2) * size
            dots.dot(px, py, (0.45 + 0.8 * near) * (1 + 0.8 * light) * grain, 0.14 + 0.55 * near + 0.5 * light * near)
        }
        for orbit in 0..<3 { signal(orbit, brush, &dots) }
        dots.fill(brush)
    }

    private static func signal(_ orbit: Int, _ brush: FineBrush, _ dots: inout FineBuckets) {
        let o = Double(orbit)
        let tilt: Double = [0.5, -0.7, 1.45][orbit]
        let reach: Double = brush.radius * (0.93 - 0.02 * o)
        let way: Double = orbit == 1 ? -1 : 1
        let ct: Double = cos(tilt)
        let st: Double = sin(tilt)
        func at(_ a: Double) -> CGPoint {
            let x: Double = reach * cos(a)
            let y: Double = reach * 0.3 * sin(a)
            return CGPoint(x: brush.cx + x * ct - y * st, y: brush.cy + x * st + y * ct)
        }
        brush.line(90, 0.2, 0.8) { at($0 * FineMath.tau) }
        for i in 0..<26 {
            let tail: Double = Double(i) / 26
            let p = at((brush.t * (0.5 + o * 0.12) - Double(i) * 0.045) * way + o * 2)
            dots.dot(Double(p.x), Double(p.y), 1.9 * (1 - tail), 1 - tail)
        }
    }
}
