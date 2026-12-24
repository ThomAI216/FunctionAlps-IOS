import SwiftUI

/// Fine white steam, rising slowly: the recipe book's drawing.
struct KitchenSteam: View {
    @State private var visible = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let still = reduceMotion || !visible || scenePhase != .active
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: still)) { context in
            Canvas { ctx, size in
                Self.draw(&ctx, size: size, time: context.date.timeIntervalSinceReferenceDate)
            }
        }
        .modifier(OnScreenModifier(visible: $visible))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func draw(_ ctx: inout GraphicsContext, size: CGSize, time: Double) {
        let lines = 26
        for index in 0..<lines {
            let part: Double = (Double(index) + 0.5) / Double(lines)
            let base: Double = Double(size.width) * part
            var path = Path()
            let steps = 28
            for step in 0...steps {
                let rise: Double = Double(step) / Double(steps)
                let wave: Double = sin(rise * 5.2 - time * 0.7 + part * 4.1) * 9 * rise
                let drift: Double = sin(time * 0.23 + part * 7) * 6 * rise
                let point = CGPoint(x: base + wave + drift, y: Double(size.height) * (1 - rise))
                if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            let near: Double = 1 - abs(part - 0.5) * 1.4
            let fade = Gradient(colors: [Color.white.opacity(0.75 * near), Color.white.opacity(0)])
            let shading = GraphicsContext.Shading.linearGradient(fade, startPoint: CGPoint(x: 0, y: size.height), endPoint: .zero)
            ctx.stroke(path, with: shading, style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
        }
    }
}
