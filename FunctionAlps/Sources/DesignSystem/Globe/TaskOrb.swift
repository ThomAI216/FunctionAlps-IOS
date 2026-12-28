import SwiftUI

extension TaskTones {
    static func on(_ look: FuelGround.Look) -> TaskTones {
        switch look {
        case .protein, .fattyAcids, .aminoAcids: .pink
        case .carbs, .night, .foodDay, .indigo, .mealEvening: .blue
        case .fat, .sun, .fatsFilm, .mealMorning: .gold
        case .vitamins, .micros, .violet: .violet
        case .sport, .focus, .carotenoids, .mealSnack: .orange
        case .drinks, .supplements, .minerals: .teal
        default: .green
        }
    }
}

/// The mark in front of something to do: loose dots, which weave when it is done. Decorative: the row around it says what is done in words.
struct TaskOrb: View {
    /// 0…1.
    let share: Double
    var rush: Double = 0
    var tones: TaskTones = .green
    var size: CGFloat = 40
    /// A small sign in the middle while it is not done.
    var symbol: String? = nil
    /// So that several under each other do not move as one.
    var seed: Double = 0

    @State private var onScreen = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    init(share: Double, rush: Double = 0, tones: TaskTones = .green, size: CGFloat = 40, symbol: String? = nil, seed: Double = 0) {
        self.share = share
        self.rush = rush
        self.tones = tones
        self.size = size
        self.symbol = symbol
        self.seed = seed
    }

    init(done: Bool, rush: Double = 0, tones: TaskTones = .green, size: CGFloat = 40, symbol: String? = nil, seed: Double = 0) {
        self.init(share: done ? 1 : 0, rush: rush, tones: tones, size: size, symbol: symbol, seed: seed)
    }

    var body: some View {
        TaskOrbDots(share: share, rush: rush, tones: tones, size: size, hole: symbol == nil ? 0 : 0.66, seed: seed,
                    still: reduceMotion, paused: reduceMotion || !onScreen || scenePhase != .active)
            .animation(reduceMotion ? .easeInOut(duration: 0.25) : .easeInOut(duration: 0.95), value: share)
            .overlay {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: size * 0.36))
                        .opacity(share < 1 ? 1 : 0)
                        .scaleEffect(share < 1 ? 1 : 0.6)
                        .animation(.easeOut(duration: 0.35), value: share < 1)
                }
            }
            .frame(width: size, height: size)
            .modifier(OnScreenModifier(visible: $onScreen))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The dots themselves. The share is animated, so they weave one after the other.
private struct TaskOrbDots: View, Animatable {
    var share: Double
    let rush: Double
    let tones: TaskTones
    let size: CGFloat
    let hole: Double
    let seed: Double
    let still: Bool
    let paused: Bool

    /// Loose dots go a little past the orb's own frame.
    private static let room: CGFloat = 1.5

    nonisolated var animatableData: Double {
        get { share }
        set { share = newValue }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { timeline in
            let clock: Double = still ? 1.4 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
            Canvas { context, canvas in draw(clock, in: &context, canvas: canvas) }
        }
        .frame(width: size * Self.room, height: size * Self.room)
    }

    private func draw(_ clock: Double, in context: inout GraphicsContext, canvas: CGSize) {
        let middle = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
        let reach: Double = Double(size) / 2, scale: Double = Double(size) / 48
        let loose = SignalRGB(hex: tones.calm).mixed(with: SignalRGB(hex: tones.near), rush), woven = SignalRGB(hex: tones.done)
        // Near its hour it breathes a soft light; done, it has none.
        let glow: Double = rush * (1 - FineMath.clamp(share)) * (still ? 0.6 : 0.5 + 0.5 * sin(clock * 2.1 + seed)) * 0.26
        if glow > 0.01 {
            let near = Color(SignalRGB(hex: tones.near))
            context.fill(Path(CGRect(origin: .zero, size: canvas)), with: .radialGradient(Gradient(colors: [near.opacity(glow), near.opacity(0)]), center: middle,
                                                                                        startRadius: 0, endRadius: canvas.width / 2))
        }
        for dot in TaskOrbMath.dots(clock: clock, share: share, rush: rush, seed: seed, hole: hole) {
            let r: Double = dot.radius * scale
            let box = CGRect(x: Double(middle.x) + dot.x * reach - r, y: Double(middle.y) + dot.y * reach - r, width: r * 2, height: r * 2)
            context.fill(Path(ellipseIn: box), with: .color(Color(loose.mixed(with: woven, dot.woven)).opacity(dot.alpha)))
        }
    }
}

#Preview {
    HStack(spacing: 30) {
        TaskOrb(done: false)
        TaskOrb(done: false, rush: 1, symbol: "figure.walk")
        TaskOrb(share: 0.6)
        TaskOrb(done: true)
    }
    .padding(40)
    .background(FuelGround(.green))
}
