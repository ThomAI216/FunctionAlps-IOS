import SwiftUI

/// What the globe's canvas draws at one moment.
enum OrbiGlobePicture {
    /// The wave and nothing else: the very globe `FAOrbMark` draws, back to front.
    case wave([FAOrbMath.Dot])
    case points(OrbiGlobeFrame)

    static func still(_ mode: OrbiGlobeMode, points: OrbiGlobePoints = .full) -> OrbiGlobePicture {
        mode == .wave ? .wave(FAOrbMath.wave(t: FAOrbMath.t0, detail: points.detail)) : .points(OrbiGlobeMath.still(mode, points: points))
    }
}

/// Draws the globe. Points of nearly the same shade share one path: some thirty fills in place of six hundred.
enum OrbiGlobePainter {
    /// The canvas is larger than the globe's own frame, so points that go a little further out are not cut.
    static let room: Double = 1.4
    private static let whites = 10
    private static let lights = 24

    static func paint(_ picture: OrbiGlobePicture, tone: FAOrbMark.Tone, in ctx: inout GraphicsContext, size: CGSize) {
        let side: Double = Double(min(size.width, size.height)) / room
        let scale: Double = side / FAOrbMath.box
        let centre = CGPoint(x: size.width / 2, y: size.height / 2)
        switch picture {
        case .wave(let dots):
            tone.paint(dots, in: &ctx, centre: centre, scale: scale)
        case .points(let frame):
            threads(frame, tone: tone, in: &ctx, centre: centre, scale: scale)
            dots(frame.dots, tone: tone, in: &ctx, centre: centre, scale: scale)
        }
    }

    private static func dots(_ dots: [FAOrbMath.Dot], tone: FAOrbMark.Tone, in ctx: inout GraphicsContext, centre: CGPoint, scale: Double) {
        let cx = Double(centre.x), cy = Double(centre.y)
        var paths = [Path](repeating: Path(), count: (whites + 1) * (lights + 1))
        for p in dots {
            let light = Int((FineMath.clamp(p.a) * Double(lights)).rounded())
            guard light > 0 else { continue }
            let white = Int((FineMath.clamp(p.w) * Double(whites)).rounded())
            let r: Double = p.r * scale
            let rect = CGRect(x: cx + p.x * scale - r, y: cy + p.y * scale - r, width: r * 2, height: r * 2)
            paths[white * (lights + 1) + light].addEllipse(in: rect)
        }
        // The whiter a point, the further back it is.
        for white in stride(from: whites, through: 0, by: -1) {
            for light in 1...lights {
                let path = paths[white * (lights + 1) + light]
                guard !path.isEmpty else { continue }
                let shade = tone.shade(w: Double(white) / Double(whites), a: Double(light) / Double(lights))
                ctx.fill(path, with: .color(shade))
            }
        }
    }

    private static func threads(_ frame: OrbiGlobeFrame, tone: FAOrbMark.Tone, in ctx: inout GraphicsContext, centre: CGPoint, scale: Double) {
        // Only the full globe has threads.
        guard frame.threads > 0.01, frame.dots.count == OrbiGlobeModel.lattice.count else { return }
        let cx = Double(centre.x), cy = Double(centre.y)
        var paths = [Path](repeating: Path(), count: lights + 1)
        for thread in OrbiGlobeModel.threads {
            let a = frame.dots[thread.from]
            let b = frame.dots[thread.to]
            let light = Int((OrbiGlobeMath.thread(a, b, strength: frame.threads) * Double(lights)).rounded())
            guard light > 0 else { continue }
            paths[light].move(to: CGPoint(x: cx + a.x * scale, y: cy + a.y * scale))
            paths[light].addLine(to: CGPoint(x: cx + b.x * scale, y: cy + b.y * scale))
        }
        let width: CGFloat = scale > 0.3 ? 1 : 0.7
        for light in 1...lights where !paths[light].isEmpty {
            ctx.stroke(paths[light], with: .color(tone.shade(w: 0, a: Double(light) / Double(lights))), lineWidth: width)
        }
    }
}
