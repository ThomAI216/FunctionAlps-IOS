import SwiftUI

/// Many small marks of nearly the same strength, drawn as a few paths: a thousand dots cost sixteen fills.
struct LivingBins {
    private let most: Double
    private var paths: [Path]

    init(most: Double, levels: Int = 16) {
        self.most = most
        paths = Array(repeating: Path(), count: levels)
    }

    private func bin(_ strength: Double) -> Int? {
        guard strength > 0.012 else { return nil }
        return min(paths.count - 1, Int(strength / most * Double(paths.count)))
    }

    mutating func dot(_ x: Double, _ y: Double, _ radius: Double, _ strength: Double) {
        guard let i = bin(strength) else { return }
        paths[i].addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    mutating func line(_ a: CGPoint, _ b: CGPoint, _ strength: Double) {
        guard let i = bin(strength) else { return }
        paths[i].move(to: a)
        paths[i].addLine(to: b)
    }

    private func strength(_ i: Int) -> Double { (Double(i) + 0.5) / Double(paths.count) * most }

    func fill(_ context: GraphicsContext, _ ink: Color) {
        for (i, path) in paths.enumerated() where !path.isEmpty { context.fill(path, with: .color(ink.opacity(strength(i)))) }
    }

    func stroke(_ context: GraphicsContext, _ ink: Color, width: CGFloat) {
        for (i, path) in paths.enumerated() where !path.isEmpty { context.stroke(path, with: .color(ink.opacity(strength(i))), lineWidth: width) }
    }
}

/// All the drawings of a page, each at its place. They scroll with the page.
struct LivingDrawings: View {
    let page: LivingPage
    let mountain: Bool
    let width: CGFloat
    let length: CGFloat

    var body: some View {
        let unit: CGFloat = width / CGFloat(LivingPlan.width)
        let regions = LivingPlan.regions(page, length: Double(length / unit))
        ZStack(alignment: .topLeading) {
            ForEach(regions) { region in
                drawing(region)
                    .frame(width: width, height: CGFloat(region.height) * unit)
                    .offset(y: CGFloat(region.top) * unit)
            }
        }
    }

    @ViewBuilder
    private func drawing(_ region: LivingRegion) -> some View {
        switch region.kind {
        case .net(let strength, let seed, let titled): LivingNetView(strength: strength, seed: seed, titled: titled)
        case .tide(let seed): LivingSeaView(seed: seed, returning: true, strength: 0.5, tall: LivingSea.height)
        case .meal(let tile): LivingMealView(tile: tile)
        case .stars(let tile):
            if case .home(let hour) = page { LivingStarsView(tile: tile, hour: hour, mountain: mountain) }
        }
    }
}

private struct LivingNetView: View {
    let strength: Double
    let seed: Double
    let titled: Bool

    var body: some View {
        let net = LivingNet.sheet
        LivingClock { time in
            Canvas { context, size in
                Self.draw(net, places: net.places(at: time, strength: strength, seed: seed, titled: titled), in: context, size: size)
            }
        }
    }

    nonisolated private static func draw(_ net: LivingNet, places: [LivingNet.Place], in canvas: GraphicsContext, size: CGSize) {
        var context = canvas
        let unit: CGFloat = size.width / CGFloat(LivingPlan.width)
        context.scaleBy(x: unit, y: unit)
        var far = LivingBins(most: 0.7), close = LivingBins(most: 0.7), dots = LivingBins(most: 1)
        for link in net.links {
            let a = places[link.a], b = places[link.b]
            let lift: Double = pow(max(0, 0.5 + 0.25 * (a.wave + b.wave)), 1.6)
            let depth: Double = min(1, (a.near + b.near) * 0.5)
            let shown: Double = min(a.strength, b.strength) * (0.17 + 0.5 * lift) * depth
            let from = CGPoint(x: a.x, y: a.y), to = CGPoint(x: b.x, y: b.y)
            if a.near < 0.95 { far.line(from, to, shown) } else { close.line(from, to, shown) }
        }
        for place in places {
            let light: Double = 0.5 + 0.5 * place.wave
            dots.dot(place.x, place.y, (0.8 + 1.35 * light) * place.near, place.strength * (0.32 + 0.68 * light))
            if light > 0.84 { dots.dot(place.x, place.y, 5.5 * place.near, place.strength * 0.12) }
        }
        far.stroke(context, .white, width: 0.65)
        close.stroke(context, .white, width: 0.9)
        dots.fill(context, .white)
    }
}

struct LivingSeaView: View {
    let seed: Double
    let returning: Bool
    let strength: Double
    /// The height it was made for, on a page 390 wide.
    let tall: Double

    var body: some View {
        LivingClock { time in
            Canvas { context, size in
                var context = context
                let unit: CGFloat = size.width / CGFloat(LivingPlan.width)
                context.scaleBy(x: unit, y: unit)
                // In a lower frame the sea lies flatter; its points stay round.
                let flat: Double = Double(size.height / unit) / tall
                var dots = LivingBins(most: strength)
                for dot in LivingSea.dots(at: time, seed: seed, returning: returning, strength: strength) {
                    dots.dot(dot.x, dot.y * flat, dot.radius, dot.strength)
                    if dot.halo > 0 { dots.dot(dot.x, dot.y * flat, dot.radius * 3, dot.halo) }
                }
                dots.fill(context, .white)
            }
        }
    }
}

private struct LivingMealView: View {
    let tile: Int

    private static let cream = Color(hex: 0xFFECD4)

    var body: some View {
        let specks = LivingMeal.specks(tile: tile)
        let figures = Self.figures(tile)
        LivingClock { time in
            Canvas { context, size in
                var context = context
                let unit: CGFloat = size.width / CGFloat(LivingPlan.width)
                context.scaleBy(x: unit, y: unit)
                var dots = LivingBins(most: 0.84)
                for dot in LivingMeal.dots(specks, tile: tile, at: time) { dots.dot(dot.x, dot.y, dot.radius, dot.strength) }
                dots.fill(context, Self.cream)
                let moment = MoleculeStage.Moment(time: time, scroll: 0, complete: true)
                for figure in figures { figure.draw(moment, in: context) }
            }
        }
    }

    /// The app's own molecules, drifting as they do on the micronutrient pages.
    private static func figures(_ tile: Int) -> [MoleculeFigure] {
        LivingMeal.molecules(tile: tile).enumerated().compactMap { i, molecule in
            guard let bounds = MoleculeData.of(molecule.key)?.bounds, bounds.width > 0 else { return nil }
            let width = CGFloat(molecule.width)
            let spot = MoleculeDriftLayout.Spot(
                key: molecule.key, depth: .near, center: CGPoint(x: molecule.x * LivingPlan.width, y: molecule.y),
                size: CGSize(width: width, height: width * bounds.height / bounds.width),
                tilt: molecule.tilt, sway: 0.1, opacity: molecule.strength, phase: LivingDice.at(tile * 10 + i)
            )
            return MoleculeFigure(spot, delay: 0)
        }
    }
}

private struct LivingStarsView: View {
    let tile: Int
    let hour: Double
    let mountain: Bool

    /// Stars of one beat: their paths by strength, and the halos of the large ones.
    private struct Beat {
        var stars = LivingBins(most: 1, levels: 5)
        var halos = LivingBins(most: 1, levels: 5)
    }

    var body: some View {
        let beats = Self.beats(LivingStars.stars(tile: tile, sky: LivingSky.at(hour), mountain: mountain))
        LivingClock { time in
            Canvas { context, size in
                var context = context
                let unit: CGFloat = size.width / CGFloat(LivingPlan.width)
                context.scaleBy(x: unit, y: unit)
                for (i, beat) in beats.enumerated() {
                    let own: Double = Double(i)
                    context.opacity = 0.62 + 0.38 * sin(time * (0.7 + own / 8) + own * 2.4)
                    beat.stars.fill(context, Color(hex: 0xEDF2FF))
                    beat.halos.fill(context, Color(hex: 0xEDF2FF))
                }
            }
        }
    }

    private static func beats(_ stars: [LivingStars.Star]) -> [Beat] {
        var out = Array(repeating: Beat(), count: LivingStars.beats)
        for star in stars {
            out[star.beat].stars.dot(star.x, star.y, star.radius, star.strength)
            guard star.large else { continue }
            out[star.beat].halos.dot(star.x, star.y, 2.3, star.strength * 0.2)
            out[star.beat].halos.dot(star.x, star.y, 3.6, star.strength * 0.08)
        }
        return out
    }
}
