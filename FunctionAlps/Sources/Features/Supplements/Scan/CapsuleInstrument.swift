import SwiftUI

/// The white drawing of a supplement: a capsule filled with fine grains, one band per ingredient. Bands are equal: they count
/// ingredients, they never weigh them. No ingredient known = faint grains; `searching` = a light that passes through them.
/// The page says the same in words, so VoiceOver skips it.
struct CapsuleInstrument: View {
    var ingredients: Int = 0
    var searching = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduceMotion || !onScreen || scenePhase != .active)) { timeline in
            let time: Double = reduceMotion ? 1 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
            Canvas { context, size in
                CapsulePainter(size: size, bands: min(12, max(0, ingredients)), searching: searching, time: time).draw(in: &context)
            }
        }
        .modifier(OnScreenModifier(visible: $onScreen))
        .onDisappear { onScreen = false }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Grains of one strength go into one path, so a frame costs a handful of fills.
private struct CapsulePainter {
    let body: CGRect
    let bands: Int
    let searching: Bool
    let time: Double

    /// How bright and how large the grains of each band are: neighbours always differ in both.
    private static let looks: [(alpha: Double, radius: Double)] = [(0.95, 1.7), (0.5, 1.15), (0.8, 2.2), (0.38, 1.5), (0.68, 1.0)]

    init(size: CGSize, bands: Int, searching: Bool, time: Double) {
        let height: Double = Double(size.height) - 6
        let width: Double = min(Double(size.width) - 6, height * 2.7)
        body = CGRect(x: 3, y: 3, width: max(0, width), height: max(0, height))
        self.bands = bands
        self.searching = searching
        self.time = time
    }

    func draw(in context: inout GraphicsContext) {
        guard body.width > 40, body.height > 20 else { return }
        let shell = Path(roundedRect: body, cornerRadius: body.height / 2)
        var inside = context
        inside.clip(to: Path(roundedRect: body.insetBy(dx: 5, dy: 5), cornerRadius: body.height / 2 - 5))
        if searching {
            light(&inside)
        } else if bands == 0 {
            grains(&inside, from: 0, to: 1, seed: 1, alpha: 0.24, radius: 1.3)
        } else {
            for band in 0..<bands {
                let look = Self.looks[band % Self.looks.count]
                let from: Double = Double(band) / Double(bands), to: Double = Double(band + 1) / Double(bands)
                grains(&inside, from: from, to: to, seed: band + 1, alpha: look.alpha, radius: look.radius)
            }
        }
        context.stroke(shell, with: .color(Color.white.opacity(0.9)), lineWidth: 1.5)
        context.stroke(seam, with: .color(Color.white.opacity(0.4)), lineWidth: 1)
    }

    /// Where the two halves of the shell meet.
    private var seam: Path {
        var path = Path()
        let x: Double = Double(body.midX)
        path.move(to: CGPoint(x: x, y: Double(body.minY)))
        path.addQuadCurve(to: CGPoint(x: x, y: Double(body.maxY)), control: CGPoint(x: x + Double(body.height) * 0.13, y: Double(body.midY)))
        return path
    }

    private func grains(_ context: inout GraphicsContext, from: Double, to: Double, seed: Int, alpha: Double, radius: Double) {
        let share: Double = to - from
        let count = max(10, Int(share * Double(body.width) * Double(body.height) / 72))
        let gap: Double = bands > 1 ? 3 : 0
        let left: Double = Double(body.minX) + from * Double(body.width) + gap
        let width: Double = max(1, share * Double(body.width) - gap * 2)
        var path = Path()
        for i in 0..<count { path.addEllipse(in: spot(i, seed: seed, left: left, width: width, radius: radius)) }
        context.fill(path, with: .color(Color.white.opacity(alpha)))
    }

    /// A light passes slowly from one end to the other: five strengths, five fills.
    private func light(_ context: inout GraphicsContext) {
        let count = Int(Double(body.width) * Double(body.height) / 72)
        let at: Double = (time * 0.28).truncatingRemainder(dividingBy: 1.5) - 0.25
        var paths = [Path](repeating: Path(), count: 5)
        for i in 0..<count {
            let rect = spot(i, seed: 1, left: Double(body.minX), width: Double(body.width), radius: 1.5)
            let place: Double = (Double(rect.midX) - Double(body.minX)) / Double(body.width)
            let near: Double = max(0, 1 - abs(place - at) / 0.24)
            paths[min(4, Int(near * 5))].addEllipse(in: rect)
        }
        for (step, path) in paths.enumerated() {
            context.fill(path, with: .color(Color.white.opacity(0.2 + Double(step) * 0.19)))
        }
    }

    /// Always the same place for the same grain, with a small slow drift.
    private func spot(_ i: Int, seed: Int, left: Double, width: Double, radius: Double) -> CGRect {
        let a: Double = Self.scatter(i * 2 + seed * 7919), b: Double = Self.scatter(i * 2 + 1 + seed * 7919)
        let turn: Double = time * 0.35 + a * 40
        let x: Double = left + a * width + cos(turn) * 1.6
        let y: Double = Double(body.minY) + b * Double(body.height) + sin(turn * 1.2) * 2
        let size: Double = radius * (0.75 + 0.5 * b)
        return CGRect(x: x - size, y: y - size, width: size * 2, height: size * 2)
    }

    private static func scatter(_ n: Int) -> Double {
        let value: Double = sin(Double(n) * 12.9898) * 43_758.5453
        return value - value.rounded(.down)
    }
}
