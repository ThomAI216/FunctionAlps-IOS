import SwiftUI

/// The moving colour behind a card of an "About <signal>" page, in the colour of what the card is about.
struct AboutGround: View {
    let theme: SignalTheme
    @State private var drift = false
    @State private var onScreen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private var moving: Bool { onScreen && !reduceMotion && scenePhase == .active }

    var body: some View {
        let ground = theme.ground
        LinearGradient(stops: Self.stops(ground), startPoint: UnitPoint(x: 0.45, y: 0), endPoint: UnitPoint(x: 0.55, y: 1))
            .overlay {
                GeometryReader { geo in
                    spot(ground.light, alpha: 0.34, x: 0.88, y: 0.9, way: 1, size: geo.size)
                    spot(ground.breath, alpha: 0.5, x: 0.1, y: 0.1, way: -1, size: geo.size)
                }
            }
            .clipped()
            .modifier(OnScreenModifier(visible: $onScreen))
            .onDisappear { onScreen = false }
            .onChange(of: moving) { _, now in
                withAnimation(now ? .easeInOut(duration: 15).repeatForever(autoreverses: true) : .linear(duration: 0.2)) { drift = now }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private static func stops(_ ground: SignalTheme.Ground) -> [Gradient.Stop] {
        zip(ground.base, [0, ground.middle, ground.late, 1]).map { Gradient.Stop(color: Color(hex: $0), location: CGFloat($1)) }
    }

    private func spot(_ color: UInt32, alpha: Double, x: CGFloat, y: CGFloat, way: CGFloat, size: CGSize) -> some View {
        let move: CGFloat = (drift ? 0.05 : -0.03) * way
        return EllipticalGradient(colors: [Color(hex: color, opacity: alpha), Color(hex: color, opacity: 0)], center: .center)
            .frame(width: size.width * 0.96, height: size.height * 0.88)
            .scaleEffect(drift ? 1.08 : 1)
            .position(x: size.width * (x + move), y: size.height * (y + move))
    }
}

/// A coloured card of the page: white words on its ground.
struct AboutCard<Content: View>: View {
    let theme: SignalTheme
    /// A signal at a known level stands on Home's colour for that level instead.
    var signal: SignalKind? = nil
    var level: Double? = nil
    var padding: CGFloat = 22
    /// Fills the height it is offered, so cards side by side end together.
    var fills = false
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: fills ? .infinity : nil, alignment: .topLeading)
            .foregroundStyle(Color.white)
            .background {
                if let signal, let level { AboutSignalGround(kind: signal, score: level) } else { AboutGround(theme: theme) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
    }
}
