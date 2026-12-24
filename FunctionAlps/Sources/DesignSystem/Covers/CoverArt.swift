import SwiftUI

/// How a drawing gives way to the words: opaque, then faint, along a direction. Plain numbers, so it crosses any thread.
struct CoverFade: Equatable, Sendable {
    struct Mark: Equatable, Sendable {
        let place: Double
        let ink: Double
    }

    let marks: [Mark]
    var fromX: Double = 0.5
    var fromY: Double = 0
    var toX: Double = 0.5
    var toY: Double = 1

    @MainActor var mask: LinearGradient {
        let stops: [Gradient.Stop] = marks.map { Gradient.Stop(color: Color.black.opacity($0.ink), location: CGFloat($0.place)) }
        return LinearGradient(stops: stops, startPoint: UnitPoint(x: CGFloat(fromX), y: CGFloat(fromY)), endPoint: UnitPoint(x: CGFloat(toX), y: CGFloat(toY)))
    }

    private static func foot(_ solid: Double, _ faint: Double, _ rest: Double) -> CoverFade {
        CoverFade(marks: [Mark(place: solid, ink: 1), Mark(place: faint, ink: rest)])
    }

    /// A wide card with its title at the foot.
    static let card = foot(0.56, 0.8, 0.12)
    /// A small upright card.
    static let read = foot(0.52, 0.78, 0.14)
    /// The lesson of now: more words, less drawing.
    static let lesson = foot(0.42, 0.56, 0.08)
    /// A track: the words stand at the lower left, the drawing at the upper right.
    static let track = CoverFade(marks: [Mark(place: 0.46, ink: 1), Mark(place: 0.76, ink: 0.1)], fromX: 0.64, fromY: -0.27, toX: 0.36, toY: 1.27)
    /// The top of a page: nothing under the clock and the way back, nothing under the title.
    static let page = CoverFade(marks: [Mark(place: 0.12, ink: 0), Mark(place: 0.26, ink: 1), Mark(place: 0.56, ink: 1), Mark(place: 0.72, ink: 0.1)])
    /// The top of an article: the picture goes on further down, so its drawing sits higher.
    static let article = CoverFade(marks: [Mark(place: 0.05, ink: 0), Mark(place: 0.16, ink: 1), Mark(place: 0.52, ink: 1), Mark(place: 0.66, ink: 0.1)])
}

/// One of the covers' drawings. It fills its frame, says nothing to VoiceOver, takes no touches, and rests with Reduce Motion, in
/// the background and while it is scrolled away, up, down or sideways.
struct CoverArt: View {
    let kind: CoverArtKind
    var place = CoverPlace()
    var tint: Color = .white
    var fade: CoverFade? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = true

    private var paused: Bool { reduceMotion || !onScreen || scenePhase == .background }

    var body: some View {
        faded
            .modifier(CoverOnScreen(visible: $onScreen))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var faded: some View {
        if let fade {
            moving.mask { fade.mask }
        } else {
            moving
        }
    }

    private var moving: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: paused)) { timeline in
            canvas(at: reduceMotion ? FineArt.restingTime : timeline.date.timeIntervalSinceReferenceDate)
        }
    }

    private func canvas(at t: Double) -> some View {
        let kind = self.kind
        let place = self.place
        let tint = self.tint
        return Canvas { context, size in
            guard size.width > 1, size.height > 1 else { return }
            CoverScene.draw(kind, CoverPen(context: context, tint: tint, size: size, t: t, place: place))
        }
    }
}

/// The colours a cover stands on: a run of colour, a soft light behind the drawing, two breaths of colour that drift, and a shade
/// under the words. White words hold 4.5:1 anywhere on it (`CoverThemeTests`).
struct CoverGround: View {
    /// How strong its lights and its shade are, and which way the colour runs.
    struct Lighting: Equatable, Sendable {
        let lamp: Double
        let corner: Double
        let breathing: Double
        let shade: Double
        let from: UnitPoint
        let to: UnitPoint

        static let cover = Lighting(lamp: CoverTheme.Ground.lamp, corner: CoverTheme.Ground.corner, breathing: CoverTheme.Ground.breathing,
                                    shade: CoverTheme.Ground.shade, from: UnitPoint(x: 0.4, y: 0), to: UnitPoint(x: 0.6, y: 1))
        /// An action's card: calmer, the words stand all over it.
        static let card = Lighting(lamp: 0.08, corner: 0.05, breathing: CoverTheme.Ground.breathing, shade: 0.04,
                                   from: UnitPoint(x: 0.16, y: 0), to: UnitPoint(x: 0.84, y: 1))
    }

    let theme: CoverTheme
    var lamp = UnitPoint(x: 0.5, y: 0.4)
    var lighting: Lighting = .cover

    @State private var drift = false
    @State private var onScreen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private var moving: Bool { onScreen && !reduceMotion && scenePhase != .background }

    var body: some View {
        let ground = theme.ground
        LinearGradient(stops: Self.base(ground), startPoint: lighting.from, endPoint: lighting.to)
            .overlay { LinearGradient(stops: shade, startPoint: .top, endPoint: .bottom) }
            .overlay {
                GeometryReader { geo in lights(ground, size: geo.size) }
            }
            .clipped()
            .modifier(CoverOnScreen(visible: $onScreen))
            .onDisappear { onScreen = false }
            .onChange(of: moving) { _, now in
                withAnimation(now ? .easeInOut(duration: 21).repeatForever(autoreverses: true) : .linear(duration: 0.2)) { drift = now }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private static func base(_ ground: CoverTheme.Ground) -> [Gradient.Stop] {
        zip(ground.base, CoverTheme.Ground.stops).map { Gradient.Stop(color: Color(hex: $0), location: CGFloat($1)) }
    }

    private var shade: [Gradient.Stop] { [
        .init(color: Color(hex: CoverTheme.Ground.shadeColor, opacity: 0), location: CGFloat(CoverTheme.Ground.shadeFrom)),
        .init(color: Color(hex: CoverTheme.Ground.shadeColor, opacity: lighting.shade), location: 1),
    ] }

    @ViewBuilder
    private func lights(_ ground: CoverTheme.Ground, size: CGSize) -> some View {
        glow(ground.light, lighting.lamp, width: size.width * 1.24, height: size.height * 1.04)
            .position(x: size.width * lamp.x, y: size.height * lamp.y)
        glow(ground.breath, lighting.breathing, width: size.width * 1.08, height: size.height)
            .scaleEffect(drift ? 1.08 : 1)
            .position(x: size.width * (drift ? 0.1 : 0.03), y: size.height * (drift ? 0.14 : 0.08))
        glow(ground.light, lighting.corner, width: size.width, height: size.height * 0.92)
            .scaleEffect(drift ? 1.08 : 1)
            .position(x: size.width * (drift ? 0.96 : 0.89), y: size.height * (drift ? 0.1 : 0.04))
    }

    private func glow(_ color: UInt32, _ alpha: Double, width: CGFloat, height: CGFloat) -> some View {
        EllipticalGradient(colors: [Color(hex: color, opacity: alpha), Color(hex: color, opacity: 0)], center: .center)
            .frame(width: width, height: height)
    }
}

/// Says whether a cover is near the screen, sideways too: the rows of covers scroll left and right. Like `OnScreenModifier` it gives its
/// last answer again when the page comes back, or the cover would stay still there (docs/LIVING_GROUND.md).
struct CoverOnScreen: ViewModifier {
    @Binding var visible: Bool
    /// The last answer; nil before the first.
    @State private var last: Bool?

    func body(content: Content) -> some View {
        content.onGeometryChange(for: Bool.self) { proxy in
            let frame = proxy.frame(in: .global)
            let across = frame.maxX > -30 && frame.minX < 480
            return across && frame.maxY > -40 && frame.minY < 1100
        } action: { near in
            last = near
            visible = near
        }
        .onAppear { if let last { visible = last } }
    }
}
