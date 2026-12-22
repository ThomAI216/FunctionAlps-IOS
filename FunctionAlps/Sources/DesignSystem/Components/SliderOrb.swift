import SwiftUI

/// The two handles of the night slider: a moon and a sun, as small dotted spheres.
/// They are kept light on purpose (few dots, 15 frames a second, and still while off screen, in the background or with Reduce Motion).
struct SliderOrb: View {
    enum Look { case moon, sun }

    let look: Look
    var size: CGFloat = 36

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: reduceMotion || !onScreen || scenePhase != .active)) { timeline in
            let time: Double = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
            Canvas { context, canvas in
                switch look {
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

/// The orb on a one-to-ten slider: only dots, the card shows through. It weaves while it waits and while it is held, grows under the finger,
/// and once let go settles into an even ball that glows in the score's colour while light runs down it.
struct AnswerOrb: View {
    let colour: SignalRGB
    let answered: Bool
    let held: Bool

    static let side: CGFloat = 76
    /// The ball's radius under the finger, and at rest.
    static let grown: CGFloat = 29
    static let rest: CGFloat = 18

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false
    /// When it last settled or woke; nil while it is as it appeared.
    @State private var changed: Date?
    /// While it changes shape it draws twice as often, so the change looks smooth; then it goes back to saving power.
    @State private var changing = false

    private var settled: Bool { answered && !held }

    var body: some View {
        let still: Bool = reduceMotion || !onScreen || scenePhase != .active
        let settled = self.settled
        let colour = self.colour
        let calm = reduceMotion
        TimelineView(.animation(minimumInterval: held || changing ? 1.0 / 30.0 : 1.0 / 15.0, paused: still)) { timeline in
            let now = timeline.date
            let time: Double = calm ? 0 : now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000) * 0.8
            let since: Double = changed.map { max(0, now.timeIntervalSince($0)) } ?? 60
            let way: Double = calm ? 1 : min(1, since / (settled ? 0.7 : 0.3))
            let eased: Double = way * way * (3 - 2 * way)
            let ball: Double = settled ? eased : 1 - eased
            // Reduce Motion: no light passing, only the glow.
            let age: Double = calm ? 2.5 : since
            Canvas { context, _ in
                Self.draw(&context, time: time, ball: ball, age: age, colour: colour)
            }
        }
        .frame(width: Self.side, height: Self.side)
        .scaleEffect(held ? 1 : Self.rest / Self.grown)
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.72), value: held)
        .modifier(OnScreenModifier(visible: $onScreen))
        .onDisappear { onScreen = false }
        .onChange(of: settled) {
            self.changed = Date()
            changing = true
        }
        .task(id: settled) {
            try? await Task.sleep(for: .milliseconds(800))
            if !Task.isCancelled { changing = false }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func draw(_ context: inout GraphicsContext, time: Double, ball: Double, age: Double, colour: SignalRGB) {
        let middle: Double = Double(side) / 2
        let radius: Double = Double(grown)
        if ball > 0.05 {
            let pulse: Double = sin(min(1, age.truncatingRemainder(dividingBy: SliderOrbMath.cycle) / SliderOrbMath.sweep) * Double.pi)
            let glow = Color(colour).opacity(ball * (0.3 + 0.2 * max(0, pulse)))
            let whole = Path(ellipseIn: CGRect(x: 0, y: 0, width: Double(side), height: Double(side)))
            context.fill(whole, with: .radialGradient(Gradient(colors: [glow, glow.opacity(0)]), center: CGPoint(x: middle, y: middle), startRadius: CGFloat(radius * 0.3), endRadius: CGFloat(middle)))
        }
        for dot in SliderOrbMath.dots(time: time, settled: ball) {
            let depth: Double = min(1, max(0, (dot.z + 1) / 2))
            let lit: Double = ball * SliderOrbMath.light(height: dot.height, age: age)
            let size: Double = radius / 18 * (0.42 + 0.62 * depth) * (1 + 0.45 * lit)
            let strength: Double = min(1, 0.16 + 0.84 * depth * depth + 0.3 * lit)
            let place = CGRect(x: middle + dot.x * radius - size, y: middle - dot.y * radius - size, width: size * 2, height: size * 2)
            context.fill(Path(ellipseIn: place), with: .color(Color(colour.lightened(lit)).opacity(strength)))
        }
    }
}
