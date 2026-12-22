import SwiftUI

/// The ground of a card that waits for its answer: soft grey, a hint of its own colour in one corner, breathing slowly.
struct SignalWaitingGround: View {
    let kind: SignalKind
    var dark = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false

    var body: some View {
        let hint = SignalPalette.hint(kind)
        let colors: [Color] = dark ? [Color(hex: 0x2B3035), Color(hex: 0x191C20)] : [Color(hex: 0xE9ECE8), Color(hex: 0xCBD3CD)]
        LinearGradient(colors: colors, startPoint: UnitPoint(x: 0.37, y: 0), endPoint: UnitPoint(x: 0.63, y: 1))
            .overlay {
                GeometryReader { geo in
                    EllipticalGradient(colors: [Color(hint.color).opacity(hint.alpha), Color(hint.color).opacity(0)], center: .center)
                        .frame(width: geo.size.width * 1.2, height: geo.size.height * 1.2)
                        .position(x: geo.size.width * 0.9, y: geo.size.height)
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
            .onAppear { visible = true }
            .onDisappear { visible = false }
            .accessibilityHidden(true)
    }
}
