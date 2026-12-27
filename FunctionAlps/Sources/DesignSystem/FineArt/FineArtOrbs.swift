import SwiftUI

/// A point of the orb on screen.
private struct FineOrbDot {
    let x: Double
    let y: Double
    let depth: Double
}

/// The website's camera: a turn around the upright axis, then a fixed tilt.
private struct FineOrbCamera {
    let cosYaw: Double
    let sinYaw: Double
    let cosTilt: Double = cos(0.3)
    let sinTilt: Double = sin(0.3)
    let originX: Double
    let originY: Double
    let reach: Double
    /// The website's canvas side that its dot and thread sizes are measured against.
    var side: Double { reach / 0.34 }

    init(_ brush: FineBrush, yaw: Double) {
        cosYaw = cos(yaw)
        sinYaw = sin(yaw)
        originX = brush.cx
        originY = brush.cy
        reach = min(brush.width, brush.height) * 0.46
    }

    func project(_ p: SIMD3<Double>) -> FineOrbDot {
        let x1: Double = p.x * cosYaw + p.z * sinYaw
        let z1: Double = -p.x * sinYaw + p.z * cosYaw
        let up: Double = p.y * cosTilt - z1 * sinTilt
        let z2: Double = p.y * sinTilt + z1 * cosTilt
        return FineOrbDot(x: originX + x1 * reach, y: originY - up * reach, depth: FineMath.clamp((z2 + 1) / 2))
    }

    /// The dot's radius and how much the website whitens it for being far.
    func size(_ depth: Double, scale: Double) -> Double {
        max(0.35, scale * side * (0.0024 + 0.0038 * depth))
    }

    static func farFade(_ depth: Double) -> Double {
        1 - 0.55 * FineMath.clamp(0.48 - 0.42 * depth)
    }
}

/// A point that can carry threads.
private struct FineOrbNode {
    let at: CGPoint
    let alpha: Double
}

extension FineScene {
    /// The website's orb, state 1: one loose sphere, its dots joined by threads.
    static func linked(_ brush: FineBrush) {
        let clock: Double = brush.t * 0.7
        // It turns slowly; "front" is judged after the turn, so it looks like the website's from every side.
        let turned: Double = (brush.t * 0.1).truncatingRemainder(dividingBy: FineMath.tau)
        let camera = FineOrbCamera(brush, yaw: turned)
        var dots = FineBuckets()
        var nodes: [FineOrbNode] = []
        for (i, home) in FineOrbMath.lattice.enumerated() {
            let seed = FineOrbMath.seeds[i]
            let facing: Double = -home.x * camera.sinYaw + home.z * camera.cosYaw
            let front: Double = FineMath.smooth(FineMath.clamp((facing + 0.25) / 0.2))
            let dot = camera.project(linkedPosition(home, seed: seed, clock: clock))
            let lit: Double = 0.4 + 0.6 * front
            let alpha: Double = min(1, lit * (0.3 + 0.7 * dot.depth))
            let scale: Double = 0.85 + 0.15 * front
            dots.dot(dot.x, dot.y, camera.size(dot.depth, scale: scale), alpha * FineOrbCamera.farFade(dot.depth))
            if alpha > 0.3, seed.node || FineOrbMath.anchors.contains(i) {
                nodes.append(FineOrbNode(at: CGPoint(x: dot.x, y: dot.y), alpha: alpha))
            }
        }
        threads(brush, nodes: nodes, reach: camera.side * 0.19)
        dots.fill(brush)
    }

    private static func linkedPosition(_ home: SIMD3<Double>, seed: FineOrbSeed, clock: Double) -> SIMD3<Double> {
        let rr: Double = 0.9 + seed.rr * 0.12
        let slow: Double = clock * 0.8
        let bx: Double = 0.055 * sin(slow * seed.speed.x + seed.phase.x)
        let by: Double = 0.055 * sin(slow * seed.speed.y + seed.phase.y)
        let bz: Double = 0.055 * sin(slow * seed.speed.z + seed.phase.z)
        let x: Double = home.x * rr + bx
        let y: Double = home.y * rr * 0.96 + by
        let z: Double = home.z * rr + bz
        return SIMD3<Double>(x, y, z)
    }

    /// Each node reaches for at most three of those after it that are near enough.
    private static func threads(_ brush: FineBrush, nodes: [FineOrbNode], reach: Double) {
        var lines = FineBuckets()
        for i in nodes.indices {
            var made = 0
            var j = i + 1
            while j < nodes.count, made < 3 {
                let a = nodes[i]
                let b = nodes[j]
                j += 1
                let dx: Double = Double(a.at.x - b.at.x)
                let dy: Double = Double(a.at.y - b.at.y)
                let d: Double = hypot(dx, dy)
                guard d < reach else { continue }
                made += 1
                let presence: Double = min(1, min(a.alpha, b.alpha) * 1.4)
                lines.segment(a.at, b.at, 0.6 * (1 - d / reach) * presence)
            }
        }
        lines.stroke(brush, 1)
    }

    /// The same place for the same star, 0 to 1.
    private static func scatter(_ a: Double, _ b: Double) -> Double { FineMath.frac(abs(sin(a * 127.1 + b * 311.7) * 43758.5453)) }

    /// A sphere of dots with the night eating into it: what is left is a crescent, turning slowly, and a few stars around it.
    static func moon(_ brush: FineBrush) {
        let camera = FineOrbCamera(brush, yaw: (brush.t * 0.06).truncatingRemainder(dividingBy: FineMath.tau))
        let radius: Double = min(brush.width, brush.height) * 0.46
        var dots = FineBuckets()
        for home in FineOrbMath.lattice {
            let dot = camera.project(home)
            // Where the shadow lies: a disc of the same size, up and to the left.
            let away: Double = hypot(dot.x - (brush.cx - radius * 0.5), dot.y - (brush.cy - radius * 0.2)) / radius
            let light: Double = FineMath.smooth(FineMath.clamp((away - 0.78) / 0.3))
            let alpha: Double = (0.06 + 0.94 * light) * (0.25 + 0.75 * dot.depth)
            if alpha > 0.03 { dots.dot(dot.x, dot.y, camera.size(dot.depth, scale: 1.1), alpha) }
        }
        for i in 0..<26 {
            let a: Double = scatter(Double(i), 3) * brush.width
            let b: Double = scatter(Double(i), 8) * brush.height
            let twinkle: Double = 0.3 + 0.35 * (0.5 + 0.5 * sin(brush.t * 0.7 + Double(i) * 1.9))
            dots.dot(a, b, 0.6 + 0.8 * scatter(Double(i), 5), twinkle)
        }
        dots.fill(brush)
    }

    /// The website's orb, state 2: solving like a Rubik's cube, one quarter turn at a time.
    static func cube(_ brush: FineBrush) {
        let clock: Double = brush.t * 0.7
        let camera = FineOrbCamera(brush, yaw: 0.04 * sin(clock * 0.18))
        let moves: Double = brush.t / FineOrbMath.movePeriod
        let move = Int(moves.rounded(.down).truncatingRemainder(dividingBy: 12))
        let turn = FineOrbMath.turn(move)
        let plan = FineOrbMath.plans[move]
        let u: Double = FineMath.clamp(FineMath.frac(moves) / 0.7)
        let angle: Double = turn.direction * Double.pi / 2 * FineMath.smooth(u)
        let settle: Double = FineMath.smooth(FineMath.clamp((u - 0.55) / 0.45))
        let glow: Double = sin(Double.pi * u)
        var dots = FineBuckets()
        for (i, home) in FineOrbMath.lattice.enumerated() {
            var p = home
            var moving: Double = 0
            var striped = false
            if u > 0, let target = plan[i] {
                let rotated = turn.rotate(home, by: angle)
                p = rotated + (target - rotated) * settle
                moving = glow
                striped = cubeStripe(home, axis: turn.axis)
            }
            let dot = camera.project(p)
            var alpha: Double = (0.3 + 0.7 * dot.depth) * FineOrbCamera.farFade(dot.depth)
            // The turning slice shows itself with light and dark stripes that travel with it.
            if striped { alpha *= 1 - 0.6 * moving } else { alpha += 0.3 * moving }
            dots.dot(dot.x, dot.y, camera.size(dot.depth, scale: 1 + 0.28 * moving), alpha)
        }
        dots.fill(brush)
    }

    private static func cubeStripe(_ p: SIMD3<Double>, axis: Int) -> Bool {
        let around: Double = axis == 1 ? atan2(p.y, p.z) : atan2(p.z, p.x)
        let band: Double = (around + Double.pi) / FineMath.tau * 14
        return Int(band) % 2 == 1
    }
}
