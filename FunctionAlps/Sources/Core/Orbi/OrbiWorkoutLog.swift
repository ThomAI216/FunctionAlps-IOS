import Foundation

// A workout told, with its exercises, and one exercise over time (docs/orbi.md, "A workout told becomes a workout with its exercises"). What they did not say is absent, never filled in.

/// `workout_log`: a card to check, saved after a yes.
struct OrbiWorkoutLog: Sendable, Equatable {
    struct Set: Codable, Sendable, Equatable {
        var reps: Int?
        var weightKg: Double?
        var seconds: Int?
    }

    /// One time of an exercise. Sets that differed: how many, and the heaviest.
    struct Last: Codable, Sendable, Equatable {
        var on: String
        var sets: Int?
        var reps: Int?
        var weightKg: Double?
        var seconds: Int?
        var distanceM: Double?
    }

    struct Exercise: Codable, Sendable, Equatable {
        /// The library's name when it is surely the same exercise, else their words.
        var name: String
        var sets: Int?
        var reps: Int?
        var weightKg: Double?
        var seconds: Int?
        var distanceM: Double?
        /// left · right · each
        var side: String?
        /// When the sets differ.
        var detail: [Set]?
        var last: Last?
        var exerciseId: String?
        var variationId: String?
        /// Only between the server and itself, while they still talk: the usual English name, and "as last time, five kilos more".
        var en: String?
        var same: Bool?
        var moreKg: Double?
        var moreReps: Int?

        /// Neither a time nor a distance: it is counted in sets and repetitions.
        fileprivate var counts: Bool { seconds == nil && distanceM == nil && detail == nil }
    }

    /// Empty until the paragraph is over, when they gave none.
    var title: String
    var kind: String
    var date: String
    var at: String?
    var minutes: Int?
    var effort: String?
    var exercises: [Exercise]
    /// sets · reps · weight: what the card shows as a dash.
    var missing: [String] = []

    /// Again after a change by touch.
    mutating func recount() {
        let bare = exercises.filter(\.counts)
        var now: [String] = []
        if bare.contains(where: { $0.sets == nil }) { now.append("sets") }
        if bare.contains(where: { $0.reps == nil }) { now.append("reps") }
        if exercises.contains(where: { $0.last?.weightKg != nil && $0.weightKg == nil && $0.detail == nil }) { now.append("weight") }
        missing = now
    }

    /// The same workout as an entry of the day, for the app's day.
    var entry: OrbiAct { OrbiAct(type: .workout, at: at, kind: kind, name: title, minutes: minutes, effort: effort) }
    /// "Bench press 3 × 8 × 60 kg; Rowing 20 min"
    var line: String { exercises.map { [$0.name, $0.line].filter { !$0.isEmpty }.joined(separator: " ") }.joined(separator: "; ") }
}

extension OrbiWorkoutLog: Codable {
    private enum CodingKeys: String, CodingKey { case title, kind, date, at, minutes, effort, exercises, missing }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(title: try c.decodeIfPresent(String.self, forKey: .title) ?? "", kind: try c.decodeIfPresent(String.self, forKey: .kind) ?? "strength", date: try c.decodeIfPresent(String.self, forKey: .date) ?? ISO8601.dayString(Date()), at: try c.decodeIfPresent(String.self, forKey: .at),
                  minutes: try c.decodeIfPresent(Int.self, forKey: .minutes), effort: try c.decodeIfPresent(String.self, forKey: .effort), exercises: try c.decode([Exercise].self, forKey: .exercises),
                  missing: try c.decodeIfPresent([String].self, forKey: .missing) ?? [])
    }
}

/// The card sent along with the next words, so that "no, 70 kilos" changes it.
struct OrbiWorkoutDraft: Encodable, Sendable, Equatable { let ref: String; let draft: OrbiWorkoutLog }

/// `exercise_history`, and the page of one exercise.
struct OrbiExerciseHistory: Decodable, Sendable, Equatable {
    /// Nil from the database when nothing is written down yet.
    var name: String?
    var exerciseId: String?
    let count: Int
    /// The newest first.
    let times: [OrbiWorkoutLog.Last]
    var best: OrbiWorkoutLog.Last?

    /// What the curve draws, the oldest first: the weight, else the distance, the time, the repetitions; whatever every time has.
    var curve: [Double] {
        let old = Array(times.reversed())
        let ways: [(OrbiWorkoutLog.Last) -> Double?] = [{ $0.weightKg }, { $0.distanceM }, { $0.seconds.map(Double.init) }, { $0.reps.map(Double.init) }]
        for way in ways { let all = old.compactMap(way); if all.count >= 2, all.count == old.count { return all } }
        return []
    }
}

extension OrbiWorkoutLog.Last {
    var line: String { OrbiWorkoutLog.Exercise(name: "", sets: sets, reps: reps, weightKg: weightKg, seconds: seconds, distanceM: distanceM).line }
}

/// A workout of theirs as it is kept (`member_workouts`).
struct MemberWorkout: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let day: String
    var at: String?
    let title: String
    let kind: String
    var minutes: Int?
    var effort: String?
    let exercises: [OrbiWorkoutLog.Exercise]
}
