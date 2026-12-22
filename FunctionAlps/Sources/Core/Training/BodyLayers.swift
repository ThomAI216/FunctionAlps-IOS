import Foundation

/// One image over the base body: `body_<side>_<key>` for a main muscle, `…_soft` for a helping one.
struct BodyLayer: Equatable, Sendable {
    let key: String
    let soft: Bool
    func imageName(_ side: BodySide) -> String { "body_\(side.rawValue)_\(key)" + (soft ? "_soft" : "") }
}

/// Which layers light a body, and in which order: only the muscles that can be seen from that side, deep ones first, the
/// helping ones under the main ones.
enum BodyLayers {
    static let front = ["neck", "hip_flexors", "abductors", "adductors", "quads", "abs", "obliques", "chest", "side_delts",
                        "front_delts", "biceps", "forearms", "tibialis"]
    static let back = ["neck", "abductors", "adductors", "lower_back", "upper_back", "lats", "traps", "triceps", "side_delts",
                       "rear_delts", "forearms", "glutes", "hamstrings", "calves"]

    static func layers(_ side: BodySide, primary: [String], secondary: [String]) -> [BodyLayer] {
        let order = side == .front ? front : back
        let soft = order.filter { secondary.contains($0) && !primary.contains($0) }.map { BodyLayer(key: $0, soft: true) }
        return soft + order.filter(primary.contains).map { BodyLayer(key: $0, soft: false) }
    }
}

/// What a workout lights on the body. `fromFocus`: nobody named its muscles, so the light stands for its focus tag
/// ("Full body"), and the page names areas, never muscles.
struct WorkoutLight: Equatable, Sendable {
    let primary: [String]
    let secondary: [String]
    let fromFocus: Bool

    var isEmpty: Bool { primary.isEmpty && secondary.isEmpty }

    /// The areas the main muscles cover, in the body's order.
    var areas: [BodyArea] { BodyArea.allCases.filter { area in primary.contains(where: area.muscles.contains) } }

    /// Lit in most places: shown from the front and from the back.
    var isWholeBody: Bool { primary.isEmpty ? !secondary.isEmpty : areas.count >= 3 }

    func primary(in area: BodyArea) -> [String] { primary.filter(area.muscles.contains) }
    func secondary(in area: BodyArea) -> [String] { secondary.filter(area.muscles.contains) }
}

/// The parts of the body the workout page shows close up.
enum BodyArea: String, CaseIterable, Sendable, Identifiable {
    case legs, core, back, chest, arms
    var id: String { rawValue }

    var muscles: [String] {
        switch self {
        case .legs: ["quads", "hamstrings", "glutes", "calves", "tibialis", "adductors", "abductors", "hip_flexors"]
        case .core: ["abs", "obliques", "lower_back"]
        case .back: ["lats", "upper_back", "traps", "rear_delts", "neck"]
        case .chest: ["chest", "front_delts", "side_delts"]
        case .arms: ["biceps", "triceps", "forearms"]
        }
    }

    var title: String {
        switch self {
        case .legs: String(localized: "training.area.legs", defaultValue: "Legs and glutes")
        case .core: String(localized: "training.area.core", defaultValue: "Core")
        case .back: String(localized: "training.area.back", defaultValue: "Back")
        case .chest: String(localized: "training.area.chest", defaultValue: "Chest and shoulders")
        case .arms: String(localized: "training.area.arms", defaultValue: "Arms")
        }
    }
}

extension TrainingLogic {
    /// The workout's muscles when they are known (`muscles(of:)`), else the area its focus tags name.
    static func light(of session: TrainingSession) -> WorkoutLight {
        let known = muscles(of: session)
        let primary = BodyMap.known(known.primary), secondary = BodyMap.known(known.secondary)
        if !primary.isEmpty || !secondary.isEmpty { return WorkoutLight(primary: primary, secondary: secondary, fromFocus: false) }
        return light(focus: session.focus)
    }

    static func light(focus: [String]) -> WorkoutLight {
        var primary: [String] = [], secondary: [String] = []
        for key in focus {
            let area = focusMuscles(key)
            primary += area.primary.filter { !primary.contains($0) }
            secondary += area.secondary.filter { !secondary.contains($0) }
        }
        return WorkoutLight(primary: primary, secondary: secondary.filter { !primary.contains($0) }, fromFocus: true)
    }

    /// The area a focus tag stands for. Mobility, stretching and cardio have no main muscle: the whole body, softly.
    private static func focusMuscles(_ key: String) -> (primary: [String], secondary: [String]) {
        let upper = ["chest", "front_delts", "side_delts", "lats", "upper_back", "traps", "rear_delts", "biceps", "triceps"]
        let lower = ["quads", "hamstrings", "glutes"]
        switch key {
        case "full_body":
            return (lower + ["abs", "obliques"] + upper.filter { $0 != "biceps" && $0 != "triceps" },
                    ["calves", "tibialis", "adductors", "lower_back", "biceps", "triceps", "forearms"])
        case "upper_body": return (upper, ["forearms"])
        case "lower_body": return (lower, ["calves", "tibialis", "adductors", "abductors"])
        case "core": return (["abs", "obliques"], ["lower_back"])
        case "mobility", "stretching", "cardio":
            return ([], lower + ["calves", "tibialis", "adductors", "abs", "obliques", "lower_back"] + upper + ["forearms"])
        default: return ([], [])
        }
    }

    // MARK: The video

    /// YouTube's own still for a video, sharpest first. The sharp one does not exist for every video, the other always does.
    static func previews(videoID: String) -> [URL] {
        ["maxresdefault", "hqdefault"].compactMap { URL(string: "https://i.ytimg.com/vi/\(videoID)/\($0).jpg") }
    }

    /// The bank's credit line, `Follow-along video: "Title" by Channel (YouTube).`, split off the description so the channel
    /// can stand under the video. Anything else stays in the description, untouched.
    static func videoCredit(_ paragraphs: [String]) -> (channel: String?, rest: [String]) {
        guard let first = paragraphs.first, first.hasPrefix("Follow-along video: \""),
              let by = first.range(of: "\" by ", options: .backwards),
              let end = first.range(of: " (YouTube)", options: .backwards), by.upperBound < end.lowerBound,
              ["", "."].contains(String(first[end.upperBound...])) else { return (nil, paragraphs) }
        return (String(first[by.upperBound..<end.lowerBound]), Array(paragraphs.dropFirst()))
    }
}
