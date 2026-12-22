import Foundation

/// The muscles a whole workout works, in the practice's order. A muscle that is primary anywhere is never also listed
/// as secondary.
struct SessionMuscles: Equatable, Sendable {
    let primary: [String]
    let secondary: [String]
    var isEmpty: Bool { primary.isEmpty && secondary.isEmpty }
}

extension TrainingLogic {
    /// The session's own muscles when it names any, else the union over its blocks' exercises.
    static func muscles(of session: TrainingSession) -> SessionMuscles {
        var primary = session.primaryMuscles
        var secondary = session.secondaryMuscles
        if primary.isEmpty && secondary.isEmpty {
            primary = session.blocks.flatMap(\.exercise.primaryMuscles)
            secondary = session.blocks.flatMap(\.exercise.secondaryMuscles)
        }
        let main = unique(primary)
        return SessionMuscles(primary: main, secondary: unique(secondary).filter { !main.contains($0) })
    }

    /// The session's own equipment when it names any, else the union over its blocks' exercises. Empty means unknown,
    /// not "nothing needed"; "none" is only kept when it is the only answer.
    static func equipment(of session: TrainingSession) -> [String] {
        let own = unique(session.equipment)
        let all = own.isEmpty ? unique(session.blocks.flatMap(\.exercise.equipment)) : own
        let things = all.filter { $0 != "none" }
        return things.isEmpty ? all : things
    }

    /// The library's equipment key as words, in the member's language; an unknown key as it is written ("foam_roller" →
    /// "Foam roller").
    static func equipmentLabel(_ key: String) -> String {
        let words = key.replacingOccurrences(of: "_", with: " ")
        switch words {
        case "none": return String(localized: "training.equip.none", defaultValue: "No equipment")
        case "mat": return String(localized: "training.equip.mat", defaultValue: "Mat")
        case "dumbbells": return String(localized: "training.equip.dumbbells", defaultValue: "Dumbbells")
        case "kettlebells": return String(localized: "training.equip.kettlebells", defaultValue: "Kettlebells")
        case "resistance band": return String(localized: "training.equip.band", defaultValue: "Resistance band")
        case "chair": return String(localized: "training.equip.chair", defaultValue: "Chair")
        case "wall": return String(localized: "training.equip.wall", defaultValue: "Wall")
        case "step": return String(localized: "training.equip.step", defaultValue: "Step")
        case "stairs": return String(localized: "training.equip.stairs", defaultValue: "Stairs")
        case "table": return String(localized: "training.equip.table", defaultValue: "Table")
        case "sturdy table": return String(localized: "training.equip.sturdyTable", defaultValue: "Sturdy table")
        case "bench": return String(localized: "training.equip.bench", defaultValue: "Bench")
        case "pull-up bar": return String(localized: "training.equip.bar", defaultValue: "Pull-up bar")
        default: return words.prefix(1).uppercased() + words.dropFirst()
        }
    }

    private static let posteriorMuscles: Set<String> = [
        "hamstrings", "glutes", "calves", "lats", "upper_back", "lower_back", "traps", "rear_delts", "triceps",
    ]

    /// The side of the body that shows most of these muscles (the front when unknown or even).
    static func bodySide(for muscles: [String]) -> BodySide {
        let back = muscles.filter { posteriorMuscles.contains($0) }.count
        return back * 2 > muscles.count ? .back : .front
    }

    private static func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { !$0.isEmpty && seen.insert($0).inserted }
    }
}
