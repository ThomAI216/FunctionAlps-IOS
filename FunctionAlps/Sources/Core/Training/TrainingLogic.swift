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

    /// "3 × 30 s · rest 1:30" — sets, the work, and the rest when there is one.
    static func summary(_ block: TrainingBlock) -> String {
        var parts: [String] = []
        parts.append(block.sets > 1
                     ? String(localized: "training.setsOf", defaultValue: "\(block.sets) × \(work(block))")
                     : work(block))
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
