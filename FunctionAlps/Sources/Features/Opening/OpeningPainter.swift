import SwiftUI

/// All that one moment of the opening is drawn from.
struct OpeningPicture {
    let script: OpeningScript
    let since: Double
    let clock: Double
    /// Seconds since Home is being uncovered, nil before.
    let landed: Double?
    let centre: OpeningOrb
    let landing: OpeningDots.Landing?
}

enum OpeningPainter {
    static func paint(_ picture: OpeningPicture, in context: inout GraphicsContext, size: CGSize) {
        ground(picture, in: &context, size: size)
        orb(picture, in: &context, size: size)
    }

    /// The green, which opens around the orb and shows Home's own ground behind it.
    private static func ground(_ picture: OpeningPicture, in context: inout GraphicsContext, size: CGSize) {
        guard picture.script.style != .crossing else { return }
        let u: Double = picture.landed.map { picture.script.uncover.part($0) } ?? 0
        guard u < 1 else { return }
        let all = Path(CGRect(origin: .zero, size: size))
        let reach: Double = Double(size.height) * 0.78, spread: Double = FineMath.smooth(FineMath.clamp(picture.since / 0.8))
        let opens = picture.script.style == .light
        let edge: Double = 420, radius: Double = opens ? 1.3 * (reach + edge) * OpeningDots.travel(u) + 60 * FineMath.clamp(u * 6) : 0
        let stops: [Gradient.Stop] = (0...16).map { i in
            let r: Double = Double(i) / 16 * reach
            // The glow comes up out of the flat green the system showed.
            let t: Double = FineMath.clamp(r / (reach * 0.62)), deep: SignalRGB = OpeningGround.flat.mixed(with: OpeningGround.rim, FineMath.clamp((r / reach - 0.62) / 0.38))
            let lit: SignalRGB = OpeningGround.flat.mixed(with: r < reach * 0.62 ? OpeningGround.glow.mixed(with: OpeningGround.flat, t) : deep, spread)
            let cover: Double = opens ? (u > 0 ? FineMath.smooth(FineMath.clamp((r - radius + edge) / edge)) : 1) : 1 - FineMath.smooth(u)
            return Gradient.Stop(color: Color(lit).opacity(cover), location: CGFloat(Double(i) / 16))
        }
        let middle = CGPoint(x: size.width * OpeningGround.middle.x, y: size.height * OpeningGround.middle.y)
        context.fill(all, with: .radialGradient(Gradient(stops: stops), center: middle, startRadius: 0, endRadius: CGFloat(reach)))
    }

    private static func orb(_ picture: OpeningPicture, in context: inout GraphicsContext, size: CGSize) {
        // Reduce Motion: one still orb that goes with the ground.
        let still = picture.script.style == .fade
        let share: Double = still ? 1 - (picture.landed.map { picture.script.uncover.part($0) } ?? 0) : 1
        let marks = OpeningDots.marks(since: still ? 1 : picture.since, clock: still ? 0 : picture.clock, gather: picture.script.gather, centre: picture.centre,
                                      landing: still ? nil : picture.landing, size: size)
        self.marks(marks, share: share, in: &context)
    }

    static func marks(_ marks: [OpeningMark], share: Double, in context: inout GraphicsContext) {
        for mark in marks {
            guard mark.soft else {
                dot(mark.x, mark.y, mark.radius, mark.tone, mark.alpha * share, in: &context)
                continue
            }
            for ring in 1...4 { dot(mark.x, mark.y, mark.radius * (0.55 + 0.22 * Double(ring)), mark.tone, mark.alpha * 0.27 * share, in: &context) }
        }
    }

    private static func dot(_ x: Double, _ y: Double, _ radius: Double, _ tone: SignalRGB, _ alpha: Double, in context: inout GraphicsContext) {
        guard alpha > 0.015, radius > 0 else { return }
        context.fill(Path(ellipseIn: box(x, y, radius)), with: .color(Color(tone).opacity(min(1, alpha))))
    }

    private static func box(_ x: Double, _ y: Double, _ radius: Double) -> CGRect { CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2) }
}
