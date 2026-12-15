import CoreGraphics
import Foundation

// The muscle map: which regions of the body drawing are lit for an exercise. A port of CLINICAL's
// `lib/exercises/muscles.ts` (the 22 muscle keys stored in `exercises.primary_muscles` / `secondary_muscles`, and the
// drawn region each one lights). The drawing itself is `BodyMapData` (generated, MIT); this file is the pure logic.

/// The viewBox of one figure in the drawing's coordinates.
struct BodyViewBox: Sendable, Equatable {
    let x: Double
    let y: Double
    let width: Double
    let height: Double
}

enum BodySide: String, Sendable, CaseIterable, Hashable, Identifiable {
    case front, back
    var id: String { rawValue }

    var viewBox: BodyViewBox { self == .front ? BodyMapData.frontViewBox : BodyMapData.backViewBox }

    var title: String {
        switch self {
        case .front: String(localized: "training.body.front", defaultValue: "Front")
        case .back: String(localized: "training.body.back", defaultValue: "Back")
        }
    }
}

enum MuscleLevel: Sendable, Equatable {
    case primary, secondary
}

enum BodyMap {
    /// The muscle keys the backend stores, in the library's order.
    static let muscleKeys: [String] = [
        "quads", "hamstrings", "glutes", "calves", "tibialis", "adductors", "abductors", "hip_flexors",
        "abs", "obliques", "lower_back", "lats", "upper_back", "traps", "chest",
        "front_delts", "side_delts", "rear_delts", "biceps", "triceps", "forearms", "neck",
    ]

    /// The drawn region slugs each key lights, per side. `abductors` and `hip_flexors` have no region of their own and
    /// light the nearest one (CLINICAL flags them approximate).
    static let regions: [String: (front: [String], back: [String])] = [
        "quads": (["quadriceps"], []),
        "hamstrings": ([], ["hamstring"]),
        "glutes": ([], ["gluteal"]),
        "calves": (["calves"], ["calves"]),
        "tibialis": (["tibialis"], []),
        "adductors": (["adductors"], ["adductors"]),
        "abductors": ([], ["gluteal"]),
        "hip_flexors": (["quadriceps"], []),
        "abs": (["abs"], []),
        "obliques": (["obliques"], []),
        "lower_back": ([], ["lower-back"]),
        "lats": ([], ["upper-back"]),
        "upper_back": ([], ["upper-back"]),
        "traps": (["trapezius"], ["trapezius"]),
        "chest": (["chest"], []),
        "front_delts": (["deltoids"], []),
        "side_delts": (["deltoids"], ["deltoids"]),
        "rear_delts": ([], ["deltoids"]),
        "biceps": (["biceps"], []),
        "triceps": (["triceps"], ["triceps"]),
        "forearms": (["forearm"], ["forearm"]),
        "neck": (["neck"], ["neck"]),
    ]

    /// Drawn for context only, never lit (the head, the hands, the feet…).
    static let contextRegions: [BodySide: Set<String>] = [
        .front: ["knees", "ankles", "feet", "hands", "head", "hair"],
        .back: ["ankles", "feet", "hands", "head", "hair"],
    ]

    /// Which region of each side is lit, and how. Primary wins over secondary; unknown keys are ignored.
    static func regionStates(primary: [String], secondary: [String]) -> [BodySide: [String: MuscleLevel]] {
        var out: [BodySide: [String: MuscleLevel]] = [.front: [:], .back: [:]]
        func apply(_ keys: [String], _ level: MuscleLevel) {
            for key in keys {
                guard let region = regions[key] else { continue }
                for side in BodySide.allCases {
                    let slugs = side == .front ? region.front : region.back
                    for slug in slugs {
                        if level == .secondary, out[side]?[slug] == .primary { continue }
                        out[side]?[slug] = level
                    }
                }
            }
        }
        apply(secondary, .secondary)
        apply(primary, .primary)
        return out
    }

    /// The keys the drawing knows, in the library's order, with unknown ones dropped (what the legend lists).
    static func known(_ keys: [String]) -> [String] {
        muscleKeys.filter { keys.contains($0) }
    }

    /// The paths of one side as parsed segments, per region slug. Parsed once, on first use.
    static func segments(for side: BodySide) -> [String: [[PathSegment]]] {
        side == .front ? parsedFront : parsedBack
    }

    private static let parsedFront: [String: [[PathSegment]]] = BodyMapData.frontPaths.mapValues { $0.map(SVGPath.parse) }
    private static let parsedBack: [String: [[PathSegment]]] = BodyMapData.backPaths.mapValues { $0.map(SVGPath.parse) }

    /// The localised name of a muscle key (UI chrome; the keys are the library's fixed vocabulary).
    static func label(_ key: String) -> String {
        switch key {
        case "quads": String(localized: "training.muscle.quads", defaultValue: "Quadriceps")
        case "hamstrings": String(localized: "training.muscle.hamstrings", defaultValue: "Hamstrings")
        case "glutes": String(localized: "training.muscle.glutes", defaultValue: "Glutes")
        case "calves": String(localized: "training.muscle.calves", defaultValue: "Calves")
        case "tibialis": String(localized: "training.muscle.tibialis", defaultValue: "Shins")
        case "adductors": String(localized: "training.muscle.adductors", defaultValue: "Inner thighs")
        case "abductors": String(localized: "training.muscle.abductors", defaultValue: "Outer hips")
        case "hip_flexors": String(localized: "training.muscle.hip_flexors", defaultValue: "Hip flexors")
        case "abs": String(localized: "training.muscle.abs", defaultValue: "Abs")
        case "obliques": String(localized: "training.muscle.obliques", defaultValue: "Obliques")
        case "lower_back": String(localized: "training.muscle.lower_back", defaultValue: "Lower back")
        case "lats": String(localized: "training.muscle.lats", defaultValue: "Lats")
        case "upper_back": String(localized: "training.muscle.upper_back", defaultValue: "Upper back")
        case "traps": String(localized: "training.muscle.traps", defaultValue: "Traps")
        case "chest": String(localized: "training.muscle.chest", defaultValue: "Chest")
        case "front_delts": String(localized: "training.muscle.front_delts", defaultValue: "Front shoulders")
        case "side_delts": String(localized: "training.muscle.side_delts", defaultValue: "Side shoulders")
        case "rear_delts": String(localized: "training.muscle.rear_delts", defaultValue: "Rear shoulders")
        case "biceps": String(localized: "training.muscle.biceps", defaultValue: "Biceps")
        case "triceps": String(localized: "training.muscle.triceps", defaultValue: "Triceps")
        case "forearms": String(localized: "training.muscle.forearms", defaultValue: "Forearms")
        case "neck": String(localized: "training.muscle.neck", defaultValue: "Neck")
        default: key
        }
    }
}
