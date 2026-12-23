import Foundation

/// The tutorial media of an exercise: YouTube's embedded player, our own file in AVKit, or none.
enum TrainingMedia: Sendable, Equatable {
    case youtube(id: String)
    case video(URL)
    case none
}

/// What a session screen shows, derived from the backend's rows. Pure: no clock, no I/O. Every word still comes from
/// the practice; this picks the language and the variation, and formats numbers.
enum TrainingLogic {
    // MARK: Words

    /// The block's name: its variation's when the library wrote one at this level, else the exercise's.
    static func name(_ block: TrainingBlock, locale: String) -> String {
        ActionCardLogic.pick(block.variation?.name, block.variation?.nameFr, locale: locale)
            ?? ActionCardLogic.pick(block.exercise.name, block.exercise.nameFr, locale: locale)
            ?? ""
    }

    /// The exercise's own name (no variation), for headings that name the movement.
    static func exerciseName(_ exercise: TrainingExercise, locale: String) -> String {
        ActionCardLogic.pick(exercise.name, exercise.nameFr, locale: locale) ?? ""
    }

    /// How to do it: the level's variation steps when it has any, else the exercise's.
    static func howSteps(_ block: TrainingBlock, locale: String) -> [String] {
        let variation = ActionCardLogic.steps(ActionCardLogic.pick(block.variation?.howMd, block.variation?.howMdFr, locale: locale))
        if !variation.isEmpty { return variation }
        return ActionCardLogic.steps(ActionCardLogic.pick(block.exercise.howMd, block.exercise.howMdFr, locale: locale))
    }

    /// The exercise's how steps, whatever the level (the "base" movement).
    static func baseSteps(_ exercise: TrainingExercise, locale: String) -> [String] {
        ActionCardLogic.steps(ActionCardLogic.pick(exercise.howMd, exercise.howMdFr, locale: locale))
    }

    /// Safety notes: the exercise's, then the level's own when they say something else.
    static func safetyNotes(_ block: TrainingBlock, locale: String) -> [String] {
        let base = ActionCardLogic.steps(ActionCardLogic.pick(block.exercise.safetyMd, block.exercise.safetyMdFr, locale: locale))
        let level = ActionCardLogic.steps(ActionCardLogic.pick(block.variation?.safetyMd, block.variation?.safetyMdFr, locale: locale))
        return base + level.filter { !base.contains($0) }
    }

    /// The short cues ("chest up", "knees over toes"), in the language, else the other's.
    static func cues(_ exercise: TrainingExercise, locale: String) -> [String] {
        let primary = locale == "fr" ? exercise.cuesFr : exercise.cues
        let other = locale == "fr" ? exercise.cues : exercise.cuesFr
        let chosen = primary.isEmpty ? other : primary
        return chosen.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// A line of the practice's markdown as styled text (bold, italics, links), keeping its words untouched; plain on failure.
    static func inline(_ markdown: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: markdown, options: options)) ?? AttributedString(markdown)
    }

    // MARK: Media

    /// The level's own tutorial first (YouTube, then our file), else the exercise's.
    static func media(for block: TrainingBlock) -> TrainingMedia {
        let sources: [(youtube: String?, file: String?)] = [
            (block.variation?.youtubeUrl, block.variation?.videoUrl),
            (block.exercise.youtubeUrl, block.exercise.videoUrl),
        ]
        for source in sources {
            if let id = youtubeID(source.youtube) { return .youtube(id: id) }
            if let url = webURL(source.file) {
                // A YouTube address pasted in the file field still plays in YouTube's player.
                if let id = YouTubeID.parse(url) { return .youtube(id: id) }
                return .video(url)
            }
        }
        return .none
    }

    /// The still image for a tutorial (the poster before play), the level's first.
    static func thumbnail(for block: TrainingBlock) -> URL? {
        webURL(block.variation?.thumbUrl) ?? webURL(block.exercise.thumbUrl)
    }

    private static func youtubeID(_ raw: String?) -> String? {
        guard let url = webURL(raw) else { return nil }
        return YouTubeID.parse(url)
    }

    /// An http(s) address, trimmed; anything else (blank, `javascript:`, a relative path) is no media.
    static func webURL(_ raw: String?) -> URL? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty,
              let url = URL(string: raw), let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              url.host != nil else { return nil }
        return url
    }

    // MARK: Video workouts (migration 383)

    /// What the overview shows for a session: the follow-along video (when it has one), the built exercises (when it has
    /// blocks), and which primary action ends it. Pure, so the three shapes are tested.
    struct OverviewPlan: Equatable, Sendable {
        let showsVideo: Bool
        let showsExercises: Bool
        /// Blocks → the interval player; none → "I did this workout" straight to the feedback sheet.
        let primary: Primary
        enum Primary: Equatable, Sendable { case startSession, markDone }
    }

    static func overviewPlan(_ session: TrainingSession) -> OverviewPlan {
        OverviewPlan(showsVideo: videoID(of: session) != nil, showsExercises: !session.blocks.isEmpty,
                     primary: session.blocks.isEmpty ? .markDone : .startSession)
    }

    /// The YouTube id of the session's own follow-along video, nil when it has none (or a non-YouTube address).
    static func videoID(of session: TrainingSession) -> String? { youtubeID(session.youtubeUrl) }

    /// The practice's description as paragraphs (blank-line separated, trimmed).
    static func paragraphs(_ markdown: String) -> [String] {
        markdown.replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// The run of a workout with no blocks ("I did this workout"): 0 blocks, completed now.
    static func videoRun(sessionId: String, openedAt: Date, now: Date, rpe: Int?, enjoyment: Int?, comment: String) -> TrainingRunWrite {
        TrainingRunWrite(sessionId: sessionId, startedAt: min(openedAt, now), completedAt: now, blocksDone: 0,
                         rpe: rpe, enjoyment: enjoyment, comment: comment)
    }

    // MARK: Workout categories

    static let focusKeys = ["full_body", "upper_body", "lower_body", "core", "mobility", "cardio", "stretching"]

    static func focusTitle(_ key: String) -> String {
        switch key {
        case "full_body": String(localized: "training.focus.full_body", defaultValue: "Full body")
        case "upper_body": String(localized: "training.focus.upper_body", defaultValue: "Upper body")
        case "lower_body": String(localized: "training.focus.lower_body", defaultValue: "Lower body")
        case "core": String(localized: "training.focus.core", defaultValue: "Core")
        case "mobility": String(localized: "training.focus.mobility", defaultValue: "Mobility")
        case "cardio": String(localized: "training.focus.cardio", defaultValue: "Cardio")
        case "stretching": String(localized: "training.focus.stretching", defaultValue: "Stretching")
        default: key.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    static func audienceTitle(_ audience: String) -> String {
        switch audience {
        case "women": String(localized: "training.audience.women", defaultValue: "Women")
        case "men": String(localized: "training.audience.men", defaultValue: "Men")
        default: String(localized: "training.audience.all", defaultValue: "All")
        }
    }

    /// Level + focus tags for a card or the overview (level first), in the member's language.
    static func tags(level: String?, focus: [String]) -> [String] {
        var out: [String] = []
        if let level, let l = TrainingLevel(rawValue: level) { out.append(l.title) }
        out += focus.map(focusTitle)
        return out
    }

    /// The Library's filter: nil = no filter on that facet. A workout for "all" shows under every audience chip.
    struct WorkoutFilter: Equatable, Sendable {
        var level: TrainingLevel?
        var focus: String?
        var audience: String?   // "women" | "men" | nil (All)
        var isActive: Bool { level != nil || focus != nil || audience != nil }
    }

    static func filter(_ items: [WorkoutLibraryItem], by f: WorkoutFilter) -> [WorkoutLibraryItem] {
        items.filter { item in
            if let level = f.level, item.level != level.rawValue { return false }
            if let focus = f.focus, !item.focus.contains(focus) { return false }
            if let audience = f.audience, item.audience != "all", item.audience != audience { return false }
            return true
        }
    }

    /// The focus keys that at least one item carries (so the rail never offers an empty chip), in the canonical order.
    static func availableFocus(_ items: [WorkoutLibraryItem]) -> [String] {
        let present = Set(items.flatMap(\.focus))
        return focusKeys.filter(present.contains)
    }

    // MARK: Numbers

    /// `1:30` for 90, `0:30` for 30.
    static func clock(_ seconds: Int) -> String { Countdown.clock(seconds) }

    /// "30 s", "1 min 30 s" style would need more words; the app keeps `m:ss` for rests and `30 s` for short work.
    static func seconds(_ value: Int) -> String {
        value >= 60 ? clock(value) : String(localized: "training.seconds", defaultValue: "\(value) s")
    }

    /// What one set asks: "30 s" or "12 reps".
    static func work(_ block: TrainingBlock) -> String {
        if block.isTimed { return seconds(block.workSec ?? 30) }
        return String(localized: "training.reps", defaultValue: "\(block.reps ?? 10) reps")
    }

    /// "3 × 30 s": the sets and the work.
    static func dose(_ block: TrainingBlock) -> String {
        block.sets > 1 ? String(localized: "training.setsOf", defaultValue: "\(block.sets) × \(work(block))") : work(block)
    }

    /// "3 × 30 s · rest 1:30" — sets, the work, and the rest when there is one.
    static func summary(_ block: TrainingBlock) -> String {
        var parts: [String] = [dose(block)]
        if block.restSec > 0 {
            parts.append(String(localized: "training.rest.after", defaultValue: "rest \(clock(block.restSec))"))
        }
        return parts.joined(separator: " · ")
    }

    /// The session's length in minutes: the practice's estimate when it wrote one, else the engine's estimate
    /// (timed steps as written, 3 s per rep, no rest after the last set).
    static func minutes(_ session: TrainingSession) -> Int {
        if let estimate = session.estMinutes, estimate > 0 { return estimate }
        let total = IntervalEngine(blocks: intervalBlocks(session)).estimatedSeconds
        return max(1, Int((Double(total) / 60).rounded(.up)))
    }

    // MARK: To the clock

    /// The session's blocks as the interval engine's input. A timed block with no seconds asks 30; a reps block with no
    /// reps asks 10 (the database refuses both gaps, this only keeps a malformed row from stalling the player).
    static func intervalBlocks(_ session: TrainingSession) -> [IntervalBlock] {
        session.blocks.map { block in
            IntervalBlock(work: block.isTimed ? .time(seconds: block.workSec ?? 30) : .reps(block.reps ?? 10),
                          sets: block.sets, restSeconds: block.restSec)
        }
    }

    /// The training session a habit points at (a top-level column or the jsonb meta), nil for any other habit.
    static func session(of habit: HabitRow) -> String? { habit.linkedTrainingSessionId }

    /// The habit (in the member's plan) that prescribes this session, for marking it done after a run.
    static func habit(for sessionId: String, in plan: HabitPlan) -> HabitRow? {
        plan.habits.first { $0.linkedTrainingSessionId?.lowercased() == sessionId.lowercased() && $0.status != "cancelled" }
    }

    /// `functionalps://training/<id>` for a session id (a UUID); nil for anything else.
    static func route(sessionId: String) -> URL? {
        guard UUID(uuidString: sessionId.trimmingCharacters(in: .whitespacesAndNewlines)) != nil else { return nil }
        return URL(string: "functionalps://training/\(sessionId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())")
    }

    // MARK: The run

    /// RPE 1–10, "how hard", with the short word under the number.
    static func rpeWord(_ rpe: Int) -> String {
        switch rpe {
        case ...2: String(localized: "training.rpe.veryEasy", defaultValue: "Very easy")
        case 3...4: String(localized: "training.rpe.easy", defaultValue: "Easy")
        case 5...6: String(localized: "training.rpe.moderate", defaultValue: "Moderate")
        case 7...8: String(localized: "training.rpe.hard", defaultValue: "Hard")
        default: String(localized: "training.rpe.max", defaultValue: "Very hard")
        }
    }

    /// Enjoyment 1–5, "how good".
    static func enjoymentWord(_ value: Int) -> String {
        switch value {
        case ...1: String(localized: "training.enjoy.1", defaultValue: "Not good")
        case 2: String(localized: "training.enjoy.2", defaultValue: "Meh")
        case 3: String(localized: "training.enjoy.3", defaultValue: "Fine")
        case 4: String(localized: "training.enjoy.4", defaultValue: "Good")
        default: String(localized: "training.enjoy.5", defaultValue: "Great")
        }
    }

    /// A run's arguments clamped to what the server accepts (rpe 1–10, enjoyment 1–5, blocks 0…total), so a UI slip
    /// never costs the member their log.
    static func clamped(_ write: TrainingRunWrite, totalBlocks: Int) -> TrainingRunWrite {
        TrainingRunWrite(
            sessionId: write.sessionId, startedAt: write.startedAt, completedAt: write.completedAt,
            blocksDone: min(max(0, write.blocksDone), max(0, totalBlocks)),
            rpe: write.rpe.map { min(max($0, 1), 10) }, enjoyment: write.enjoyment.map { min(max($0, 1), 5) },
            comment: String(write.comment.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2000)))
    }
}
