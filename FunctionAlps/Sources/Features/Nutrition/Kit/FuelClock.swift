import SwiftUI

// Five instruments in a row, three quality cards, three curves over their drawings: one clock for the card or the block that holds them,
// asleep as soon as it leaves the screen.

/// The time the small drawings of one card move on.
@MainActor
@Observable
final class FuelClock {
    fileprivate(set) var now = Date()
}

extension View {
    /// On a card or a block with several moving drawings: they share one clock. Inside another one it changes nothing.
    func fuelClock() -> some View { modifier(FuelClockModifier()) }
}

private struct FuelClockModifier: ViewModifier {
    @State private var clock = FuelClock()
    @State private var onScreen = false
    @Environment(FuelClock.self) private var outer: FuelClock?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        if outer != nil {
            content
        } else {
            content
                .environment(clock)
                .background {
                    TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduceMotion || !onScreen || scenePhase != .active)) { timeline in
                        Color.clear.onChange(of: timeline.date) { _, now in clock.now = now }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
                .modifier(OnScreenModifier(visible: $onScreen))
                .onDisappear { onScreen = false }
        }
    }
}

/// The frames of one drawing: on the clock around it when there is one, else on its own. Only the drawing is made again, never its card.
struct FuelFrames<Drawing: View>: View {
    /// On screen, in the foreground, and motion is welcome.
    let moving: Bool
    @ViewBuilder let drawing: (Date) -> Drawing
    @Environment(FuelClock.self) private var clock: FuelClock?

    var body: some View {
        if let clock {
            drawing(moving ? clock.now : Date())
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !moving)) { drawing($0.date) }
        }
    }
}
