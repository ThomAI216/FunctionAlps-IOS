import Foundation

/// "What Orbi knows", for his card and for a page of its own: read, corrected, forgotten, as the member. Nobody else can read these rows, not even the practice.
@MainActor
final class OrbiKnowledge {
    private let backend: any FunctionAlpsBackend

    init(backend: any FunctionAlpsBackend) { self.backend = backend }

    /// Nothing = nothing yet, or he may not keep anything (no text they accepted names it).
    func load() async throws -> [OrbiKnown.Part] { try await backend.orbiKnown(locale: ConsentLogic.locale(), timeZone: TimeZone.current.identifier) }

    /// What it was, to put it back. Nil = it was gone already.
    @discardableResult
    func forget(_ id: String) async throws -> OrbiKnown.Kept? { try await backend.forgetOrbiNote(id: id) }

    func putBack(_ kept: OrbiKnown.Kept) async throws {
        if kept.note.kind == OrbiKnown.Note.habit { try await backend.countOrbiHabitAgain(id: kept.note.id) } else { try await backend.keepOrbiNote(kept) }
    }

    /// Returns what it was before.
    @discardableResult
    func correct(_ id: String, _ text: String) async throws -> OrbiKnown.Kept {
        guard let was = try await backend.orbiNote(id: id) else { throw AppError.notFound }
        var note = was.note
        note.text = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(140))
        try await backend.keepOrbiNote(OrbiKnown.Kept(scope: was.scope, periodStart: was.periodStart, note: note))
        return was
    }

    /// For good.
    func forgetAll() async throws { try await backend.forgetAllOrbiKnows() }
}
