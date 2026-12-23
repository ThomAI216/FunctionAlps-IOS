import Foundation

/// The little films that explain the food pages: a few beats each, every beat one moving drawing and one sentence.
enum ExplainFilm: String, CaseIterable, Identifiable, Sendable {
    case foodDay, today, protein, carbs, fats, fibre, plantsScore, fatScore, carbScore, micros

    var id: String { rawValue }

    /// How long each beat stands, in seconds: the drawing's own time, and never less than its sentence takes to read.
    var beats: [Double] {
        switch self {
        case .foodDay: [5, 5.6, 6, 6]
        case .today: [5.4, 5, 5.2]
        case .protein: [4.4, 4.8, 5.4, 4.8, 4.6]
        case .carbs: [4.6, 4.6, 6, 4.4, 4.8]
        case .fats: [4, 5.2, 4.2, 7.4, 4]
        case .fibre: [4.4, 5, 5, 5.4, 5.2]
        case .plantsScore: [4.6, 4.6, 5, 4.6, 5]
        case .fatScore: [5, 5, 4.6, 4, 5]
        case .carbScore: [4.6, 4.6, 4.8, 5.8, 5.2]
        case .micros: [4.8, 4.6, 5, 4.8, 4.8]
        }
    }

    /// Told once, then only found again in the Profile (owner, 2026-12-23).
    var leavesItsPage: Bool { self == .foodDay }

    /// The height on the stage that a wide poster shows the middle of.
    var posterMiddle: Double { self == .today ? 124 : 180 }

    var timeline: ExplainTimeline { ExplainTimeline(beats: beats) }

    var look: FuelGround.Look {
        switch self {
        case .foodDay: .foodDay
        case .today: .kcal
        case .protein: .protein
        case .carbs, .carbScore: .carbs
        case .fats, .fatScore: .fatsFilm
        case .fibre, .plantsScore: .fibre
        case .micros: .micros
        }
    }

    /// The score a film speaks about: its legal wording stays within reach while the film is open.
    var score: MealScoreKind? {
        switch self {
        case .plantsScore: .digestion
        case .fatScore: .inflammation
        case .carbScore: .glycemic
        default: nil
        }
    }

    init(score: MealScoreKind) {
        switch score {
        case .digestion: self = .plantsScore
        case .inflammation: self = .fatScore
        case .glycemic: self = .carbScore
        }
    }

    /// The film of a macro page; energy has none.
    init?(macroKey: String) {
        switch macroKey {
        case "protein": self = .protein
        case "carbs": self = .carbs
        case "fat": self = .fats
        case "fibre": self = .fibre
        default: return nil
        }
    }

    init(group: NutrientCatalog.GroupKey) { self = group == .fattyAcids ? .fats : .micros }
}
