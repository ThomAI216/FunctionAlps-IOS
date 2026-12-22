import SwiftUI

/// The small dotted spheres on the check-in's sliders: the brand orb on a single answer, a moon and a sun at the two ends of the night.
/// They are kept light on purpose (few dots, 15 frames a second, and still while off screen, in the background or with Reduce Motion).
struct SliderOrb: View {
    enum Look { case brand, moon, sun }

    var look: Look = .brand
    /// The brand orb's dots and the soft ball they sit on.
    var dots: Color = .white
    var ball: Color = Color.black.opacity(0.3)
    var size: CGFloat = 36

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: reduceMotion || !onScreen || scenePhase != .active)) { timeline in
            let time: Double = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
            Canvas { context, canvas in
                switch look {
                case .brand: brand(&context, canvas, time)
                case .moon: moon(&context, canvas, time)
                case .sun: sun(&context, canvas, time)
                }
            }
        }
        .frame(width: size, height: size)
        .modifier(OnScreenModifier(visible: $onScreen))
        .onDisappear { onScreen = false }
        .accessibilityHidden(true)
    }

    private func brand(_ context: inout GraphicsContext, _ canvas: CGSize, _ time: Double) {
        let half: Double = Double(canvas.width) / 2
        disc(&context, half, half, from: ball.opacity(0.75), to: ball)
        let scale: Double = Double(canvas.width) / FAOrbMath.box * 0.94
        for dot in FAOrbMath.wave(t: FAOrbMath.t0 + time * 0.8, detail: .small) {
            let shade = dots.opacity(dot.a * (1 - 0.5 * min(1, max(0, dot.w))))
            context.fill(circle(half + dot.x * scale, half + dot.y * scale, dot.r * scale), with: .color(shade))
        }
    }

    private func moon(_ context: inout GraphicsContext, _ canvas: CGSize, _ time: Double) {
        let half: Double = Double(canvas.width) / 2
        disc(&context, half, half, from: Color(hex: 0x4A43A8), to: Color(hex: 0x17134A))
        for dot in SkyOrbMath.sphere(count: 170, turn: time * 0.22) {
            let light = SkyOrbMath.crescent(x: dot.x, y: dot.y)
            let shade = Color(hex: 0xF3EFFF).opacity(0.13 + 0.87 * light)
            context.fill(circle(half + dot.x * half * 0.9, half + dot.y * half * 0.9, 0.55 + 0.5 * light), with: .color(shade))
        }
    }

    private func sun(_ context: inout GraphicsContext, _ canvas: CGSize, _ time: Double) {
        let half: Double = Double(canvas.width) / 2
        let core: Double = half * 0.68
        for ray in 0..<12 {
            let angle: Double = Double(ray) / 12 * 2 * Double.pi + time * 0.12
            let breath: Double = 0.5 + 0.5 * sin(time * 1.6 + Double(ray) * 1.05)
            for step in 0..<2 {
                let reach: Double = half * (0.8 + Double(step) * 0.13 + breath * 0.04)
                let shade = Color(hex: 0xFFD983).opacity(step == 0 ? 0.95 : 0.3 + 0.5 * breath)
                context.fill(circle(half + cos(angle) * reach, half + sin(angle) * reach, step == 0 ? 1.1 : 0.8), with: .color(shade))
            }
        }
        disc(&context, half, core, from: Color(hex: 0xFFD36B), to: Color(hex: 0xF08326))
        for dot in SkyOrbMath.sphere(count: 90, turn: time * 0.3) {
            context.fill(circle(half + dot.x * core * 0.9, half + dot.y * core * 0.9, 0.45 + 0.45 * dot.z), with: .color(Color(hex: 0xFFF8E2).opacity(0.35 + 0.6 * dot.z)))
        }
    }

    private func disc(_ context: inout GraphicsContext, _ middle: Double, _ radius: Double, from: Color, to: Color) {
        let light = CGPoint(x: middle - radius * 0.3, y: middle - radius * 0.35)
        context.fill(circle(middle, middle, radius), with: .radialGradient(Gradient(colors: [from, to]), center: light, startRadius: 0, endRadius: CGFloat(radius * 1.4)))
    }

    private func circle(_ x: Double, _ y: Double, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }
}
