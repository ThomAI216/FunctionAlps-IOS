import SwiftUI

/// The top of a micronutrient page: every nutrient of the page as its own model, floating at its own depth. It keeps `zone` points clear
/// in the page and reaches out to the screen's edges and up beside the title. Decorative: hidden from VoiceOver, never in the way of a touch.
struct NutrientFieldTop: View {
    let cast: NutrientFieldCast
    let look: FuelGround.Look
    let zone: CGFloat
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var titleLine: CGFloat = 46

    /// Very large words need the room, and they push the title's edge where it cannot be guessed.
    private var large: Bool { typeSize.isAccessibilitySize }
    /// From the zone up to the clock: the way back (52) and one line of title.
    private var above: CGFloat { large ? 0 : 56 + titleLine }

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: zone)
            .overlay {
                NutrientFieldView(cast: cast, look: look, words: { words($0) }, follows: true)
                    // Out to the screen's edges: the page's own margin is 20.
                    .padding(.horizontal, -20)
                    .padding(.top, -above)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// The label of the page behind, and the title.
    private func words(_ size: CGSize) -> [CGRect] {
        guard !large else { return [] }
        return [CGRect(x: 0, y: 0, width: size.width * 0.48, height: 48), CGRect(x: 0, y: 44, width: size.width * 0.8, height: above - 40)]
    }
}

/// A field that fills whatever holds it: one canvas for all of its models. It goes on slower in Low Power Mode and rests off screen, in
/// the background and with Reduce Motion (`LivingClock`).
struct NutrientFieldView: View {
    let cast: NutrientFieldCast
    let look: FuelGround.Look
    var words: (CGSize) -> [CGRect] = { _ in [] }
    /// Words that stand on the field itself: what floats under them is faint.
    var faint: (CGSize) -> [CGRect] = { _ in [] }
    /// 1 on a page's top; less where it is only a background.
    var strength: Double = 1
    /// Moves a little with the page.
    var follows = false
    var interval: Double = 1.0 / 24.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stage = NutrientStage()

    var body: some View {
        let follows = follows
        GeometryReader { geo in
            let field = NutrientFieldLayout.Field(width: Double(geo.size.width), height: Double(geo.size.height), words: words(geo.size), faint: faint(geo.size))
            let floats = NutrientFloats.of(cast, in: field), ink = NutrientInk.white(on: look)
            LivingClock(interval: interval, keeps: true) { time in
                let moment = stage.moment(time, still: reduceMotion)
                Canvas { context, _ in
                    for float in floats { float.draw(moment, ink: ink, strength: strength, in: context) }
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            follows ? proxy.frame(in: .global).minY : 0
        } action: { top in
            stage.scrolled(to: top)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// What a drawing keeps between two frames: how long it has been moving, and the scroll. Not observed: the clock reads it.
@MainActor
final class NutrientStage {
    struct Moment {
        /// Seconds this drawing has been moving.
        let time: Double
        /// How far the page has scrolled, softened.
        let scroll: Double
        var complete = false
        static let still = Moment(time: 0, scroll: 0, complete: true)
    }

    private var time: Double = 0
    private var last: Double?
    private var first: CGFloat?
    private var target: Double = 0
    private var scroll: Double = 0

    /// One that was at rest goes on from where it was: a long gap counts as one frame.
    func moment(_ clock: Double, still: Bool) -> Moment {
        guard !still, clock != LivingTime.still else { return .still }
        if let last { time += min(0.2, max(0, clock - last)) }
        last = clock
        scroll += (target - scroll) * 0.3
        return Moment(time: time, scroll: scroll)
    }

    func scrolled(to top: CGFloat) {
        let start = first ?? top
        first = start
        target = min(300, max(-60, Double(start - top)))
    }
}

/// The models of a field in their places, laid out once for each size and kept: opening a page again costs nothing.
@MainActor
enum NutrientFloats {
    private struct Key: Hashable {
        let cast: NutrientFieldCast
        let field: NutrientFieldLayout.Field
    }

    private static var kept: [Key: [NutrientFloat]] = [:]

    static func of(_ cast: NutrientFieldCast, in field: NutrientFieldLayout.Field) -> [NutrientFloat] {
        let key = Key(cast: cast, field: field)
        if let known = kept[key] { return known }
        let spots = NutrientFieldLayout.place(cast.items, in: field)
        let wait: Double = min(0.12, 1.6 / Double(max(1, spots.count)))
        let made = spots.enumerated().map { NutrientFloat($0.element, delay: 0.1 + Double($0.offset) * wait) }
        // A turned phone or a new text size: a few sizes of each, not all there ever were.
        if kept.count > 24 { kept.removeAll() }
        kept[key] = made
        return made
    }
}

/// One nutrient of a field.
struct NutrientFloat {
    private let spot: MoleculeDriftLayout.Spot
    private let delay: Double
    private let model: NutrientModel

    init(_ spot: MoleculeDriftLayout.Spot, delay: Double) {
        self.spot = spot
        self.delay = delay
        model = NutrientModel(NutrientStructures.drawing(for: spot.key), in: spot.size)
    }

    func draw(_ moment: NutrientStage.Moment, ink: NutrientInk, strength: Double, in canvas: GraphicsContext) {
        let drawn: Double = moment.complete ? 1 : Self.eased((moment.time - delay) / 1.3)
        guard drawn > 0 else { return }
        var context = canvas
        let place = centre(moment)
        context.translateBy(x: place.x, y: place.y)
        context.rotate(by: .radians(angle(moment.time)))
        context.opacity = spot.opacity <= NutrientFieldLayout.faintest ? spot.opacity : spot.opacity * strength
        model.draw(ink, time: moment.time, drawn: drawn, in: context)
    }

    /// Two slow waves that never line up, and a little of the scroll: what is far stays behind.
    private func centre(_ moment: NutrientStage.Moment) -> CGPoint {
        let reach: Double = spot.depth.reach
        let turn: Double = spot.phase * 2 * .pi
        let x: Double = (sin(moment.time * 2 * .pi / (17 + spot.phase * 9) + turn) - sin(turn)) / 2
        let y: Double = (cos(moment.time * 2 * .pi / (21 + spot.phase * 11) + turn) - cos(turn)) / 2
        let behind: Double = Double(2 - spot.depth.rawValue) * 0.03
        return CGPoint(x: Double(spot.center.x) + x * reach, y: Double(spot.center.y) + y * reach + moment.scroll * behind)
    }

    private func angle(_ time: Double) -> Double {
        let turn: Double = spot.phase * 2 * .pi
        return spot.tilt + (sin(time * 2 * .pi / (25 + spot.phase * 12) + turn) - sin(turn)) / 2 * spot.sway
    }

    private static func eased(_ t: Double) -> Double {
        let x = min(1, max(0, t))
        return x * x * (3 - 2 * x)
    }
}
