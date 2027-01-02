import SwiftUI

extension MoleculeDriftLayout.Field {
    /// The field at the top of a supplement page: `above` reaches up beside the title, `below` down beside the number.
    static func top(_ size: CGSize, above: CGFloat, below: CGFloat, titleLines: Int, large: Bool) -> MoleculeDriftLayout.Field {
        let clear = CGRect(x: 4, y: above, width: max(0, size.width - 8), height: max(0, size.height - above - below))
        let title = CGRect(x: 0, y: above - CGFloat(titleLines) * 44 - 8, width: size.width * (titleLines > 1 ? 0.86 : 0.8), height: CGFloat(titleLines) * 44 + 4)
        let back = CGRect(x: 0, y: 0, width: size.width * 0.55, height: 44)
        let number = CGRect(x: 0, y: size.height - below + 6, width: size.width * 0.6, height: below)
        return MoleculeDriftLayout.Field(size: size, clear: clear, words: large ? [] : [back, title, number])
    }
}

/// What the molecules of a supplement page keep between two frames: their figures, ready to stroke, their own clock and the scroll. Not
/// observed: the timeline reads it. The micronutrient pages have their own (`NutrientFieldView`).
@MainActor
final class MoleculeStage {
    struct Moment {
        /// Seconds this field has been moving.
        let time: Double
        /// How far the page has scrolled, softened.
        let scroll: Double
        var complete = false
        static let still = Moment(time: 0, scroll: 0, complete: true)
    }

    private var made: (cast: MoleculeDriftCast, field: MoleculeDriftLayout.Field, figures: [MoleculeFigure])?
    private var time: Double = 0
    private var last: Date?
    private var first: CGFloat?
    private var target: Double = 0
    private var scroll: Double = 0

    func figures(_ cast: MoleculeDriftCast, in field: MoleculeDriftLayout.Field) -> [MoleculeFigure] {
        if let made, made.cast == cast, made.field == field { return made.figures }
        let main = MoleculeDriftLayout.arrange(cast.items, in: field)
        let spots = main + MoleculeDriftLayout.sprinkle(cast.crowd, among: main, in: field)
        let wait: Double = min(0.26, 3.2 / Double(max(1, spots.count)))
        let figures = spots.enumerated().map { MoleculeFigure($0.element, delay: 0.15 + Double($0.offset) * wait) }
        made = (cast, field, figures)
        return figures
    }

    /// A field that was paused goes on from where it was: a long gap counts as one frame.
    func moment(_ date: Date) -> Moment {
        if let last { time += min(0.1, max(0, date.timeIntervalSince(last))) }
        last = date
        scroll += (target - scroll) * 0.3
        return Moment(time: time, scroll: scroll)
    }

    func scrolled(to top: CGFloat) {
        let start = first ?? top
        first = start
        target = min(400, max(-60, Double(start - top)))
    }
}

/// One molecule or element, its lines around its own centre.
struct MoleculeFigure {
    private struct Line {
        let path: Path
        let width: CGFloat
    }

    private let spot: MoleculeDriftLayout.Spot
    private let delay: Double
    private let lines: [Line]
    /// The letters and wedges of a molecule, the ground of an element's tile.
    private let fill: Path
    private let element: (symbol: String, number: Int)?
    /// The atom letters of a skeleton, where it is large enough for them.
    private var signs: [(text: String, point: CGPoint)] = []
    private var signSize: CGFloat = 0

    init(_ spot: MoleculeDriftLayout.Spot, delay: Double) {
        self.spot = spot
        self.delay = delay
        let rect = CGRect(x: -spot.size.width / 2, y: -spot.size.height / 2, width: spot.size.width, height: spot.size.height)
        element = NutrientCatalog.elements[spot.key]
        if element != nil {
            let corner: CGFloat = spot.size.width * 0.24
            fill = Path(roundedRect: rect, cornerRadius: corner, style: .continuous)
            lines = [Line(path: fill, width: spot.depth == .far ? 0.9 : 1.2)]
        } else if let data = MoleculeData.of(spot.key) {
            let scale = MoleculeView.scale(data.bounds, in: spot.size)
            fill = MoleculeShape(d: data.fill, bounds: data.bounds).path(in: rect)
            lines = data.strokes.map { stroke in
                Line(path: MoleculeShape(d: stroke.d, bounds: data.bounds).path(in: rect), width: max(0.9, CGFloat(stroke.w) * scale * 1.2))
            }
        } else if let skeleton = NutrientStructures.skeletons[spot.key] {
            let fit = NutrientSkeletonFit(skeleton, in: rect)
            fill = fit.wedges
            lines = [Line(path: fit.lines, width: fit.lineWidth)]
            if fit.letters {
                signs = skeleton.signs.map { ($0.text, fit.at($0.point)) }
                signSize = fit.letterSize
            }
        } else {
            fill = Path()
            lines = []
        }
    }

    func draw(_ moment: MoleculeStage.Moment, in canvas: GraphicsContext) {
        let drawn: Double = moment.complete ? 1 : Self.eased((moment.time - delay) / 1.6)
        guard drawn > 0 else { return }
        var context = canvas
        let place = centre(moment)
        context.translateBy(x: place.x, y: place.y)
        context.rotate(by: .radians(angle(moment.time)))
        context.opacity *= spot.opacity
        draw(drawn, in: context)
    }

    /// The same figure where somebody else puts it, lines only, with a soft light around it while it is bright (Food's ground).
    func draw(at place: CGPoint, angle: Double, opacity: Double, glow: Double, ink: Color, in canvas: GraphicsContext) {
        var context = canvas
        context.translateBy(x: place.x, y: place.y)
        context.rotate(by: .radians(angle))
        for line in lines {
            if glow > 0.02 {
                for (wider, share) in [(4, 0.2), (9, 0.13), (15, 0.08)] as [(CGFloat, Double)] {
                    context.stroke(line.path, with: .color(ink.opacity(glow * share)), style: StrokeStyle(lineWidth: line.width + wider, lineCap: .round, lineJoin: .round))
                }
            }
            context.stroke(line.path, with: .color(ink.opacity(opacity)), style: StrokeStyle(lineWidth: line.width, lineCap: .round, lineJoin: .round))
        }
        context.fill(fill, with: .color(ink.opacity(opacity)))
    }

    /// The same figure on its way out of the pill: number `index`, `clock` on the pill's own time.
    func draw(_ moment: MoleculeStage.Moment, leaving pill: PillOpening, index: Int, clock: Double, in canvas: GraphicsContext) {
        let chance = PillOpening.scatter(index * 13 + 4)
        guard let flight = pill.flight(index, to: centre(moment), opacity: spot.opacity, chance: chance, clock) else { return }
        var context = canvas
        context.translateBy(x: flight.point.x, y: flight.point.y)
        context.opacity = flight.opacity
        if flight.bead > 0 {
            context.fill(Path(ellipseIn: CGRect(x: -3.4, y: -3.4, width: 6.8, height: 6.8)), with: .color(.white.opacity(flight.bead)))
        }
        guard flight.drawn > 0 else { return }
        context.rotate(by: .radians(angle(moment.time) + flight.turn))
        context.scaleBy(x: flight.scale, y: flight.scale)
        draw(flight.drawn, in: context)
    }

    private func draw(_ drawn: Double, in context: GraphicsContext) {
        for line in lines {
            let path = drawn < 1 ? line.path.trimmedPath(from: 0, to: CGFloat(drawn)) : line.path
            context.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: line.width, lineCap: .round, lineJoin: .round))
        }
        // Letters come once half the lines are there, as in `MoleculeView`.
        let letters: Double = max(0, drawn * 2 - 1)
        guard letters > 0 else { return }
        if let element {
            context.fill(fill, with: .color(.white.opacity(0.1 * letters)))
            write(element, strength: letters, in: context)
        } else {
            context.fill(fill, with: .color(.white.opacity(letters)))
            for sign in signs {
                context.draw(Text(verbatim: sign.text).font(.system(size: signSize)).foregroundStyle(Color.white.opacity(letters)), at: sign.point, anchor: .center)
            }
        }
    }

    private func write(_ element: (symbol: String, number: Int), strength: Double, in context: GraphicsContext) {
        let k: CGFloat = spot.size.width / 76
        let symbol: Text = Text(verbatim: element.symbol).font(.custom("DMSerifDisplay-Regular", fixedSize: 34 * k)).foregroundStyle(Color.white.opacity(strength))
        context.draw(symbol, at: CGPoint(x: 0, y: 4 * k), anchor: .center)
        let number: Text = Text(verbatim: "\(element.number)").font(.system(size: max(7, 13 * k), weight: .medium)).foregroundStyle(Color.white.opacity(strength))
        context.draw(number, at: CGPoint(x: -spot.size.width / 2 + 9 * k, y: -spot.size.height / 2 + 7 * k), anchor: .topLeading)
    }

    /// Two slow waves that never line up, and a little of the scroll: what is far stays behind.
    private func centre(_ moment: MoleculeStage.Moment) -> CGPoint {
        let reach: Double = spot.depth.reach
        let turn: Double = spot.phase * 2 * .pi
        // Each wave starts at rest, so the drawing-in begins at the place the layout gave.
        let x: Double = (sin(moment.time * 2 * .pi / (19 + spot.phase * 9) + turn) - sin(turn)) / 2
        let y: Double = (cos(moment.time * 2 * .pi / (23 + spot.phase * 11) + turn) - cos(turn)) / 2
        let behind: Double = Double(2 - spot.depth.rawValue) * 0.04 + 0.01
        return CGPoint(x: Double(spot.center.x) + x * reach, y: Double(spot.center.y) + y * reach + moment.scroll * behind)
    }

    private func angle(_ time: Double) -> Double {
        let turn: Double = spot.phase * 2 * .pi
        return spot.tilt + (sin(time * 2 * .pi / (27 + spot.phase * 12) + turn) - sin(turn)) / 2 * spot.sway
    }

    private static func eased(_ t: Double) -> Double {
        let x = min(1, max(0, t))
        return x * x * (3 - 2 * x)
    }
}
