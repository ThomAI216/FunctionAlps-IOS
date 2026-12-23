import SwiftUI

/// The top of a supplement page: the pill comes in, tilted up to the right, opens, and lets its molecules out; they settle and
/// float as on a micronutrient page while the two halves rest dimly at the edges. It takes the room a `MoleculeDrift` takes.
/// Decorative: hidden from VoiceOver, never in the way of a touch, open and still with Reduce Motion.
struct PillOpeningView: View {
    /// `.supplements` for all of them, `.inside` for one.
    let cast: MoleculeDriftCast
    var zone: CGFloat = 300
    var titleLines = 1
    @Environment(\.dynamicTypeSize) private var typeSize

    private var large: Bool { typeSize.isAccessibilitySize }
    private var above: CGFloat { large ? 0 : 52 + CGFloat(titleLines) * 44 }
    private var below: CGFloat { large ? 0 : 50 }

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: large ? min(zone, 210) : zone)
            .overlay {
                GeometryReader { geo in
                    PillOpeningField(cast: cast,
                                     field: MoleculeDrift.field(geo.size, above: above, below: below, titleLines: titleLines, large: large))
                }
                .padding(.horizontal, -20)
                .padding(.top, -above)
                .padding(.bottom, -below)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct PillOpeningField: View {
    let cast: MoleculeDriftCast
    let field: MoleculeDriftLayout.Field
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var appeared = false
    @State private var onScreen = false
    @State private var stage = MoleculeStage()
    @State private var pill = PillStage()

    private var rests: Bool { reduceMotion || !appeared || !onScreen || scenePhase != .active }

    var body: some View {
        let figures = stage.figures(cast, in: field)
        let drawing = pill.drawing(field)
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: rests)) { timeline in
            let moment = reduceMotion ? MoleculeStage.Moment.still : stage.moment(timeline.date)
            let clock: Double = moment.complete ? PillOpening.settled(figures.count) : PillOpening.clock(moment.time, pace: pill.pace)
            Canvas { context, _ in
                drawing.draw(clock, time: moment.time, in: context)
                for (index, figure) in figures.enumerated() {
                    figure.draw(moment, leaving: drawing.pill, index: index, clock: clock, in: context)
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.frame(in: .global).minY
        } action: { top in
            stage.scrolled(to: top)
        }
        .modifier(OnScreenModifier(visible: $onScreen))
        .onAppear {
            appeared = true
            pill.plays()
        }
        .onDisappear { appeared = false }
    }
}

/// How this page's pill plays, and its drawing for one size. The whole arrival is for the first page of a session.
@MainActor
private final class PillStage {
    private static var played = false

    let pace: PillOpening.Pace

    init() { pace = Self.played ? .brief : .full }

    /// Said once the pill is really on screen: SwiftUI may build a page it never shows.
    func plays() { Self.played = true }

    private var made: (field: MoleculeDriftLayout.Field, drawing: PillDrawing)?

    func drawing(_ field: MoleculeDriftLayout.Field) -> PillDrawing {
        if let made, made.field == field { return made.drawing }
        let drawing = PillDrawing(PillOpening(field: field.size, clear: field.clear))
        made = (field, drawing)
        return drawing
    }
}

/// The pill in white lines: two halves of glass, each with its rim, and the grains. Grains of one strength go into one path, so a
/// frame costs a handful of fills.
struct PillDrawing {
    let pill: PillOpening
    private let grains: [PillOpening.Grain]

    init(_ pill: PillOpening) {
        self.pill = pill
        grains = pill.grains
    }

    /// `light`: 0 to 1 along the pill, a light that passes through the grains while something is being looked for.
    func draw(_ clock: Double, time: Double, light: Double? = nil, in context: GraphicsContext) {
        guard pill.length > 60 else { return }
        let pose = pill.pose(clock, time: time)
        var strengths = [Path](repeating: Path(), count: 9)
        for grain in grains {
            let speck = pill.speck(grain, pose, time: time)
            var strength: Double = speck.alpha
            if let light {
                let near: Double = max(0, 1 - abs(grain.x / pill.length + 0.5 - light) / 0.26)
                strength = 0.2 + 0.78 * near * near
            }
            guard strength > 0.03 else { continue }
            let step = min(8, max(1, Int((strength * 8).rounded())))
            let r = speck.radius
            strengths[step].addEllipse(in: CGRect(x: Double(speck.point.x) - r, y: Double(speck.point.y) - r, width: r * 2, height: r * 2))
        }
        for (step, path) in strengths.enumerated() where !path.isEmpty {
            context.fill(path, with: .color(.white.opacity(Double(step) / 8)))
        }
        let open = PillOpening.clamp(PillOpening.parted(clock) * 2.2)
        for side in PillOpening.Side.allCases { half(side, open: open, pose, in: context) }
    }

    /// The two shells alone, for a small one.
    func outline(in context: GraphicsContext) {
        let pose = pill.pose(PillOpening.closed, time: 0)
        for side in PillOpening.Side.allCases { half(side, open: 0, pose, in: context) }
    }

    private func half(_ side: PillOpening.Side, open: Double, _ pose: PillOpening.Pose, in canvas: GraphicsContext) {
        let half = pose.half(side), at = pose.arrival, way = side.rawValue
        let strength: Double = half.opacity * at.opacity
        guard strength > 0.01 else { return }
        var context = canvas
        context.translateBy(x: pose.origin.x, y: pose.origin.y)
        context.rotate(by: .radians(at.tilt))
        context.scaleBy(x: at.scale * (1 - pose.squeeze), y: at.scale * (1 + pose.squeeze * 0.6))
        let middle: Double = way * pill.length / 4
        context.translateBy(x: middle + half.shift, y: 0)
        context.rotate(by: .radians(half.turn + pose.sway(side)))
        context.translateBy(x: -middle, y: 0)

        let r = pill.radius
        let shell = shell(way)
        let glass = Gradient(stops: [.init(color: .white.opacity(0.16 * strength), location: 0), .init(color: .white.opacity(0.03 * strength), location: 0.45),
                                     .init(color: .white.opacity(0.1 * strength), location: 1)])
        context.fill(shell, with: .linearGradient(glass, startPoint: CGPoint(x: 0, y: -r), endPoint: CGPoint(x: 0, y: r)))
        context.stroke(shell, with: .color(.white.opacity(strength)), lineWidth: 1.5)
        context.stroke(rim(at: 0, front: true), with: .color(.white.opacity(strength * (0.42 + 0.5 * open))), lineWidth: 1)
        if open > 0.01 {
            // We look a little into the upper half; the far rim of the other one shines through its glass.
            let far: Double = side == .right ? 0.75 : 0.3
            context.stroke(rim(at: 0, front: false), with: .color(.white.opacity(strength * open * far)), lineWidth: 1)
        }
        if side == .right { context.stroke(rim(at: r * 0.3, front: true), with: .color(.white.opacity(strength * 0.22)), lineWidth: 1) }
        context.stroke(shine(way), with: .color(.white.opacity(strength * 0.32)), lineWidth: 1.1)
    }

    /// Open at the cut, round at the end.
    private func shell(_ way: Double) -> Path {
        let r = pill.radius, end: Double = way * (pill.length / 2 - r)
        var path = Path()
        path.move(to: CGPoint(x: 0, y: -r))
        path.addLine(to: CGPoint(x: end, y: -r))
        path.addArc(center: CGPoint(x: end, y: 0), radius: r, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: way < 0)
        path.addLine(to: CGPoint(x: 0, y: r))
        return path
    }

    /// Half of the round edge of the opening, seen from the side: an ellipse in two quarter curves.
    private func rim(at x: Double, front: Bool) -> Path {
        let r = pill.radius, wide: Double = r * 0.26 * (front ? 1 : -1), k = 0.5523
        var path = Path()
        path.move(to: CGPoint(x: x, y: -r))
        path.addCurve(to: CGPoint(x: x + wide, y: 0), control1: CGPoint(x: x + wide * k, y: -r), control2: CGPoint(x: x + wide, y: -r * k))
        path.addCurve(to: CGPoint(x: x, y: r), control1: CGPoint(x: x + wide, y: r * k), control2: CGPoint(x: x + wide * k, y: r))
        return path
    }

    /// The line of light along the top of the glass.
    private func shine(_ way: Double) -> Path {
        let r = pill.radius, half = pill.length / 2, up = -r * 0.7
        var path = Path()
        path.move(to: CGPoint(x: way * r * 0.75, y: up))
        path.addLine(to: CGPoint(x: way * (half - r), y: up))
        path.addArc(center: CGPoint(x: way * (half - r), y: 0), radius: r * 0.7, startAngle: .degrees(-90), endAngle: .degrees(way > 0 ? -20 : -160), clockwise: way < 0)
        return path
    }
}

/// The closed pill, large, cropped and quiet behind the words of a card: the one that opens on the page behind it.
struct PillBackdrop: View {
    var strength: Double = 0.55
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false

    var body: some View {
        GeometryReader { geo in
            let drawing = PillDrawing(PillOpening(center: CGPoint(x: geo.size.width * 0.8, y: geo.size.height * 0.41), length: Double(geo.size.width) * 1.02))
            TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduceMotion || !onScreen || scenePhase != .active)) { timeline in
                let time: Double = reduceMotion ? 1 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
                Canvas { context, _ in drawing.draw(PillOpening.closed, time: time, in: context) }
            }
        }
        // The words stand on the left: the glass fades towards them.
        .mask {
            LinearGradient(stops: [.init(color: .white.opacity(0.12), location: 0.15), .init(color: .white, location: 0.82)], startPoint: .leading, endPoint: .trailing)
        }
        .opacity(strength)
        .modifier(OnScreenModifier(visible: $onScreen))
        .onDisappear { onScreen = false }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The closed pill with a light that wanders through it: something is being looked for.
struct PillSearching: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false

    var body: some View {
        GeometryReader { geo in
            let length: Double = min(Double(geo.size.width) * 0.86, Double(geo.size.height) * 1.5)
            let drawing = PillDrawing(PillOpening(center: CGPoint(x: geo.size.width / 2, y: geo.size.height / 2), length: length))
            TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: reduceMotion || !onScreen || scenePhase != .active)) { timeline in
                let time: Double = reduceMotion ? 1.9 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
                let light: Double = (time * 0.3).truncatingRemainder(dividingBy: 1.5) - 0.25
                Canvas { context, _ in drawing.draw(PillOpening.closed, time: time, light: light, in: context) }
            }
        }
        .modifier(OnScreenModifier(visible: $onScreen))
        .onDisappear { onScreen = false }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
