import CoreGraphics
import Foundation

/// The picture's camera: the point of the drawing in the middle of the view, and points of screen per unit of drawing.
struct LivingCamera: Sendable, Equatable {
    var x, y, k: Double
}

/// What one `life` line remembers from frame to frame.
struct LivingLifeState: Sendable, Equatable {
    var level = 1.0
    var clock = 0.0
    /// A stream's own count, moving to the step's.
    var count = 0.0
}

/// One small moving thing to draw now, in the drawing's units.
struct LivingSprite: Sendable, Equatable {
    let bit: String
    let at: CGPoint
    var size = 1.0
    var alpha = 1.0
    var turn = 0.0
}

/// The maths of a living scene, ported from the web player (`player.js`). Pure.
enum LivingMotion {
    static let tau = Double.pi * 2

    static func soft(_ a: Double) -> Double {
        let v = min(1, max(0, a))
        return v * v * (3 - 2 * v)
    }

    static func mix(_ a: Double, _ b: Double, _ k: Double) -> Double { a + (b - a) * k }
    static func frac(_ a: Double) -> Double { a - a.rounded(.down) }

    /// A smooth way through the points: each run of four is a curve of its own (3n + 1 points).
    static func along(_ p: [CGPoint], _ t: Double) -> CGPoint {
        let n = (p.count - 1) / 3
        guard n > 0 else { return p.first ?? .zero }
        let i = max(0, min(n - 1, Int((t * Double(n)).rounded(.down))))
        let u = t * Double(n) - Double(i), v = 1 - u
        let a = p[i * 3], b = p[i * 3 + 1], c = p[i * 3 + 2], d = p[i * 3 + 3]
        let wa = v * v * v, wb = 3 * v * v * u, wc = 3 * v * u * u, wd = u * u * u
        let x: Double = wa * Double(a.x) + wb * Double(b.x) + wc * Double(c.x) + wd * Double(d.x)
        let y: Double = wa * Double(a.y) + wb * Double(b.y) + wc * Double(c.y) + wd * Double(d.y)
        return CGPoint(x: x, y: y)
    }

    // MARK: Camera

    /// The camera that shows `eye` in a view of this size; `whole` shows the whole drawing.
    static func frame(_ eye: LivingEye, whole: Bool, view: CGSize, scene: CGSize) -> LivingCamera {
        let w = Double(view.width), h = Double(view.height)
        let k = whole
            ? min(w / (Double(scene.width) * 1.02), h / (Double(scene.height) * 1.02))
            : min(w / max(1, eye.w), h / (max(1, eye.w) * 0.86))
        return LivingCamera(x: eye.x, y: eye.y, k: max(0.0001, k))
    }

    /// The camera of a story step at `t` seconds: from the first eye to the second.
    static func storyCamera(_ step: LivingScene.Step, t: Double, view: CGSize, scene: CGSize) -> LivingCamera {
        let k = soft(t / max(0.001, step.secs))
        let a = step.eye[0], b = step.eye[1]
        let eye = LivingEye(x: mix(a.x, b.x, k), y: mix(a.y, b.y, k), w: mix(a.w, b.w, k))
        return frame(eye, whole: step.look == nil, view: view, scene: scene)
    }

    /// One frame nearer the target; the zoom moves evenly (in its logarithm).
    static func follow(_ camera: LivingCamera, to target: LivingCamera, dt: Double, rate: Double) -> LivingCamera {
        let r = 1 - exp(-dt * rate)
        return LivingCamera(x: mix(camera.x, target.x, r), y: mix(camera.y, target.y, r),
                            k: exp(mix(log(camera.k), log(target.k), r)))
    }

    // MARK: Colour

    private static func inside(_ boxes: [LivingBox]?, _ p: CGPoint) -> Double {
        guard let boxes, !boxes.isEmpty else { return 1 }
        let px = Double(p.x), py = Double(p.y)
        return boxes.reduce(0) { most, q in
            let r = min(q.rx, q.ry, 14)
            let dx = max(abs(px - q.x) - q.rx + r, 0), dy = max(abs(py - q.y) - q.ry + r, 0)
            return max(most, soft((r + 5 - (dx * dx + dy * dy).squareRoot()) / 7))
        }
    }

    /// How much colour a point of the drawing keeps (the same rule as the shader): 1 in the lit places, 0.07 outside.
    static func lit(_ p: CGPoint, from: [LivingBox]?, to: [LivingBox]?, mixed: Double) -> Double {
        mix(0.07, 1, mix(inside(from, p), inside(to, p), soft(mixed)))
    }

    // MARK: Life

    /// Everything is lively while the story looks at the whole; a lit part only in its own steps.
    static func liveliness(_ life: LivingLife, step: String, all: Bool) -> Double {
        if case .area(let l) = life { return l.on.contains(step) ? 1 : 0 }
        return all || life.on.contains(step) ? 1 : life.rest
    }

    /// One frame of one line's level and clock. `all`: the story is not looking at one place.
    static func advance(_ state: inout LivingLifeState, _ life: LivingLife, step: String, all: Bool, dt: Double) {
        let want = liveliness(life, step: step, all: all)
        state.level = mix(state.level, want, 1 - exp(-dt * 4))
        state.clock += dt * state.level
        if case .stream(let l) = life {
            let target = streamTarget(l, step: step, all: all)
            let speed = Double(l.n) / max(0.001, l.secs?[step] ?? 1.2)
            state.count += max(-speed * dt, min(speed * dt, target - state.count))
        }
    }

    /// The line as if it had already settled in this step: no movement (Reduce Motion).
    static func settle(_ state: inout LivingLifeState, _ life: LivingLife, step: String, all: Bool) {
        state.level = liveliness(life, step: step, all: all)
        if case .stream(let l) = life { state.count = streamTarget(l, step: step, all: all) }
    }

    static func streamTarget(_ l: LivingLife.Stream, step: String, all: Bool) -> Double {
        all ? Double(l.n) : (l.count?[step] ?? Double(l.n))
    }

    /// Whether a line with `show` stands now: in the story only in its steps; while exploring only when it ends with "free".
    static func shown(_ show: [String]?, step: String, story: Bool) -> Bool {
        guard let show else { return true }
        return story ? show.contains(step) : show.last == "free"
    }

    /// 0 → 1 while the bit comes to its place.
    static func arrival(_ l: LivingLife.Arrive, step: String, story: Bool, t: Double) -> Double {
        story && step == l.step ? soft((t - l.after) / max(0.001, l.secs)) : 1
    }

    /// 0…1: how hard the drawing squeezes now.
    static func beat(_ l: LivingLife.Squeeze, clock: Double) -> Double {
        let wave = 0.5 - 0.5 * cos(tau * (clock / max(0.001, l.every) + (l.phase ?? 0)))
        return pow(max(0, wave), l.sharp ?? 1)
    }

    static func path(_ l: LivingLife.Path, _ state: LivingLifeState) -> [LivingSprite] {
        let ends = l.ends ?? [0.14, 0.14]
        let a = ends.first ?? 0.14, b = ends.count > 1 ? ends[1] : 0.14
        return (0..<max(0, l.n)).map { i in
            let q = frac(Double(i) / Double(l.n) + (l.shift ?? 0) + state.clock * l.speed)
            let k = l.ease?.on == true ? soft(q) : q
            let dip = 1 - (l.dip ?? 0) * soft((q - 0.22) / 0.12) * soft((0.72 - q) / 0.12)
            return LivingSprite(bit: l.bit, at: along(l.pts, k), size: (l.size ?? 1) * dip,
                                alpha: soft(q / a) * soft((1 - q) / b) * min(1, state.level * 1.4), turn: q * 1.6)
        }
    }

    /// The crowd of a stream, far ones first.
    static func stream(_ l: LivingLife.Stream, _ state: LivingLifeState, step: String, story: Bool) -> [LivingSprite] {
        let n = l.mid.count - 1
        guard n > 0, l.n > 0 else { return [] }
        let speeds = [0.085, 0.1, 0.14], lanes = [-0.62, 0.6, -0.05], sizes = [0.66, 0.78, 0.95], alphas = [0.86, 0.94, 1.0]
        let order = (0..<l.n).sorted { ($0 % 3, $0) < ($1 % 3, $1) }
        return order.map { i in
            let near = i % 3, seed = Double(i)
            let g = frac(frac(seed * 0.618) + state.clock * speeds[near])
            let j = min(n - 1, Int((g * Double(n)).rounded(.down)))
            let u = g * Double(n) - Double(j)
            let a = l.mid[j], b = l.mid[j + 1]
            let mx = mix(Double(a.x), Double(b.x), u), my = mix(Double(a.y), Double(b.y), u)
            let inside = i % 7 == 2
            let hidden = inside && story && (l.hide?["I"]?.contains(step) ?? false)
            let across = lanes[near] + (frac(seed * 0.377 + 0.2) - 0.5) * 0.5 + 0.1 * sin(state.clock * 1.2 + seed)
            return LivingSprite(bit: inside ? (l.extra ?? "I") : (l.main ?? "G"), at: CGPoint(x: mx, y: my + l.half * across),
                                size: sizes[near] * (l.size ?? 1), alpha: (hidden ? 0 : soft(state.count - seed)) * alphas[near],
                                turn: 0.35 * sin(state.clock * 0.9 + seed))
        }
    }

    /// The bits of one line. Lines that are drawn (curve) or bent (squeeze) have none.
    static func sprites(_ life: LivingLife, _ state: LivingLifeState, step: String, story: Bool, t: Double) -> [LivingSprite] {
        switch life {
        case .path(let l):
            return path(l, state)
        case .stream(let l):
            return stream(l, state, step: step, story: story)
        case .spin(let l):
            return [LivingSprite(bit: l.bit, at: l.at, size: l.size ?? 1, turn: state.clock * l.speed * tau + (l.from ?? 0))]
        case .hover(let l):
            guard shown(l.show, step: step, story: story) else { return [] }
            return l.at.enumerated().map { i, p in
                let n = Double(i)
                let x: Double = Double(p.x) + 1.5 * sin(state.clock + n)
                let y: Double = Double(p.y) + 2.2 * sin(state.clock * 2 + n * 1.7)
                return LivingSprite(bit: l.bit, at: CGPoint(x: x, y: y),
                                    size: l.size ?? 1, turn: 0.2 * sin(state.clock + n))
            }
        case .arrive(let l):
            guard shown(l.show, step: step, story: story) else { return [] }
            let k = arrival(l, step: step, story: story, t: t)
            let x: Double = Double(l.at.x) + Double(l.by.x) * (1 - k)
            let y: Double = Double(l.at.y) + Double(l.by.y) * (1 - k)
            return [LivingSprite(bit: l.bit, at: CGPoint(x: x, y: y),
                                 size: l.size ?? 1, alpha: min(1, k * 2.2), turn: (l.turn ?? 0) + (l.roll ?? 0) * (1 - k))]
        case .squeeze, .line, .area:
            return []
        }
    }
}
