import SwiftUI

/// A task's mark on a widget: loose dots until it is done, woven once it is (`TaskOrbMath`, as in the app). A widget stands still, so this is
/// one moment of it.
struct WidgetTaskMark: View {
    let done: Bool
    let rush: Double
    let tones: TaskTones
    let size: CGFloat
    var seed: Double = 0

    var body: some View {
        let room: CGFloat = size * 1.36
        KeptColours(size: CGSize(width: room, height: room)) {
            Canvas { context, canvas in draw(in: &context, canvas: canvas) }.frame(width: room, height: room)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func draw(in context: inout GraphicsContext, canvas: CGSize) {
        let middle = CGPoint(x: canvas.width / 2, y: canvas.height / 2), reach: Double = Double(size) / 2, scale: Double = Double(size) / 40
        let loose = Color.mixed(tones.calm, tones.near, rush), woven = Color.dayWidget(tones.done)
        if !done, rush > 0.5 {
            let glow = Color.dayWidget(tones.near)
            context.fill(Path(CGRect(origin: .zero, size: canvas)), with: .radialGradient(Gradient(colors: [glow.opacity(0.2 * rush), glow.opacity(0)]), center: middle,
                                                                                        startRadius: 0, endRadius: canvas.width / 2))
        }
        for dot in TaskOrbMath.dots(clock: 3 + seed, share: done ? 1 : 0, rush: rush, seed: seed) {
            let r: Double = dot.radius * scale
            let box = CGRect(x: Double(middle.x) + dot.x * reach - r, y: Double(middle.y) + dot.y * reach - r, width: r * 2, height: r * 2)
            context.fill(Path(ellipseIn: box), with: .color((dot.woven > 0.5 ? woven : loose).opacity(min(1, dot.alpha * 1.1))))
        }
    }
}

/// The orb in the middle of the day: one strand of the weave for each share of the day's actions done, the rest still loose.
struct WidgetDayOrb: View {
    /// Nil: a day without actions, Orbi as he is.
    let share: Double?
    let size: CGFloat

    var body: some View {
        Canvas { context, canvas in
            let middle = CGPoint(x: canvas.width / 2, y: canvas.height / 2), scale: Double = Double(size) / FAOrbMath.box
            let (lanes, segments, _) = FAOrbMath.lanes(.medium)
            let woven = share.map { Int((min(1, max(0, $0)) * Double(lanes)).rounded()) } ?? lanes
            func dot(_ x: Double, _ y: Double, _ r: Double, _ alpha: Double) {
                context.fill(Path(ellipseIn: CGRect(x: Double(middle.x) + x - r, y: Double(middle.y) + y - r, width: r * 2, height: r * 2)), with: .color(Color.white.opacity(min(1, alpha))))
            }
            for (i, p) in FAOrbMath.ribbon(t: FAOrbMath.t0).enumerated() where i / segments >= lanes - woven { dot(p.x * scale, p.y * scale, p.r * scale * 1.45, p.a * 1.15) }
            guard woven < lanes else { return }
            for loose in TaskOrbMath.dots(clock: 5, share: 0, rush: 0.2, seed: 2) { dot(loose.x * Double(size) * 0.47, loose.y * Double(size) * 0.47, loose.radius * Double(size) / 110, loose.alpha * 0.75) }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

extension Color {
    static func mixed(_ a: UInt32, _ b: UInt32, _ share: Double) -> Color {
        func part(_ shift: UInt32) -> Double {
            let x = Double((a >> shift) & 0xFF), y = Double((b >> shift) & 0xFF)
            return (x + (y - x) * min(1, max(0, share))) / 255
        }
        return Color(.sRGB, red: part(16), green: part(8), blue: part(0), opacity: 1)
    }
}
