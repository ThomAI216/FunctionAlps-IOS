import Foundation

// The training session on the phone: the clinician's prescribed workout (CLINICAL's sports module), read through
// `member_training_session(p_session_id)` and logged with `member_log_training_run(...)`.
//
// EVERY WORD IS THE PRACTICE'S (CLAUDE.md rule 6): exercise names, how-to steps, safety notes and cues come from the
// backend, in both languages; the app only picks the language and lays them out. Swift formats, the server decides.
// The wire shape is the migration `377_sports_library_sessions.sql`; the JSON decoder turns `snake_case` into the
// camelCase names below. Text fields are optional on purpose: a missing or null one must not take the whole session down.

/// `beginner` · `intermediate` · `advanced`: the level a block is prescribed at, and a variation's.
enum TrainingLevel: String, Sendable, CaseIterable, Hashable, Identifiable {
    case beginner, intermediate, advanced

    var id: String { rawValue }

    var title: String {
        switch self {
        case .beginner: String(localized: "training.level.beginner", defaultValue: "Beginner")
        case .intermediate: String(localized: "training.level.intermediate", defaultValue: "Intermediate")
        case .advanced: String(localized: "training.level.advanced", defaultValue: "Advanced")
        }
    }
}

/// The member's own session: a frozen copy the practice prescribed, with its blocks in order.
struct TrainingSession: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let title: String
    let goal: String?
    let estMinutes: Int?
    let carePlanItemId: String?
    let blocks: [TrainingBlock]
    /// A follow-along YouTube video (migration 383); a "video workout" may have no blocks at all.
    let youtubeUrl: String?
    /// The practice's description (markdown, may be empty) and "what to take from it" lines.
    let descriptionMd: String
    let takeaways: [String]
    /// True for a workout from the clinic's library (not prescribed to this member).
    let inLibrary: Bool
    /// Categories (migration 383): `beginner|intermediate|advanced` or nil, `all|women|men`, up to 3 focus keys.
    let level: String?
    let audience: String
    let focus: [String]
    /// What the whole workout works and needs, when the practice says so (empty until the backend sends them; see
    /// `TrainingLogic.muscles(of:)`, which falls back to the exercises').
    let primaryMuscles: [String]
    let secondaryMuscles: [String]
    let equipment: [String]

    init(id: String, title: String, goal: String? = nil, estMinutes: Int? = nil, carePlanItemId: String? = nil, blocks: [TrainingBlock],
         youtubeUrl: String? = nil, descriptionMd: String = "", takeaways: [String] = [], inLibrary: Bool = false,
         level: String? = nil, audience: String = "all", focus: [String] = [],
         primaryMuscles: [String] = [], secondaryMuscles: [String] = [], equipment: [String] = []) {
        self.id = id
        self.title = title
        self.goal = goal
        self.estMinutes = estMinutes
        self.carePlanItemId = carePlanItemId
        self.blocks = blocks
        self.youtubeUrl = youtubeUrl
        self.descriptionMd = descriptionMd
        self.takeaways = takeaways
        self.inLibrary = inLibrary
        self.level = level
        self.audience = audience
        self.focus = focus
        self.primaryMuscles = primaryMuscles
        self.secondaryMuscles = secondaryMuscles
        self.equipment = equipment
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, goal, estMinutes, carePlanItemId, blocks, youtubeUrl, descriptionMd, takeaways, inLibrary, level, audience, focus
        case primaryMuscles, secondaryMuscles, equipment
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        goal = try? c.decodeIfPresent(String.self, forKey: .goal)
        estMinutes = try? c.decodeIfPresent(Int.self, forKey: .estMinutes)
        carePlanItemId = try? c.decodeIfPresent(String.self, forKey: .carePlanItemId)
        blocks = ((try? c.decodeIfPresent([TrainingBlock].self, forKey: .blocks)) ?? []).sorted { $0.position < $1.position }
        youtubeUrl = try? c.decodeIfPresent(String.self, forKey: .youtubeUrl)
        descriptionMd = (try? c.decodeIfPresent(String.self, forKey: .descriptionMd)) ?? ""
        takeaways = ((try? c.decodeIfPresent([String].self, forKey: .takeaways)) ?? [])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        inLibrary = (try? c.decodeIfPresent(Bool.self, forKey: .inLibrary)) ?? false
        level = try? c.decodeIfPresent(String.self, forKey: .level)
        audience = (try? c.decodeIfPresent(String.self, forKey: .audience)) ?? "all"
        focus = (try? c.decodeIfPresent([String].self, forKey: .focus)) ?? []
        primaryMuscles = (try? c.decodeIfPresent([String].self, forKey: .primaryMuscles)) ?? []
        secondaryMuscles = (try? c.decodeIfPresent([String].self, forKey: .secondaryMuscles)) ?? []
        equipment = (try? c.decodeIfPresent([String].self, forKey: .equipment)) ?? []
    }

    /// The block with this id, for the exercise page.
    func block(id: String) -> TrainingBlock? { blocks.first { $0.id == id } }
}

/// One line of the session: an exercise at a level, as time or reps, for some sets with a rest after each.
struct TrainingBlock: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let position: Int
    /// `beginner` · `intermediate` · `advanced`.
    let level: String
    /// `time` (work for `workSec`) · `reps` (do `reps`, then tap Done).
    let mode: String
    let workSec: Int?
    let reps: Int?
    let sets: Int
    let restSec: Int
    let note: String?
    let exercise: TrainingExercise
    /// The exercise's variation at this block's level; nil when the library has none.
    let variation: TrainingVariation?

    init(id: String, position: Int, level: String = "beginner", mode: String, workSec: Int? = nil, reps: Int? = nil,
         sets: Int = 1, restSec: Int = 0, note: String? = nil, exercise: TrainingExercise, variation: TrainingVariation? = nil) {
        self.id = id
        self.position = position
        self.level = level
        self.mode = mode
        self.workSec = workSec
        self.reps = reps
        self.sets = sets
        self.restSec = restSec
        self.note = note
        self.exercise = exercise
        self.variation = variation
    }

    private enum CodingKeys: String, CodingKey { case id, position, level, mode, workSec, reps, sets, restSec, note, exercise, variation }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        position = (try? c.decodeIfPresent(Int.self, forKey: .position)) ?? 0
        level = (try? c.decodeIfPresent(String.self, forKey: .level)) ?? "beginner"
        mode = (try? c.decodeIfPresent(String.self, forKey: .mode)) ?? "reps"
        workSec = try? c.decodeIfPresent(Int.self, forKey: .workSec)
        reps = try? c.decodeIfPresent(Int.self, forKey: .reps)
        sets = max(1, (try? c.decodeIfPresent(Int.self, forKey: .sets)) ?? 1)
        restSec = max(0, (try? c.decodeIfPresent(Int.self, forKey: .restSec)) ?? 0)
        note = try? c.decodeIfPresent(String.self, forKey: .note)
        exercise = try c.decode(TrainingExercise.self, forKey: .exercise)
        variation = try? c.decodeIfPresent(TrainingVariation.self, forKey: .variation)
    }

    var levelValue: TrainingLevel { TrainingLevel(rawValue: level) ?? .beginner }
    var isTimed: Bool { mode == "time" }
}

/// The exercise's safe columns: name, how, safety, cues, muscles and the tutorial media (in both languages).
struct TrainingExercise: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let name: String?
    let nameFr: String?
    let pattern: String?
    let equipment: [String]
    let primaryMuscles: [String]
    let secondaryMuscles: [String]
    let howMd: String?
    let howMdFr: String?
    let safetyMd: String?
    let safetyMdFr: String?
    let cues: [String]
    let cuesFr: [String]
    let videoUrl: String?
    let youtubeUrl: String?
    let thumbUrl: String?

    init(id: String, name: String?, nameFr: String? = nil, pattern: String? = nil, equipment: [String] = [],
         primaryMuscles: [String] = [], secondaryMuscles: [String] = [], howMd: String? = nil, howMdFr: String? = nil,
         safetyMd: String? = nil, safetyMdFr: String? = nil, cues: [String] = [], cuesFr: [String] = [],
         videoUrl: String? = nil, youtubeUrl: String? = nil, thumbUrl: String? = nil) {
        self.id = id
        self.name = name
        self.nameFr = nameFr
        self.pattern = pattern
        self.equipment = equipment
        self.primaryMuscles = primaryMuscles
        self.secondaryMuscles = secondaryMuscles
        self.howMd = howMd
        self.howMdFr = howMdFr
        self.safetyMd = safetyMd
        self.safetyMdFr = safetyMdFr
        self.cues = cues
        self.cuesFr = cuesFr
        self.videoUrl = videoUrl
        self.youtubeUrl = youtubeUrl
        self.thumbUrl = thumbUrl
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, nameFr, pattern, equipment, primaryMuscles, secondaryMuscles, howMd, howMdFr, safetyMd, safetyMdFr
        case cues, cuesFr, videoUrl, youtubeUrl, thumbUrl
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func text(_ key: CodingKeys) -> String? { try? c.decodeIfPresent(String.self, forKey: key) }
        func list(_ key: CodingKeys) -> [String] { (try? c.decodeIfPresent([String].self, forKey: key)) ?? [] }
        id = try c.decode(String.self, forKey: .id)
        name = text(.name); nameFr = text(.nameFr); pattern = text(.pattern)
        equipment = list(.equipment); primaryMuscles = list(.primaryMuscles); secondaryMuscles = list(.secondaryMuscles)
        howMd = text(.howMd); howMdFr = text(.howMdFr); safetyMd = text(.safetyMd); safetyMdFr = text(.safetyMdFr)
        cues = list(.cues); cuesFr = list(.cuesFr)
        videoUrl = text(.videoUrl); youtubeUrl = text(.youtubeUrl); thumbUrl = text(.thumbUrl)
    }
}

/// An exercise at one level: its own name, how and safety words, and tutorial media (any of which may be empty).
struct TrainingVariation: Decodable, Sendable, Equatable {
    let level: String?
    let name: String?
    let nameFr: String?
    let howMd: String?
    let howMdFr: String?
    let safetyMd: String?
    let safetyMdFr: String?
    let videoUrl: String?
    let youtubeUrl: String?
    let thumbUrl: String?

    init(level: String? = nil, name: String? = nil, nameFr: String? = nil, howMd: String? = nil, howMdFr: String? = nil,
         safetyMd: String? = nil, safetyMdFr: String? = nil, videoUrl: String? = nil, youtubeUrl: String? = nil, thumbUrl: String? = nil) {
        self.level = level
        self.name = name
        self.nameFr = nameFr
        self.howMd = howMd
        self.howMdFr = howMdFr
        self.safetyMd = safetyMd
        self.safetyMdFr = safetyMdFr
        self.videoUrl = videoUrl
        self.youtubeUrl = youtubeUrl
        self.thumbUrl = thumbUrl
    }

    private enum CodingKeys: String, CodingKey { case level, name, nameFr, howMd, howMdFr, safetyMd, safetyMdFr, videoUrl, youtubeUrl, thumbUrl }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func text(_ key: CodingKeys) -> String? { try? c.decodeIfPresent(String.self, forKey: key) }
        level = text(.level); name = text(.name); nameFr = text(.nameFr)
        howMd = text(.howMd); howMdFr = text(.howMdFr); safetyMd = text(.safetyMd); safetyMdFr = text(.safetyMdFr)
        videoUrl = text(.videoUrl); youtubeUrl = text(.youtubeUrl); thumbUrl = text(.thumbUrl)
    }
}

/// What the member did: the arguments of `member_log_training_run` (the server owns the patient, the clinic and the totals).
struct TrainingRunWrite: Sendable, Equatable {
    let sessionId: String
    let startedAt: Date
    /// Nil when the member stopped early.
    let completedAt: Date?
    let blocksDone: Int
    /// 1–10, "how hard"; nil = skipped.
    let rpe: Int?
    /// 1–5, "how good"; nil = skipped.
    let enjoyment: Int?
    let comment: String
}

/// One workout of the clinic's library (`member_workout_library()`, CLINICAL migration 383): a follow-along video, a built
/// session, or both. Opens as the same session overview (`Route.training(id)`).
struct WorkoutLibraryItem: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let title: String
    let goal: String?
    let estMinutes: Int?
    let youtubeUrl: String?
    let takeawaysCount: Int
    let blockCount: Int
    let primaryMuscles: [String]
    let level: String?
    let audience: String
    let focus: [String]

    enum Kind: Sendable, Equatable { case video, built, both }

    init(id: String, title: String, goal: String? = nil, estMinutes: Int? = nil, youtubeUrl: String? = nil,
         takeawaysCount: Int = 0, blockCount: Int = 0, primaryMuscles: [String] = [],
         level: String? = nil, audience: String = "all", focus: [String] = []) {
        self.level = level
        self.audience = audience
        self.focus = focus
        self.id = id
        self.title = title
        self.goal = goal
        self.estMinutes = estMinutes
        self.youtubeUrl = youtubeUrl
        self.takeawaysCount = takeawaysCount
        self.blockCount = blockCount
        self.primaryMuscles = primaryMuscles
    }

    private enum CodingKeys: String, CodingKey { case id, title, goal, estMinutes, youtubeUrl, takeawaysCount, blockCount, primaryMuscles, level, audience, focus }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        goal = try? c.decodeIfPresent(String.self, forKey: .goal)
        estMinutes = try? c.decodeIfPresent(Int.self, forKey: .estMinutes)
        youtubeUrl = try? c.decodeIfPresent(String.self, forKey: .youtubeUrl)
        takeawaysCount = (try? c.decodeIfPresent(Int.self, forKey: .takeawaysCount)) ?? 0
        blockCount = (try? c.decodeIfPresent(Int.self, forKey: .blockCount)) ?? 0
        primaryMuscles = (try? c.decodeIfPresent([String].self, forKey: .primaryMuscles)) ?? []
        level = try? c.decodeIfPresent(String.self, forKey: .level)
        audience = (try? c.decodeIfPresent(String.self, forKey: .audience)) ?? "all"
        focus = (try? c.decodeIfPresent([String].self, forKey: .focus)) ?? []
    }

    var hasVideo: Bool { TrainingLogic.webURL(youtubeUrl) != nil }

    /// Video when it has a video and no blocks; both when it has both; built otherwise.
    var kind: Kind {
        if hasVideo && blockCount == 0 { return .video }
        if hasVideo { return .both }
        return .built
    }
}
