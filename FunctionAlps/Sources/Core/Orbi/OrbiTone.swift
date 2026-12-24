import Foundation

/// The deep ground of a kind of thing, and its one bright colour (approved pictures, 2026-12-23). White words stand on all of them.
enum OrbiTone: String, CaseIterable, Sendable {
    case meal, drink, move, quiet, kitchen, plan, mobility, answer, pills, action
    case sleep, energy, mood, focus, digestion, stress, motivation

    init(_ signal: SignalKind) {
        self = switch signal {
        case .sleep: .sleep
        case .energy: .energy
        case .mood: .mood
        case .focus: .focus
        case .digestion: .digestion
        case .stress: .stress
        case .motivation: .motivation
        }
    }

    init(_ act: OrbiAct.Kind) {
        self = switch act {
        case .meal, .mealFix, .menu, .seen, .photo: .meal
        case .drink: .drink
        case .workout, .workoutShort, .workoutLog, .exerciseHistory, .showWorkouts: .move
        case .moment: .quiet
        case .checkin: .sleep
        case .supplement: .pills
        case .action, .suggestActions: .action
        case .plan, .dayChange, .message, .note, .open, .memory, .recap: .plan
        case .question, .answer, .showArticles, .tips: .answer
        case .play: .quiet
        case .showExercises, .discomfort: .mobility
        case .recipes, .kitchen, .pantry, .groceries, .spent, .shopping, .cook, .household: .kitchen
        }
    }

    struct Ground: Sendable, Equatable {
        /// From the upper left corner to the lower right one.
        let from: SignalRGB
        let through: SignalRGB
        let to: SignalRGB
        /// A light in the upper right corner, where the drawing stands, and a second one in the lower left.
        let light: SignalRGB
        let lightShare: Double
        let under: SignalRGB
        let underShare: Double

        fileprivate init(_ from: UInt32, _ through: UInt32, _ to: UInt32, light: UInt32, _ lightShare: Double, under: UInt32, _ underShare: Double) {
            self.from = SignalRGB(hex: from)
            self.through = SignalRGB(hex: through)
            self.to = SignalRGB(hex: to)
            self.light = SignalRGB(hex: light)
            self.lightShare = lightShare
            self.under = SignalRGB(hex: under)
            self.underShare = underShare
        }
    }

    var ground: Ground {
        switch self {
        case .meal, .digestion, .action: Ground(0x0E3B2C, 0x1F5A3C, 0x2F6B43, light: 0x3C9678, 0.45, under: 0x78A04A, 0.35)
        case .drink: Ground(0x063A46, 0x0C5B69, 0x147883, light: 0x46C8D2, 0.34, under: 0x1E5AA0, 0.5)
        case .move: Ground(0x6E2A0A, 0x9C410C, 0xB45A14, light: 0xFFAA50, 0.32, under: 0x8C281E, 0.6)
        case .quiet, .stress: Ground(0x0B2A4A, 0x165A7E, 0x28768A, light: 0x4664D2, 0.5, under: 0x46AAA0, 0.34)
        case .kitchen: Ground(0x4C0F1E, 0x93261F, 0xA8451C, light: 0xF59E48, 0.32, under: 0x7A1540, 0.55)
        case .plan: Ground(0x0B2550, 0x173F86, 0x2C62A8, light: 0x5082F0, 0.5, under: 0x3CAABE, 0.34)
        case .mobility: Ground(0x08344A, 0x0E5A74, 0x1B767E, light: 0x46B4D2, 0.36, under: 0x325ABE, 0.45)
        case .answer: Ground(0x4E2C02, 0x6E4304, 0x855708, light: 0xF0B428, 0.3, under: 0x963C0A, 0.5)
        case .pills: Ground(0x0A3459, 0x0C5784, 0x0F6E98, light: 0x5FE0F0, 0.2, under: 0x1F7CCB, 0.34)
        case .sleep: Ground(0x2C1A66, 0x4F2F98, 0x7646B4, light: 0x5A6EF0, 0.5, under: 0xC85AB4, 0.34)
        case .energy: Ground(0x5C3900, 0x835500, 0x946200, light: 0xFFD646, 0.26, under: 0x964600, 0.5)
        case .mood: Ground(0x4E1A50, 0x8C2C70, 0xA43F78, light: 0x6E50DC, 0.5, under: 0xE66E6E, 0.32)
        case .focus: Ground(0x5E2408, 0x97400A, 0xB45A14, light: 0xFFA046, 0.32, under: 0x822814, 0.6)
        case .motivation: Ground(0x123A66, 0x24608E, 0x7A5268, light: 0xF0A070, 0.3, under: 0x3C78C8, 0.34)
        }
    }

    /// The bright colour of the kind: a stroke in the last 24 hours, the words he understood, a signal's ring.
    var mark: SignalRGB {
        switch self {
        case .meal, .digestion, .action: SignalRGB(hex: 0x8CE296)
        case .drink: SignalRGB(hex: 0x6EE0E8)
        case .move, .focus: SignalRGB(hex: 0xFF9656)
        case .quiet, .stress: SignalRGB(hex: 0x96D4FF)
        case .kitchen: SignalRGB(hex: 0xFF8C78)
        case .plan: SignalRGB(hex: 0x82B0FF)
        case .mobility, .pills: SignalRGB(hex: 0x78D2E6)
        case .answer, .energy: SignalRGB(hex: 0xFFD450)
        case .sleep: SignalRGB(hex: 0xC3A6FF)
        case .mood: SignalRGB(hex: 0xFF96C8)
        case .motivation: SignalRGB(hex: 0xFFBE96)
        }
    }

    /// The kind as ink for large words straight on the page: nearly white in the evening, the darkest of its ground by day.
    func word(dark: Bool) -> SignalRGB { dark ? mark.lightened(0.42) : ground.from }

    /// The same for a drawing or a stroke.
    func tint(dark: Bool) -> SignalRGB { dark ? mark : ground.from.mixed(with: ground.through, 0.5) }

    /// The six of a check-in, in the order of their squares.
    static let signals: [SignalKind] = [.sleep, .energy, .mood, .focus, .digestion, .stress]

    /// The strokes of an entry of the last 24 hours, by the name its act has on the wire. A check-in is all six.
    static func marks(kinds: [String], dark: Bool) -> [SignalRGB] {
        var out: [SignalRGB] = []
        for kind in kinds {
            guard let act = OrbiAct.Kind(rawValue: kind) else { continue }
            let marks: [SignalRGB] = act == .checkin ? signals.map { OrbiTone($0).tint(dark: dark) } : [OrbiTone(act).tint(dark: dark)]
            for mark in marks where !out.contains(mark) { out.append(mark) }
        }
        return out.isEmpty ? [SignalRGB(hex: dark ? 0xD8E0EC : 0x5B6A66)] : out
    }
}
