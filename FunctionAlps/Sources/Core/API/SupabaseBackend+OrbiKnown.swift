import Foundation

// What Orbi knows (`orbi_contexts`) and the member's own workouts (`member_workouts`), docs/orbi.md. Every call runs as the member.
extension SupabaseBackend {
    private struct Nothing: Encodable, Sendable {}
    private struct KnownBody: Encodable, Sendable { let text = "", known = true, actsVersion = 5; let locale: String; let timeZone: String }

    /// The function words the figures, in the member's language. No model is asked and nothing is counted.
    func orbiKnown(locale: String, timeZone: String) async throws -> [OrbiKnown.Part] {
        let reply = try await functions.invokeAccepting([403, 503], "orbi", body: KnownBody(locale: locale, timeZone: timeZone))
        guard reply.status == 200 else { throw OrbiError.unavailable }
        for act in try JSON.decode(OrbiReply.self, from: reply.body).acts { if case .memory(.read(let parts)) = act.payload { return parts } }
        return []
    }

    private struct ContextRow: Decodable, Sendable { let scope: String; let periodStart: String; let notes: [OrbiKnown.Note] }

    func orbiNote(id: String) async throws -> OrbiKnown.Kept? {
        let rows: [ContextRow] = try await rest.rpc("member_orbi_contexts", body: Nothing())
        for row in rows { if let note = row.notes.first(where: { $0.id == id }) { return OrbiKnown.Kept(scope: row.scope, periodStart: row.periodStart, note: note) } }
        return nil
    }

    private struct NoteId: Encodable, Sendable { let pId: String }

    func forgetOrbiNote(id: String) async throws -> OrbiKnown.Kept? {
        let body = try await rest.rpcRaw("member_orbi_note_forget", body: NoteId(pId: id))
        return try JSON.decode(OrbiKnown.Kept?.self, from: body)
    }

    private struct NoteBody: Encodable, Sendable { let pScope: String; let pPeriodStart: String; let pNote: OrbiKnown.Note }

    func keepOrbiNote(_ kept: OrbiKnown.Kept) async throws {
        _ = try await rest.rpcRaw("member_orbi_note_put", body: NoteBody(pScope: kept.scope, pPeriodStart: kept.periodStart, pNote: kept.note))
    }

    func forgetAllOrbiKnows() async throws { _ = try await rest.rpcRaw("member_orbi_forget_all", body: Nothing()) }

    func countOrbiHabitAgain(id: String) async throws { _ = try await rest.rpcRaw("member_orbi_habit_back", body: NoteId(pId: id)) }

    // MARK: Their own workouts

    private struct WorkoutBody: Encodable, Sendable {
        struct Workout: Encodable, Sendable {
            let id: String?
            let title: String
            let kind: String
            let day: String
            let at: String?
            let minutes: Int?
            let effort: String?
            let exercises: [OrbiWorkoutLog.Exercise]
        }
        let pWorkout: Workout
    }

    func saveWorkout(_ log: OrbiWorkoutLog, id: String?) async throws -> MemberWorkout {
        // The last time stands in its own workout already.
        let exercises = log.exercises.map { exercise in var own = exercise; own.last = nil; own.en = nil; return own }
        return try await rest.rpc("member_workout_save", body: WorkoutBody(pWorkout: .init(id: id, title: log.title, kind: log.kind, day: log.date, at: log.at, minutes: log.minutes, effort: log.effort, exercises: exercises)))
    }

    func deleteWorkout(id: String) async throws { _ = try await rest.rpcRaw("member_workout_delete", body: NoteId(pId: id)) }

    /// The last three months.
    func memberWorkouts() async throws -> [MemberWorkout] { try await rest.rpc("member_workouts", body: Nothing()) }

    private struct HistoryBody: Encodable, Sendable { let pExercise: String?; let pName: String; let pLimit: Int }

    func exerciseHistory(id: String?, name: String) async throws -> OrbiExerciseHistory {
        try await rest.rpc("member_exercise_history", body: HistoryBody(pExercise: id, pName: name, pLimit: 60))
    }
}
