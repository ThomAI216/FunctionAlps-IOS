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
    func seatsOrbi(mood: OrbiMood, tone: FAOrbMark.Tone, away: Bool = false, level: @escaping @MainActor () -> Double, onTap: @escaping () -> Void) -> some View {
        modifier(OrbiSeated(mood: mood, tone: tone, away: away, level: level, onTap: onTap))
    }
}

private struct OrbiSeated: ViewModifier {
    let mood: OrbiMood
    let tone: FAOrbMark.Tone
    /// He waits in the corner (`OrbiCorner`): his seat is empty until he is back on it.
    let away: Bool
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
            .opacity(away ? 0 : 1)
            .animation(away || reduceMotion ? nil : .linear(duration: 0.05).delay(OrbiCorner.flight), value: away)
            .accessibilityHidden(true)
    }
}

/// While something is open in the conversation: small, alive, over everything, in the lower right corner. He comes from his seat and goes back to it. He is the
/// only way to speak there, so VoiceOver has him as a button.
struct OrbiCorner: View {
    static let size: CGFloat = 84
    static let flight: Double = 0.55

    /// Where he sits in the conversation, if he can be found.
    let seat: CGRect?
    let page: CGSize
    let mood: OrbiMood
    let tone: FAOrbMark.Tone
    let level: @MainActor () -> Double
    let onTap: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var place: CGPoint { CGPoint(x: page.width - 12 - Self.size / 2, y: page.height - 6 - Self.size / 2) }

    var body: some View {
        OrbiMoodGlobe(mood: mood, size: Self.size, tone: tone, level: level)
            .contentShape(Circle())
            .onTapGesture(perform: onTap)
            .shadow(color: .black.opacity(0.4), radius: 10, y: 4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(mood == .listening ? String(localized: "note.voice.stop", defaultValue: "Stop and write it down") : String(localized: "life.talk.talk", defaultValue: "Talk to Orbi"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onTap() }
            .position(place)
            .transition(from)
    }

    private var from: AnyTransition {
        guard let seat, !reduceMotion else { return .opacity }
        let there = OrbiFlight(offset: CGSize(width: seat.midX - place.x, height: seat.midY - place.y), scale: seat.width / Self.size, at: UnitPoint(x: place.x / max(1, page.width), y: place.y / max(1, page.height)))
        return .modifier(active: there, identity: OrbiFlight(offset: .zero, scale: 1, at: there.at))
    }
}

private struct OrbiFlight: ViewModifier {
    let offset: CGSize
    let scale: CGFloat
    /// His middle, in the page.
    let at: UnitPoint

    func body(content: Content) -> some View { content.scaleEffect(scale, anchor: at).offset(offset) }
}
