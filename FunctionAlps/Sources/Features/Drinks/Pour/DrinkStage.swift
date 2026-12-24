import SwiftUI

/// One drink of the shelf as the stage needs it.
struct DrinkStageItem: Identifiable {
    /// Its place on the shelf.
    let id: Int
    let look: DrinkLooks.Look
    let level: Double
}

/// The large drink with its neighbours at the edges, smaller and a little out of focus. `position` runs along the shelf, 3.4 = on the way from the
/// fourth drink to the fifth; it is animated, so a drink lands on its curve and not in a straight line.
struct DrinkStage: View, Animatable {
    var position: Double
    let items: [DrinkStageItem]
    let images: [String: UIImage]
    /// While the level is pulled the neighbours step back and the sizes show.
    let pulling: Bool
    /// The natural sizes with their level, for the drink in the middle.
    let sizes: [(ml: Int, level: Double)]
    let ml: Int

    nonisolated var animatableData: Double {
        get { position }
        set { position = newValue }
    }

    var body: some View {
        GeometryReader { geo in
            let scene = DrinkScene(size: geo.size)
            ZStack {
                ForEach(items) { item in one(item, scene) }
                ForEach(items) { item in handle(item, scene) }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .accessibilityHidden(true)
    }

    private func one(_ item: DrinkStageItem, _ scene: DrinkScene) -> some View {
        let spot = scene.spot(Double(item.id) - position, look: item.look)
        let shown: Double = spot.shown * (pulling ? 1 - 0.85 * spot.away : 1)
        return DrinkPicture(look: item.look, place: item.level, images: images, height: spot.height)
            .blur(radius: CGFloat(3.2 * spot.away))
            .opacity(shown)
            .position(x: spot.x, y: spot.y)
            .zIndex(1 - spot.away)
    }

    @ViewBuilder
    private func handle(_ item: DrinkStageItem, _ scene: DrinkScene) -> some View {
        let spot = scene.spot(Double(item.id) - position, look: item.look)
        if spot.away < 0.05 {
            let side: CGFloat = item.look.handled ? -1 : 1
            let x: CGFloat = spot.x + side * (CGFloat(item.look.half) * spot.height + 36)
            DrinkGrip().position(x: x, y: spot.surface(pulling ? item.level : item.look.rest(item.level), look: item.look))
            if pulling, item.look.seesLevel {
                ForEach(sizes, id: \.ml) { size in
                    Text(verbatim: "\(size.ml)").font(FATypography.sans(size.ml == ml ? 18 : 15, size.ml == ml ? .semibold : .regular, relativeTo: .subheadline)).monospacedDigit()
                        .foregroundStyle(Color.white.opacity(size.ml == ml ? 1 : 0.8))
                        .fixedSize()
                        .position(x: x + side * 46, y: spot.surface(size.level, look: item.look))
                }
            }
        }
    }
}

/// The white handle beside the drink's surface.
private struct DrinkGrip: View {
    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: "arrowtriangle.up.fill")
            Image(systemName: "arrowtriangle.down.fill")
        }
        .font(.system(size: 10))
        .foregroundStyle(HomeTheme.day.ink)
        .frame(width: 44, height: 44)
        .background(Color.white, in: Circle())
        .shadow(color: Color.black.opacity(0.22), radius: 7, y: 3)
    }
}

/// Where things stand on the stage: the same sums for the pictures, the handle and the finger.
struct DrinkScene {
    let size: CGSize

    struct Spot {
        let x: CGFloat
        /// The picture's middle and height.
        let y: CGFloat
        let height: CGFloat
        /// 0 in the middle, 1 beside it.
        let away: Double
        let shown: Double

        func surface(_ level: Double, look: DrinkLooks.Look) -> CGFloat { y + height * CGFloat(look.surface(level) - 0.5) }
    }

    /// The mockup's points: a phone of 390, 300 of them for the drink.
    private var unit: CGFloat { min(size.width / 390, size.height / 300) }
    private var floor: CGFloat { size.height - 26 * unit }
    /// The vessel's height: as drawn, or smaller where its straw would stand in the words over the stage.
    private func vessel(_ look: DrinkLooks.Look) -> CGFloat { min(CGFloat(look.height) * unit, (floor - 2 * unit) / CGFloat(look.reach)) }

    /// How far the finger goes from one drink to the next.
    var stride: CGFloat { max(172 * unit, size.width * 0.44) }

    func spot(_ from: Double, look: DrinkLooks.Look) -> Spot {
        let far: Double = min(1, abs(from))
        let away: Double = far * far * (3 - 2 * far)
        let past: Double = max(0, abs(from) - 1)
        let reach: Double = abs(from) <= 1 ? sin(far * .pi / 2) : 1 + past * 1.1
        let scale: Double = 1 - 0.44 * away
        let height: CGFloat = vessel(look) * CGFloat(scale) / CGFloat(max(0.05, look.base - look.top))
        // A cup stands a little higher than a tall glass, or all the empty room would be over it.
        let spare: CGFloat = max(0, floor - vessel(look) * CGFloat(look.reach) - 24 * unit)
        let foot: CGFloat = floor - 0.35 * spare - CGFloat(34 * away) * unit
        return Spot(x: size.width / 2 + CGFloat(from < 0 ? -reach : reach) * stride, y: foot - height * CGFloat(look.base - 0.5), height: height,
                    away: away, shown: (1 - 0.14 * away) * max(0, 1 - past * 1.5))
    }

    /// The points between the lowest and the highest level of the drink in the middle.
    func travel(_ look: DrinkLooks.Look) -> CGFloat {
        let spot = spot(0, look: look)
        guard look.seesLevel else { return spot.height * CGFloat(look.base - look.top) * 0.72 }
        return max(40, spot.surface(0, look: look) - spot.surface(1, look: look))
    }
}

/// The ground in the drink's own colours, running over into the neighbour's while the finger slides.
struct DrinkGround: View, Animatable {
    var position: Double
    /// Deep, middle, light, by the place on the shelf.
    let colours: (Int) -> [String]

    nonisolated var animatableData: Double {
        get { position }
        set { position = newValue }
    }

    var body: some View {
        let low = Int(position.rounded(.down))
        let share: Double = position - Double(low)
        ZStack {
            layer(colours(low))
            if share > 0.001 { layer(colours(low + 1)).opacity(share * share * (3 - 2 * share)) }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private func layer(_ colours: [String]) -> some View {
        let deep = Self.colour(colours, 0), middle = Self.colour(colours, 1), light = Self.colour(colours, 2)
        return GeometryReader { geo in
            ZStack {
                LinearGradient(colors: [deep, middle], startPoint: UnitPoint(x: 0.3, y: 0), endPoint: UnitPoint(x: 0.7, y: 1))
                // Lighter behind the drink only: every word stands on the deep part.
                RadialGradient(colors: [light.opacity(0.62), light.opacity(0)], center: UnitPoint(x: 0.5, y: 0.36), startRadius: 0, endRadius: geo.size.width * 0.72)
                LinearGradient(colors: [deep.opacity(0), deep.opacity(0.55)], startPoint: UnitPoint(x: 0.5, y: 0.55), endPoint: .bottom)
            }
        }
    }

    private static func colour(_ colours: [String], _ index: Int) -> Color {
        let text = colours.indices.contains(index) ? colours[index] : "#26364A"
        return Color(hex: UInt32(text.dropFirst(), radix: 16) ?? 0x26364A)
    }
}
