import SwiftUI

/// Draws what moves over a scene's drawing: the bits, the flowing crowds, the lines that draw themselves, the arcs of a
/// squeeze and the places to tap. Ported from the web player's `paint`.
struct LivingPainter {
    let play: LivingPlayback
    let picture: LivingPicture
    /// The soft edges of the drawing: top and bottom, and the left beside the words.
    let edges: (top: Double, bottom: Double, left: Double)
    let dots: Bool

    static let teal = Color(hex: 0x116E76)

    func paint(_ context: inout GraphicsContext, size: CGSize) {
        var resolved: [String: GraphicsContext.ResolvedImage] = [:]
        for (name, bit) in picture.bits { resolved[name] = context.resolve(Image(decorative: bit.image, scale: 1)) }
        let k = play.cameraNow.k
        let step = play.step
        for (life, state) in zip(play.scene.life, play.states) {
            let sprites = LivingMotion.sprites(life, state, step: step.id, story: play.story, t: play.shownTime)
            switch life {
            case .stream(let l):
                var vessel = context
                vessel.clip(to: trace(l.clip, closed: true))
                for sprite in sprites { put(sprite, in: vessel, images: resolved, size: size) }
            case .line(let l):
                line(l, in: context)
            case .squeeze(let l):
                arcs(l, state, in: context, k: k)
            case .area(let l):
                area(l, state, in: context, k: k)
            default:
                for sprite in sprites { put(sprite, in: context, images: resolved, size: size) }
            }
        }
        if dots, !play.story, play.focus == nil { places(in: context, size: size) }
    }

    private func put(_ sprite: LivingSprite, in context: GraphicsContext, images: [String: GraphicsContext.ResolvedImage], size: CGSize) {
        guard let bit = picture.bits[sprite.bit], let image = images[sprite.bit] else { return }
        let alpha = sprite.alpha * play.lit(sprite.at) * veil(sprite.at)
        guard alpha >= 0.01 else { return }
        let at = play.screen(sprite.at)
        guard at.x > -60, at.y > -60, at.x < size.width + 60, at.y < size.height + 60 else { return }
        let k = play.cameraNow.k * sprite.size / picture.bitScale
        var c = context
        c.opacity = min(1, alpha)
        c.translateBy(x: at.x, y: at.y)
        c.rotate(by: .radians(sprite.turn))
        c.draw(image, in: CGRect(x: -bit.cx * k, y: -bit.cy * k, width: bit.width * k, height: bit.height * k))
    }

    private func area(_ l: LivingLife.Area, _ state: LivingLifeState, in context: GraphicsContext, k: Double) {
        guard state.level > 0.01, let tint = picture.tints[l.src] else { return }
        let corner = play.screen(CGPoint(x: Double(l.at.x) - l.w / 2, y: Double(l.at.y) - l.h / 2))
        var c = context
        c.opacity = min(1, state.level * (0.9 + 0.1 * sin(state.clock * 1.7)) * play.lit(l.at) * veil(l.at))
        c.draw(Image(decorative: tint, scale: 1), in: CGRect(x: corner.x, y: corner.y, width: l.w * k, height: l.h * k))
    }

    /// Bits fade out where the drawing does.
    private func veil(_ p: CGPoint) -> Double {
        let at = play.screen(p)
        let x = Double(at.x), y = Double(at.y)
        return LivingMotion.soft((x - edges.left) / 70) * LivingMotion.soft((y - edges.top) / 50)
            * (1 - LivingMotion.soft((y - edges.bottom + 60) / 60))
    }

    private func trace(_ points: [CGPoint], closed: Bool = false) -> Path {
        var path = Path()
        path.addLines(points.map { play.screen($0) })
        if closed { path.closeSubpath() }
        return path
    }

    private func dot(_ context: GraphicsContext, at p: CGPoint, radius: Double, color: Color, alpha: Double) {
        var c = context
        c.opacity = alpha
        c.fill(Path(ellipseIn: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)), with: .color(color))
    }

    private func line(_ l: LivingLife.Line, in context: GraphicsContext) {
        guard play.story, play.step.id == l.step, l.pts.count > 1 else { return }
        let k = play.cameraNow.k
        let grown = LivingMotion.soft((play.shownTime - l.after) / max(0.001, l.secs))
        guard grown > 0 else { return }
        let fade = LivingMotion.soft((play.step.secs - play.shownTime) / 0.4)
        let n = min(l.pts.count - 1, max(1, Int((Double(l.pts.count - 1) * grown).rounded())))
        let color = Color(hex: LivingComposer.hex(l.col))
        var c = context
        c.opacity = fade
        let width = l.width * k
        let style = StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round,
                                dash: l.dash?.on == true ? [width * 3.4, width * 2.6] : [])
        c.stroke(trace(Array(l.pts[0...n])), with: .color(color), style: style)
        let end = play.screen(l.pts[n])
        dot(context, at: end, radius: 11 * k, color: color, alpha: fade * 0.18)
        dot(context, at: end, radius: 6.2 * k, color: .white, alpha: fade)
        dot(context, at: end, radius: 4.6 * k, color: color, alpha: fade)
        if let label = l.label, let lat = l.lat {
            c.opacity = fade * LivingMotion.soft(grown * 3)
            let words = Text(label.string).font(.custom(FATypography.sansSemiboldFace, fixedSize: 13.5 * k)).foregroundStyle(color)
            c.draw(words, at: play.screen(lat), anchor: .trailing)
        }
    }

    private func arcs(_ l: LivingLife.Squeeze, _ state: LivingLifeState, in context: GraphicsContext, k: Double) {
        guard let centre = l.arcs, state.level > 0.1 else { return }
        let beat = LivingMotion.beat(l, clock: state.clock)
        let lean = l.lean ?? 0
        let n = sin(lean), m = cos(lean)
        for side in [-1.0, 1.0] {
            for ring in [0.0, 1.0] {
                let radius = 31 + 7 * ring + 7 * beat
                let points: [CGPoint] = (0..<16).map { i in
                    let q = -0.42 + 0.84 * Double(i) / 15
                    let x: Double = side * radius * cos(q), y: Double = radius * 1.5 * sin(q)
                    let px: Double = Double(centre.x) + x * m - y * n
                    let py: Double = Double(centre.y) + x * n + y * m
                    return CGPoint(x: px, y: py)
                }
                var c = context
                c.opacity = min(1, max(0, beat * state.level * (1 - 0.45 * ring) * play.lit(l.at) * veil(l.at)))
                c.stroke(trace(points), with: .color(Self.teal), style: StrokeStyle(lineWidth: 2 * k, lineCap: .round))
            }
        }
    }

    /// The places to tap, breathing while exploring.
    private func places(in context: GraphicsContext, size: CGSize) {
        for spot in play.scene.spots {
            let p = play.screen(CGPoint(x: spot.at.x, y: spot.at.y))
            guard p.x >= 0, p.y >= 0, p.x <= size.width, p.y <= size.height else { continue }
            let a = play.still ? 0.5 : 0.5 + 0.5 * sin(play.time / 0.6 + spot.at.x)
            dot(context, at: p, radius: 11 + 3 * a, color: Self.teal, alpha: 0.16 + 0.14 * a)
            dot(context, at: p, radius: 6.5, color: .white, alpha: 1)
            dot(context, at: p, radius: 4.5, color: Self.teal, alpha: 1)
        }
    }
}
