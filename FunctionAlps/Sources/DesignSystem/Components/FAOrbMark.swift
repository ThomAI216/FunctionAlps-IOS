import SwiftUI

/// The FunctionAlps orb — the brand mark since the 2026-12 rebrand (it replaced the mountain). A sphere of dots
/// with a ribbon that keeps flowing: the same maths as the website's `WaveLogo` (WEBSITE
/// `src/components/brand/WaveLogo.tsx`, the landing page's "FunctionAlps wave"), so every surface draws one orb.
/// Pure and deterministic: `FAOrbMath.wave(t:detail:)` gives the dots for one moment, back to front.
enum FAOrbMath {
    /// `small` is for an orb under a finger's width: few, larger dots.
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
        case .small: (5, 26, 3.4)
        case .medium: (7, 44, 1.75)
        case .master: (11, 80, 1)
        }
    }

    static func wave(t: Double, detail: Detail = .medium) -> [Dot] {
        let (laneCount, segs, rMul) = lanes(detail)
        var dots: [Dot] = []
        dots.reserveCapacity(laneCount * segs)
        let mid = Double(laneCount - 1) / 2
        for j in 0..<laneCount {
            let f = Double(j) / Double(laneCount - 1)
            let a0 = f * 10
            let e0 = (f - 0.5) * span + shift
            let u = abs(Double(j) - mid) / mid
            for y in 0..<segs {
                let b = Double(y) / Double(segs) * 6.2832
                let cb = cos(b), sb = sin(b)
                let et = e0 + (0.16 * sin(b * 3 - t * 1.7 + a0 * 0.22) + 0.07 * sin(b * 5 + t * 1.1)) * wob
                var px = cb, py = cl * sb - sl * et, pz = sl * sb + cl * et
                let len = (px * px + py * py + pz * pz).squareRoot()
                px /= len; py /= len; pz /= len
                let g = py * cc - pz * sc
                let z = py * sc + pz * cc
                let d = (z + 1) / 2
                dots.append(Dot(
                    x: px * radius,
                    y: -g * radius,
                    z: z,
                    r: max(0.3, (0.935 + 1.445 * d) * (1 - 0.25 * u) * ys) * rMul,
                    w: 0.52 - 0.44 * d + 0.18 * u,
                    a: 0.4 + 0.6 * d
                ))
            }
        }
        return dots.sorted { $0.z < $1.z }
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
    }

    var size: CGFloat
    var tone: Tone = .brand
    var animated: Bool = true
    var detail: FAOrbMath.Detail = .medium

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// One clock for every orb on screen, so two orbs never drift apart.
    private static let epoch = Date(timeIntervalSinceReferenceDate: 0)

    var body: some View {
        let moving = animated && !reduceMotion
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !moving)) { context in
            let t = moving
                ? FAOrbMath.t0 + context.date.timeIntervalSince(Self.epoch).truncatingRemainder(dividingBy: 10_000) * FAOrbMath.speed
                : FAOrbMath.t0
            Canvas { ctx, canvasSize in
                draw(in: &ctx, size: canvasSize, t: t)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func draw(in ctx: inout GraphicsContext, size canvas: CGSize, t: Double) {
        let side = min(canvas.width, canvas.height)
        let k = side / FAOrbMath.box
        let cx = canvas.width / 2, cy = canvas.height / 2
        for p in FAOrbMath.wave(t: t, detail: detail) {
            let r = p.r * k
            let rect = CGRect(x: cx + p.x * k - r, y: cy + p.y * k - r, width: r * 2, height: r * 2)
            let shade: Color
            switch tone {
            case .brand:
                let ww = min(1, max(0, p.w * 0.8))
                let tint = FAOrbMath.tint
                shade = Color(
                    red: (tint.r + (255 - tint.r) * ww) / 255,
                    green: (tint.g + (255 - tint.g) * ww) / 255,
                    blue: (tint.b + (255 - tint.b) * ww) / 255,
                    opacity: p.a
                )
            case .color(let c):
                shade = c.opacity(p.a * (1 - 0.75 * min(1, max(0, p.w))))
            }
            ctx.fill(Path(ellipseIn: rect), with: .color(shade))
        }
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
