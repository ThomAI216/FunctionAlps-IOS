import SwiftUI

/// The two small signs in the head of "Your day so far" (owner, 2026-12-24): today's coffees, and the supplements taken of those planned.
/// Only shown: the card around them takes the touch and says both to VoiceOver (`FoodDayCounts.spoken`).
struct FoodDaySigns: View {
    let counts: FoodDayCounts

    var body: some View {
        HStack(spacing: 11) {
            if let coffees = counts.coffees { FoodDaySign(shape: .bean, value: String(coffees), quiet: coffees == 0) }
            if counts.planned > 0 { FoodDaySign(shape: .capsule, value: "\(counts.taken)/\(counts.planned)", quiet: counts.taken == 0) }
        }
        .fixedSize()
        .accessibilityHidden(true)
    }
}

private struct FoodDaySign: View {
    let shape: FoodDaySignPen.Shape
    let value: String
    /// Nothing yet: it is there, a little fainter.
    let quiet: Bool
    @ScaledMetric(relativeTo: .subheadline) private var side: CGFloat = 23

    var body: some View {
        HStack(spacing: 4) {
            Canvas { context, size in
                FoodDaySignPen(tint: .white, size: Double(size.height) * 0.92).draw(shape, at: CGPoint(x: size.width / 2, y: size.height / 2), in: context)
            }
            .frame(width: side, height: side)
            Text(verbatim: value).font(.system(size: side * 0.76, weight: .light)).monospacedDigit().lineLimit(1)
                .contentTransition(.numericText())
        }
        .opacity(quiet ? 0.66 : 1)
        .animation(.easeInOut(duration: 0.3), value: value)
    }
}

/// A coffee bean and a capsule in fine lines, in the manner of the meals' pictograms (`MealArtDrawing`): one outline, a few thinner lines
/// inside. For the head of the day's card and for the marks under its curve.
struct FoodDaySignPen {
    enum Shape: Equatable, Sendable { case bean, capsule }

    let tint: Color
    /// From end to end, in points.
    let size: Double

    private var line: Double { max(1, size / 17) }

    func draw(_ shape: Shape, at center: CGPoint, in context: GraphicsContext) {
        var turned = context
        turned.translateBy(x: center.x, y: center.y)
        turned.rotate(by: .radians(0.62))
        switch shape {
        case .bean: bean(turned)
        case .capsule: capsule(turned)
        }
    }

    private func stroke(_ path: Path, _ alpha: Double, _ width: Double, in context: GraphicsContext) {
        context.stroke(path, with: .color(tint.opacity(alpha)), style: StrokeStyle(lineWidth: CGFloat(width), lineCap: .round, lineJoin: .round))
    }

    /// A line down the bean. In the middle (`lean` 0) it is the fold, a long S; to a side it is short and follows the outline.
    private func seam(lean: Double, way: Double) -> Path {
        let half: Double = size / 2
        var path = Path()
        for i in 0...16 {
            let v: Double = Double(i) / 8 - 1
            let across: Double = lean == 0 ? 0.13 * sin(v * Double.pi) : lean * (1 - v * v * 0.3)
            let point = CGPoint(x: across * half, y: v * way * half)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }

    private func bean(_ context: GraphicsContext) {
        let wide: Double = size * 0.7
        stroke(Path(ellipseIn: CGRect(x: -wide / 2, y: -size / 2, width: wide, height: size)), 1, line, in: context)
        stroke(seam(lean: 0, way: 0.96), 1, line, in: context)
        stroke(seam(lean: 0.42, way: 0.5), 0.5, line * 0.62, in: context)
        stroke(seam(lean: -0.42, way: 0.5), 0.5, line * 0.62, in: context)
    }

    private func capsule(_ context: GraphicsContext) {
        let wide: Double = size * 0.46
        let half: Double = wide / 2
        stroke(Path(roundedRect: CGRect(x: -half, y: -size / 2, width: wide, height: size), cornerRadius: CGFloat(half)), 1, line, in: context)
        var middle = Path()
        middle.move(to: CGPoint(x: -half, y: 0))
        middle.addLine(to: CGPoint(x: half, y: 0))
        stroke(middle, 1, line, in: context)
        // Light along one half, grains in the other.
        var light = Path()
        light.move(to: CGPoint(x: -half * 0.42, y: -size * 0.3))
        light.addLine(to: CGPoint(x: -half * 0.42, y: -size * 0.12))
        stroke(light, 0.55, line * 0.7, in: context)
        let grains: [(x: Double, y: Double)] = [(-0.4, 0.13), (0.34, 0.16), (-0.02, 0.24), (-0.36, 0.34), (0.32, 0.33)]
        for grain in grains {
            let radius: Double = line * 0.52
            let place = CGRect(x: grain.x * half - radius, y: grain.y * size - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: place), with: .color(tint.opacity(0.75)))
        }
    }
}
