import SwiftUI

/// The white drawing of the pantry: one group of fine marks per food, as tall as what is left of it, swaying a little.
/// Decoration: the rows under it say the same in words.
struct PantryShelf: View {
    /// What is left of each food, 0 … 1; a food nobody measured stands at half height, faint.
    let levels: [Double?]
    @State private var visible = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let still = reduceMotion || !visible || scenePhase != .active
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: still)) { context in
            Canvas { ctx, size in
                Self.draw(&ctx, size: size, levels: levels, time: context.date.timeIntervalSinceReferenceDate)
            }
        }
        .modifier(OnScreenModifier(visible: $visible))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func draw(_ ctx: inout GraphicsContext, size: CGSize, levels: [Double?], time: Double) {
        guard !levels.isEmpty else { return }
        let gap: CGFloat = 10
        let count = CGFloat(levels.count)
        let width: CGFloat = max(4, (size.width - gap * (count - 1)) / count)
        let strokes = max(2, Int(width / 5))
        for (index, level) in levels.enumerated() {
            let left: CGFloat = CGFloat(index) * (width + gap)
            let share: Double = level ?? 0.5
            for stroke in 0..<strokes {
                let x: CGFloat = left + (CGFloat(stroke) + 0.5) * width / CGFloat(strokes)
                let phase: Double = time * 0.9 + Double(index) * 0.8 + Double(stroke) * 0.45
                let sway: Double = 0.94 + 0.06 * sin(phase)
                let height: CGFloat = max(3, size.height * CGFloat(share * sway))
                var full = Path()
                full.move(to: CGPoint(x: x, y: size.height))
                full.addLine(to: CGPoint(x: x, y: 0))
                ctx.stroke(full, with: .color(Color.white.opacity(0.14)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                var rest = Path()
                rest.move(to: CGPoint(x: x, y: size.height))
                rest.addLine(to: CGPoint(x: x, y: size.height - height))
                ctx.stroke(rest, with: .color(Color.white.opacity(level == nil ? 0.4 : 0.92)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            }
        }
    }
}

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
