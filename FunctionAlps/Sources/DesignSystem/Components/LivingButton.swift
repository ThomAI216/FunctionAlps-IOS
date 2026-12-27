import SwiftUI

// The app's buttons (owner, 2026-12-27): never green. White glass on a coloured ground, warm ink glass on cream, and in the main one of a
// page Orbi's own dots, moving. Which of the two drawings a button carries is left to chance, and changes from one use to the next.

/// The two drawings a main button can carry.
enum ButtonDots: CaseIterable, Equatable, Sendable {
    /// Orbi, larger than the button, behind its right end.
    case orb
    /// His ribbon, unrolled along the whole button.
    case wave

    static func any() -> ButtonDots { allCases.randomElement() ?? .orb }
}

/// The colour of the ground a button stands on: it tints the glass, the dots and the shadow.
struct ButtonTone: Equatable, Sendable {
    let tint: UInt32
    let deep: UInt32

    static let home = ButtonTone(tint: 0x7B68C8, deep: 0x1E1550)
    static let trends = ButtonTone(tint: 0x3F7FC4, deep: 0x0A1643)
    static let library = ButtonTone(tint: 0x3F8A55, deep: 0x031A15)
    static let food = ButtonTone(tint: 0xB4473A, deep: 0x4C0F1E)
    static let supplements = ButtonTone(tint: 0x1F8DB4, deep: 0x06324F)
    static let kitchen = ButtonTone(tint: 0x3F8A55, deep: 0x0C2A14)
    /// On a card with a colour of its own.
    static let neutral = ButtonTone(tint: 0x8A8574, deep: 0x1A1A16)

    static func on(_ page: LivingPage?) -> ButtonTone {
        guard let page else { return .neutral }
        switch page {
        case .home: return .home
        case .trends: return .trends
        case .library: return .library
        case .food: return .food
        }
    }

    /// The dots on white glass: between the two, dark enough to be seen.
    var dot: Color {
        let mixed = SignalRGB(hex: tint).mixed(with: SignalRGB(hex: deep), 0.38)
        return Color(mixed)
    }
}

/// The glass itself, without dots: what every other button stands on.
struct ButtonGlass: View {
    /// White on a coloured ground; warm ink on cream.
    var white = false
    var tone: ButtonTone = .neutral
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Capsule()
            .fill(LinearGradient(colors: layers, startPoint: .top, endPoint: .bottom))
            .overlay {
                Capsule().fill(EllipticalGradient(
                    colors: [glow, glow.opacity(0)], center: UnitPoint(x: 1, y: 1.1), startRadiusFraction: 0, endRadiusFraction: 0.72
                ))
            }
            .overlay {
                Capsule().strokeBorder(LinearGradient(colors: rim, startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
            }
            .shadow(color: Color(hex: white ? tone.deep : 0x1A1A16, opacity: white ? 0.42 : 0.26), radius: 10, y: 6)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var layers: [Color] {
        if white {
            if reduceTransparency { return [Color.white, Color(hex: 0xEFEDE8)] }
            return [Color.white.opacity(0.97), Color.white.opacity(0.84), Color.white.opacity(0.9)]
        }
        return [Color(hex: 0x3A3933), Color(hex: 0x23231F), Color(hex: 0x1A1A16)]
    }

    private var glow: Color { white ? Color(hex: tone.tint, opacity: 0.34) : Color(hex: 0x8A8574, opacity: 0.4) }

    private var rim: [Color] {
        white
            ? [Color.white, Color.white.opacity(0.4), Color.white.opacity(0.95)]
            : [Color.white.opacity(0.5), Color.white.opacity(0.08), Color.white.opacity(0.32)]
    }
}

/// The main button: the glass, and the dots moving in it. The label brings only its words (and a small sign).
struct LivingButtonStyle: ButtonStyle {
    var white = false
    var tone: ButtonTone = .neutral
    var height: CGFloat = 56
    /// What a finger gets, when the button is drawn smaller than that.
    var hitHeight: CGFloat = 0
    /// As wide as the page lets it; otherwise as wide as its words.
    var wide = true
    /// Kept free after the words, for the dots of a button as wide as its words.
    var room: CGFloat = 0

    func makeBody(configuration: Configuration) -> some View {
        LivingButtonFace(look: self, pressed: configuration.isPressed) { configuration.label }
    }
}

private struct LivingButtonFace<Label: View>: View {
    let look: LivingButtonStyle
    let pressed: Bool
    @ViewBuilder let label: Label

    @State private var dots = ButtonDots.any()
    @State private var words: CGFloat = 0
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        label
            .foregroundStyle(look.white ? HomeTheme.day.ink : Color.white)
            .onGeometryChange(for: CGFloat.self) { proxy in proxy.size.width } action: { width in words = width }
            .padding(.horizontal, 20).padding(.vertical, look.height < 48 ? 4 : 10)
            .padding(.trailing, look.room)
            .frame(maxWidth: look.wide ? CGFloat.infinity : nil, minHeight: look.height)
            .background {
                ButtonGlass(white: look.white, tone: look.tone)
                    .overlay {
                        ButtonDotsView(dots: dots, color: look.white ? look.tone.dot : FAColor.cream, words: words, room: look.room, press: pressed ? 1 : 0)
                            .clipShape(Capsule())
                    }
            }
            .scaleEffect(pressed ? 0.975 : 1)
            .animation(.spring(duration: 0.3), value: pressed)
            .frame(minHeight: look.hitHeight)
            .contentShape(Rectangle())
            // Another drawing for the next use of the app, changed while nobody looks.
            .onChange(of: scenePhase) { _, phase in if phase == .background { dots = ButtonDots.any() } }
    }
}

/// Orbi's dots inside a button. They rest off screen, in the background and with Reduce Motion.
private struct ButtonDotsView: View, Animatable {
    let dots: ButtonDots
    let color: Color
    /// The width of the words, which the dots leave free.
    let words: CGFloat
    let room: CGFloat
    /// 0…1: under the finger the wave rises.
    var press: Double

    nonisolated var animatableData: Double {
        get { press }
        set { press = newValue }
    }

    @State private var onScreen = true
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || !onScreen || scenePhase == .background)) { context in
            // Orbi's own clock, so the button and the orb in the bar move together.
            let t: Double = reduceMotion ? FAOrbMath.t0 : FAOrbMath.moment(context.date.timeIntervalSinceReferenceDate)
            Canvas { ctx, size in
                let space = ButtonDotsMath.Space(
                    width: Double(size.width), height: Double(size.height), words: Double(words), room: Double(room)
                )
                for dot in ButtonDotsMath.dots(dots, at: t, in: space, press: press) {
                    let rect = CGRect(x: dot.x - dot.r, y: dot.y - dot.r, width: dot.r * 2, height: dot.r * 2)
                    ctx.fill(Path(ellipseIn: rect), with: .color(color.opacity(dot.a)))
                }
            }
        }
        .modifier(OnScreenModifier(visible: $onScreen))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Where the dots stand at a moment, in the button's own points. Pure.
enum ButtonDotsMath {
    struct Dot: Equatable, Sendable {
        var x: Double, y: Double, r: Double, a: Double
    }

    struct Space: Equatable, Sendable {
        var width: Double
        var height: Double
        /// The words stand in the middle of what `room` leaves.
        var words: Double
        var room: Double = 0

        var wordsStart: Double { (width - room - words) / 2 }
        var wordsEnd: Double { (width - room + words) / 2 }
    }

    /// How strong the wave stays behind the words.
    static let behindWords: Double = 0.1

    static func dots(_ kind: ButtonDots, at t: Double, in space: Space, press: Double = 0) -> [Dot] {
        guard space.width > 0, space.height > 0 else { return [] }
        return switch kind {
        case .orb: orb(t, space, press)
        case .wave: wave(t, space, press)
        }
    }

    /// The very orb of the app, drawn large; only its upper half shows, and nothing of it on the words.
    private static func orb(_ t: Double, _ space: Space, _ press: Double) -> [Dot] {
        let h: Double = space.height
        let reach: Double = h * (1.12 + 0.06 * press)
        let cx: Double = space.width - h * 0.72
        let cy: Double = h * 0.86
        let scale: Double = reach / FAOrbMath.radius
        return FAOrbMath.ribbon(t: t).compactMap { p in
            let x: Double = cx + p.x * scale
            let y: Double = cy + p.y * scale
            let r: Double = p.r * scale * 0.92 * (1 + 0.25 * press)
            let clear: Double = smooth(space.wordsEnd, space.wordsEnd + h * 0.6, x)
            let fade: Double = 1 - 0.75 * min(1, max(0, p.w))
            return visible(Dot(x: x, y: y, r: r, a: p.a * fade * clear), space)
        }
    }

    /// The orb's ribbon laid out flat: seven strands, the same long and short waves.
    private static func wave(_ t: Double, _ space: Space, _ press: Double) -> [Dot] {
        let h: Double = space.height
        let count = max(2, Int((space.width / (h * 0.105)).rounded()))
        let rise: Double = 1.56 * (1 + 0.7 * press)
        var result: [Dot] = []
        result.reserveCapacity(7 * (count + 1))
        for lane in 0..<7 {
            let f: Double = Double(lane) / 6
            let edge: Double = abs(Double(lane) - 3) / 3
            for i in 0...count {
                let x: Double = Double(i) / Double(count) * space.width
                let b: Double = x / h * 0.62
                let long: Double = 0.16 * sin(b * 3 - t * 1.7 + f * 2.2)
                let short: Double = 0.07 * sin(b * 5 + t * 1.1)
                let e: Double = (f - 0.5) * 0.62 + (long + short) * rise
                let depth: Double = 0.5 + 0.5 * sin(b * 1.5 - t * 0.5 + f * 1.6)
                let before: Double = 1 - smooth(space.wordsStart - h * 0.55, space.wordsStart, x)
                let after: Double = smooth(space.wordsEnd, space.wordsEnd + h * 0.55, x)
                let clear: Double = max(before, after)
                let r: Double = h * (0.011 + 0.017 * depth) * (1 - 0.25 * edge) * (1 + 0.25 * press)
                let a: Double = (0.25 + 0.7 * depth) * (behindWords + (1 - behindWords) * clear)
                if let dot = visible(Dot(x: x, y: h * (0.56 - e * 0.78), r: r, a: a), space) { result.append(dot) }
            }
        }
        return result
    }

    private static func visible(_ dot: Dot, _ space: Space) -> Dot? {
        let inside: Bool = dot.x > -dot.r && dot.x < space.width + dot.r && dot.y > -dot.r && dot.y < space.height + dot.r
        return inside && dot.a > 0.02 ? dot : nil
    }

    static func smooth(_ from: Double, _ to: Double, _ x: Double) -> Double {
        let u: Double = min(1, max(0, (x - from) / (to - from)))
        return u * u * (3 - 2 * u)
    }
}

#Preview {
    VStack(spacing: 20) {
        Button("Scan dinner") {}.buttonStyle(LivingButtonStyle(white: true, tone: .food))
        Button("Photograph your fridge") {}.buttonStyle(LivingButtonStyle(white: true, tone: .kitchen, height: 48, wide: false, room: 26))
        Button("Save") {}.buttonStyle(LivingButtonStyle())
    }
    .padding()
    .background(FAColor.stone)
}
