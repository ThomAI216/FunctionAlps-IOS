import Foundation

/// The kinds of action, one drawing each (owner, approved picture "Les signes des actions", 2026-12-24). An action takes the drawing of
/// what it is; one that names none takes its family's (`ActionLook`). The drawings themselves: `ActionSignScene`.
enum ActionSign: String, CaseIterable, Sendable, Hashable {
    case light, walk, breath, water, strength, stretch, meal, protein, screen, bedtime, cold, heat, writing, focus, bond

    /// Its own colour, for a dark ground.
    var tone: UInt32 {
        switch self {
        case .light: 0xFFD878
        case .walk: 0xFFB278
        case .breath: 0x84E4D8
        case .water: 0x82C8FF
        case .strength: 0xFF9C84
        case .stretch: 0xC4EA82
        case .meal: 0xA4E492
        case .protein: 0xFF96AA
        case .screen: 0xAAAAFF
        case .bedtime: 0xD2B4FF
        case .cold: 0xA0E6FF
        case .heat: 0xFFA670
        case .writing: 0xFFB0DA
        case .focus: 0xFFC468
        case .bond: 0xFFA6C4
        }
    }

    /// The colour it is drawn in on a theme's ground: its own where it stands out in light and in hue, else white.
    func ink(on theme: CoverTheme) -> UInt32 {
        let own = SignalRGB(hex: tone), ground = SignalRGB(hex: Self.board(theme))
        return MealInk.contrast(own, ground) < 3.4 || MealInk.hueGap(own, ground) < 38 ? 0xFFFFFF : tone
    }

    /// The grounds of the approved board. The app's own amber and orange are a touch darker, for the words on them.
    private static func board(_ theme: CoverTheme) -> UInt32 {
        switch theme {
        case .energy: 0x8E5E00
        case .focus: 0xA04A08
        default: theme.ink
        }
    }
}

/// The signal an action is listed under; it gives the card its colour.
enum ActionSignal: String, CaseIterable, Sendable, Hashable, Identifiable {
    case sleep, energy, focus, stress, mood, digestion
    var id: String { rawValue }

    var theme: CoverTheme {
        switch self {
        case .sleep: .sleep
        case .energy: .energy
        case .focus: .focus
        case .stress: .stress
        case .mood: .mood
        case .digestion: .digestion
        }
    }

    private var kind: SignalKind {
        switch self {
        case .sleep: .sleep
        case .energy: .energy
        case .focus: .focus
        case .stress: .stress
        case .mood: .mood
        case .digestion: .digestion
        }
    }

    var label: String { SignalText.title(kind) }

    /// "For your sleep", over the actions to choose from.
    var heading: String {
        switch self {
        case .sleep: String(localized: "pick.for.sleep", defaultValue: "For your sleep")
        case .energy: String(localized: "pick.for.energy", defaultValue: "For your energy")
        case .focus: String(localized: "pick.for.focus", defaultValue: "For your focus")
        case .stress: String(localized: "pick.for.stress", defaultValue: "For your stress")
        case .mood: String(localized: "pick.for.mood", defaultValue: "For your mood")
        case .digestion: String(localized: "pick.for.digestion", defaultValue: "For your digestion")
        }
    }
}
