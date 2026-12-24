import SwiftUI

/// The one globe of the page, where it stands now (`OrbiStand`): it goes from place to place, so its points travel and never start again.
struct OrbiStanding: View {
    let spot: OrbiStand.Spot
    let mood: OrbiMood
    let tone: FAOrbMark.Tone
    let level: @MainActor () -> Double
    /// The check-in just saved: a sweep of strokes for each signal, round him.
    let ring: [OrbiSignalRing.Share]?
    /// Beside something open he is the only way to speak: VoiceOver has him as a button. Elsewhere the microphone says the same.
    let aside: Bool
    let onTap: () -> Void
    @Environment(\.groundInk) private var inks

    var body: some View {
        OrbiMoodGlobe(mood: mood, size: CGFloat(spot.size), tone: tone, level: level)
            .background {
                if let ring { OrbiSignalRing(shares: ring, quiet: inks.ink).frame(width: outer, height: outer).transition(.opacity) }
            }
            .contentShape(Circle())
            .onTapGesture(perform: onTap)
            .shadow(color: .black.opacity(aside ? 0.4 : 0), radius: 10, y: 4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(mood == .listening ? String(localized: "note.voice.stop", defaultValue: "Stop and write it down") : String(localized: "life.talk.talk", defaultValue: "Talk to Orbi"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onTap() }
            .accessibilityHidden(!aside)
            .position(x: CGFloat(spot.x), y: CGFloat(spot.y))
    }

    private var outer: CGFloat { CGFloat(spot.size / 1.24 * 2) }
}

/// Whether the newest turn has left its place under him.
struct OrbiTurnPlace: PreferenceKey {
    static var defaultValue: Bool? { nil }
    static func reduce(value: inout Bool?, nextValue: () -> Bool?) { value = nextValue() ?? value }
    static let space = "orbi.page"

    /// Behind the newest turn. `home`: where it stands when it has not moved.
    @MainActor static func mark(home: CGFloat) -> some View {
        GeometryReader { geo in
            Color.clear.preference(key: OrbiTurnPlace.self, value: OrbiStand.away(by: Double(geo.frame(in: .named(space)).minY - home)))
        }
    }
}

/// What may be seen of the conversation: all of it from under him to the foot, with a soft beginning.
struct OrbiUnderHim: View {
    let from: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: max(0, from - 20))
            LinearGradient(colors: [Color.black.opacity(0), Color.black], startPoint: .top, endPoint: .bottom).frame(height: 20)
            // Behind the foot too: the cards sink into it.
            Color.black.padding(.bottom, -260)
        }
    }
}
