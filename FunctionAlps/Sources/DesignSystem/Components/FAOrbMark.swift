import SwiftUI

/// The FunctionAlps orb — the brand mark since the 2026-12 rebrand (it replaced the mountain). A sphere of dots
/// with a ribbon that keeps flowing: the same maths as the website's `WaveLogo` (WEBSITE
/// `src/components/brand/WaveLogo.tsx`, the landing page's "FunctionAlps wave"), so every surface draws one orb.
/// Pure and deterministic: `FAOrbMath.wave(t:detail:)` gives the dots for one moment, back to front.
enum FAOrbMath {
    /// `small`: few strands of large dots, for an orb the size of a button.
    enum Detail: Sendable { case small, medium, master }

    struct Dot: Equatable, Sendable {
        var x: Double, y: Double, z: Double
        /// Radius, in box units (the box is `box` wide).
        var r: Double
        /// How far the dot fades toward white (the tint's lightening), 0…1-ish.
        var w: Double
        /// Opacity: back dots dim, front dots full.
        var a: Double
    }

    static let radius = 273.0
    static let box = 570.0
    /// The frame the website's logo starts from; a still orb shows this moment.
    static let t0 = (5 * ((2 * Double.pi) / 1.7)) / 12
    /// Seconds → wave time, as on the website.
    static let speed = 0.45
    /// The deepest dot colour of the brand tone (rgb 52, 112, 74).
    static let tint: (r: Double, g: Double, b: Double) = (52, 112, 74)

    private static let ys = pow(700.0 / 300.0, 0.6)
    private static let shift = 0.2, span = 0.75, wob = 1.25
    private static let sl = sin(0.55), cl = cos(0.55), sc = sin(0.3), cc = cos(0.3)

    static func lanes(_ d: Detail) -> (lanes: Int, segments: Int, rMul: Double) {
        switch d {
        case .small: (4, 30, 3.6)
        case .medium: (7, 44, 1.75)
        case .master: (11, 80, 1)
        }
    }

    /// The orb at this moment, back to front.
    static func wave(t: Double, detail: Detail = .medium) -> [Dot] {
        ribbon(t: t, detail: detail).sorted { $0.z < $1.z }
    }

    /// Seconds on the clock → the moment of the wave. One clock for every orb on screen, so two orbs never drift apart.
    static func moment(_ seconds: Double) -> Double {
        t0 + seconds.truncatingRemainder(dividingBy: 10_000) * speed
    }

    /// The same dots in a fixed order, strand by strand, so each one can be followed from a moment to the next (`OrbiGlobe`).
    static func ribbon(t: Double, detail: Detail = .medium) -> [Dot] {
        let (laneCount, segs, _) = lanes(detail)
        var dots: [Dot] = []
        dots.reserveCapacity(laneCount * segs)
        for j in 0..<laneCount {
            for y in 0..<segs { dots.append(dot(lane: j, segment: y, t: t, detail: detail)) }
        }
        return dots
    }

    /// One dot of the ribbon as it is seen. `shift`: how far along its strand it stands from its place, in places.
    static func dot(lane j: Int, segment y: Int, t: Double, detail: Detail = .medium, shift: Double = 0) -> Dot {
        let (laneCount, segs, rMul) = lanes(detail)
        let mid = Double(laneCount - 1) / 2
        let u: Double = abs(Double(j) - mid) / mid
        let p = point(lane: j, of: laneCount, segment: y, of: segs, t: t, shift: shift)
        let g: Double = p.y * cc - p.z * sc
        let z: Double = p.y * sc + p.z * cc
        let d: Double = (z + 1) / 2
        return Dot(
            x: p.x * radius,
            y: -g * radius,
            z: z,
            r: max(0.3, (0.935 + 1.445 * d) * (1 - 0.25 * u) * ys) * rMul,
            w: 0.52 - 0.44 * d + 0.18 * u,
            a: 0.4 + 0.6 * d
        )
    }

    /// One dot of the ribbon on the unit sphere, before the camera's tilt. `flowing` 0 = the ribbon lying flat.
    static func point(lane j: Int, of laneCount: Int, segment y: Int, of segs: Int, t: Double, flowing: Double = 1, shift: Double = 0) -> SIMD3<Double> {
        let f: Double = Double(j) / Double(laneCount - 1)
        let a0: Double = f * 10
        let e0: Double = (f - 0.5) * span + shift
        let b: Double = (Double(y) + shift) / Double(segs) * 6.2832
        let cb: Double = cos(b), sb: Double = sin(b)
        let long: Double = 0.16 * sin(b * 3 - t * 1.7 + a0 * 0.22)
        let short: Double = 0.07 * sin(b * 5 + t * 1.1)
        let et: Double = e0 + (long + short) * wob * flowing
        let px: Double = cb
        let py: Double = cl * sb - sl * et
        let pz: Double = sl * sb + cl * et
        let len: Double = (px * px + py * py + pz * pz).squareRoot()
        return SIMD3<Double>(px / len, py / len, pz / len)
    }
}

/// The orb as a view. `animated` orbs flow like the website's logo (paused when Reduce Motion is on);
/// a still orb draws the website's opening frame. Decorative: hidden from VoiceOver.
struct FAOrbMark: View {
    enum Tone {
        /// The brand green, each dot lightened toward white with depth — the colour logo.
        case brand
        /// One colour; dots keep their depth opacity (replaces the old one-colour mountain glyph).
        case color(Color)
        static var white: Tone { .color(.white) }

        /// The colour of a dot faded `w` toward white, at opacity `a`.
        func shade(w: Double, a: Double) -> Color {
            switch self {
            case .brand:
                let ww: Double = min(1, max(0, w * 0.8))
                let tint = FAOrbMath.tint
                return Color(
                    red: (tint.r + (255 - tint.r) * ww) / 255,
                    green: (tint.g + (255 - tint.g) * ww) / 255,
                    blue: (tint.b + (255 - tint.b) * ww) / 255,
                    opacity: a
                )
            case .color(let c):
                return c.opacity(a * (1 - 0.75 * min(1, max(0, w))))
            }
        }

        /// Draws the dots as they come, so give them back to front. `scale`: points per box unit.
        func paint(_ dots: [FAOrbMath.Dot], in ctx: inout GraphicsContext, centre: CGPoint, scale: Double) {
            let cx = Double(centre.x), cy = Double(centre.y)
            for p in dots {
                let r: Double = p.r * scale
                let rect = CGRect(x: cx + p.x * scale - r, y: cy + p.y * scale - r, width: r * 2, height: r * 2)
                ctx.fill(Path(ellipseIn: rect), with: .color(shade(w: p.w, a: p.a)))
            }
        }
    }

    var size: CGFloat
    var tone: Tone = .brand
    var animated: Bool = true
    var detail: FAOrbMath.Detail = .medium

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let moving = animated && !reduceMotion
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !moving)) { context in
            let t = moving ? FAOrbMath.moment(context.date.timeIntervalSinceReferenceDate) : FAOrbMath.t0
            Canvas { ctx, canvasSize in
                draw(in: &ctx, size: canvasSize, t: t)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func draw(in ctx: inout GraphicsContext, size canvas: CGSize, t: Double) {
        let side = Double(min(canvas.width, canvas.height))
        let centre = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
        tone.paint(FAOrbMath.wave(t: t, detail: detail), in: &ctx, centre: centre, scale: side / FAOrbMath.box)
    }
}

#Preview {
    VStack(spacing: 24) {
        FAOrbMark(size: 120)
        FAOrbMark(size: 60, tone: .color(FAColor.forestSoft))
        FAOrbMark(size: 16, tone: .color(FAColor.inkSecondary), animated: false)
    }
    .padding()
    .background(FAColor.cream)
}
