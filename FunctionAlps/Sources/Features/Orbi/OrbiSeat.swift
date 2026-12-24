import SwiftUI

// One globe for the whole page. Each part of it leaves a seat; the globe goes from one to the next, so its points travel and never start again.

struct OrbiSeatKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

/// Where the globe stands now. There is one on the page at a time.
struct OrbiSeat: View {
    let size: CGFloat

    var body: some View {
        Color.clear.frame(width: size, height: size)
            .anchorPreference(key: OrbiSeatKey.self, value: .bounds) { $0 }
            .accessibilityHidden(true)
    }
}

extension View {
    /// Puts the globe on the seat somewhere inside this view.
    func seatsOrbi(mood: OrbiMood, tone: FAOrbMark.Tone, level: @escaping @MainActor () -> Double, onTap: @escaping () -> Void) -> some View {
        modifier(OrbiSeated(mood: mood, tone: tone, level: level, onTap: onTap))
    }
}

private struct OrbiSeated: ViewModifier {
    let mood: OrbiMood
    let tone: FAOrbMark.Tone
    let level: @MainActor () -> Double
    let onTap: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.overlayPreferenceValue(OrbiSeatKey.self) { anchor in
            GeometryReader { geo in
                if let anchor { globe(geo[anchor]) }
            }
        }
    }

    /// The microphone below says the same to VoiceOver.
    private func globe(_ seat: CGRect) -> some View {
        OrbiMoodGlobe(mood: mood, size: seat.width, tone: tone, level: level)
            .contentShape(Circle())
            .onTapGesture(perform: onTap)
            .position(x: seat.midX, y: seat.midY)
            .animation(reduceMotion ? nil : .spring(duration: 0.7, bounce: 0.12), value: seat)
            .accessibilityHidden(true)
    }
}
