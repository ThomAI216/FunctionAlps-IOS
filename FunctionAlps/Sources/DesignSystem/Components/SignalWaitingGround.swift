import SwiftUI

/// The ground of a card that waits for its answer: soft grey, its own colour spreading from one corner, breathing slowly.
struct SignalWaitingGround: View {
    let kind: SignalKind
    var dark = false
    /// A page's own glass instead of the grey, where the ground behind may show through.
    var pane: Color? = nil
    /// How much of the signal's colour spreads, 1 = all of it.
    var strength: Double = 1

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false

    var body: some View {
        let hint = SignalPalette.hint(kind)
        let alpha: Double = hint.alpha * strength
        let grey: [Color] = dark ? [Color(hex: 0x2B3035), Color(hex: 0x191C20)] : [Color(hex: 0xE9ECE8), Color(hex: 0xCBD3CD)]
        let colors: [Color] = pane.map { [$0, $0] } ?? grey
        LinearGradient(colors: colors, startPoint: UnitPoint(x: 0.37, y: 0), endPoint: UnitPoint(x: 0.63, y: 1))
            .overlay {
                GeometryReader { geo in
                    let tint = Color(hint.color)
                    EllipticalGradient(colors: [tint.opacity(alpha), tint.opacity(alpha * 0.45), tint.opacity(0)], center: .center)
                        .frame(width: geo.size.width * 1.9, height: geo.size.height * 1.8)
                        .position(x: geo.size.width * 0.9, y: geo.size.height)
                    EllipticalGradient(colors: [tint.opacity(alpha * 0.4), tint.opacity(0)], center: .center)
                        .frame(width: geo.size.width * 1.1, height: geo.size.height)
                        .position(x: 0, y: 0)
                }
            }
            .overlay {
                TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: reduceMotion || !visible || scenePhase != .active)) { timeline in
                    let phase: Double = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.6) / 3.6
                    let breath: Double = reduceMotion ? 0 : (1 - cos(phase * 2 * Double.pi)) / 2
                    Color.white.opacity(breath * (dark ? 0.045 : 0.2))
                }
            }
            .clipped()
            // Clipping hides the glows that spill over, but they would still take the touches of the card above.
            .allowsHitTesting(false)
            .onAppear { visible = true }
            .onDisappear { visible = false }
            .accessibilityHidden(true)
    }
}
