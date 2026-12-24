import SwiftUI

/// One tile of the night sky (`LivingStars`). A few hundred small points at most, in a few paths.
struct LivingStarsView: View {
    let tile: Int
    let hour: Double
    let mountain: Bool

    nonisolated private static let ink = Color(hex: 0xEDF2FF)

    var body: some View {
        let stars = LivingStars.stars(tile: tile, sky: LivingSky.at(hour), mountain: mountain)
        LivingClock { time in
            Canvas { context, size in
                Self.draw(LivingStars.lights(stars, tile: tile, mountain: mountain, at: time), in: context, width: size.width)
            }
        }
    }

    nonisolated private static func draw(_ lights: [LivingStars.Light], in canvas: GraphicsContext, width: CGFloat) {
        var context = canvas
        let unit: CGFloat = width / CGFloat(LivingPlan.width)
        context.scaleBy(x: unit, y: unit)
        var points = LivingBins(most: 1), halos = LivingBins(most: 0.24, levels: 8)
        for light in lights {
            // While it glints it comes to its full light and grows a little.
            let strength: Double = light.strength + (1 - light.strength) * light.glint
            points.dot(light.x, light.y, light.radius * (1 + 0.25 * light.glint), strength)
            guard light.large else { continue }
            halos.dot(light.x, light.y, 2.3 + 0.9 * light.glint, strength * 0.2)
            halos.dot(light.x, light.y, 3.6 + 2.4 * light.glint, strength * 0.08)
            if light.glint > 0.02 { rays(light, in: context) }
        }
        halos.fill(context, ink)
        points.fill(context, ink)
    }

    /// Four fine rays, bright at the star and gone at their ends.
    nonisolated private static func rays(_ light: LivingStars.Light, in context: GraphicsContext) {
        let reach: Double = 4 + 5 * light.glint
        for part in 1...3 {
            let far: Double = reach * Double(part) / 3
            var cross = Path()
            cross.move(to: CGPoint(x: light.x - far, y: light.y))
            cross.addLine(to: CGPoint(x: light.x + far, y: light.y))
            cross.move(to: CGPoint(x: light.x, y: light.y - far))
            cross.addLine(to: CGPoint(x: light.x, y: light.y + far))
            context.stroke(cross, with: .color(ink.opacity(0.22 * light.glint)), lineWidth: 0.7)
        }
    }
}
