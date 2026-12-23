import Foundation

/// What everybody sees under the ache card's notice: gentle mobility of the area (owner, 2026-12-23: "pour la nuque tout le monde va
/// recevoir la même chose"). It takes the area and the published exercises and nothing else: no answer of the form can reach it.
struct OrbiMobility: Equatable, Sendable {
    let area: OrbiAche.Area
    /// Empty = nothing published for this area, and the block is absent.
    let exercises: [TrainingExercise]

    init(area: OrbiAche.Area, published: [TrainingExercise], limit: Int = 3) {
        self.area = area
        let muscles = Set(Self.muscles(area))
        exercises = Array(published.filter { $0.pattern == "mobility" && !muscles.isDisjoint(with: $0.primaryMuscles) }.prefix(limit))
    }

    /// The body map's regions (`primary_muscles`) of an area.
    static func muscles(_ area: OrbiAche.Area) -> [String] {
        switch area {
        case .neck: ["neck", "traps"]
        case .shoulder: ["front_delts", "side_delts", "rear_delts", "traps"]
        case .upperBack: ["upper_back", "traps", "lats"]
        case .lowerBack: ["lower_back", "glutes", "abs"]
        case .hip: ["hip_flexors", "glutes", "adductors", "abductors"]
        case .knee: ["quads", "hamstrings", "calves"]
        case .ankle: ["calves", "tibialis"]
        case .wristHand: ["forearms"]
        case .elbow: ["forearms", "biceps", "triceps"]
        case .other: []
        }
    }

    static var title: String { String(localized: "orbi.ache.mobility", defaultValue: "Gentle mobility for every day") }
    static var line: String {
        String(localized: "orbi.ache.mobility.line", defaultValue: "To keep this area moving day to day, if it doesn't hurt. If it hurts, see a professional.")
    }
}
