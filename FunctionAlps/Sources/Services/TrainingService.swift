import Foundation
import Observation

/// The member's prescribed training sessions: read one by id (`member_training_session`), keep it for the screens that
/// share it (overview, exercise pages, player), and log a run (`member_log_training_run`). Nothing here decides what a
/// session contains — the practice wrote it; this only fetches, remembers and writes the member's own run.
@MainActor
@Observable
final class TrainingService {
    enum Phase: Equatable {
        case idle
        case loading
        case loaded(TrainingSession)
        /// The server answered null: not the member's, not ready, or its plan item is no longer visible.
        case unavailable
        case failed(String)
    }

    private(set) var phases: [String: Phase] = [:]

    enum LibraryPhase: Equatable {
        case idle, loading
        case loaded([WorkoutLibraryItem])
        case failed(String)
    }
    /// The clinic's workout library (`member_workout_library`), shown in the Library tab.
    private(set) var library: LibraryPhase = .idle

    private let backend: any FunctionAlpsBackend
    private let auth: AuthService

    init(backend: any FunctionAlpsBackend, auth: AuthService) {
        self.backend = backend
        self.auth = auth
    }

    private func key(_ id: String) -> String { id.lowercased() }

    func phase(for sessionId: String) -> Phase { phases[key(sessionId)] ?? .idle }

    func session(_ sessionId: String) -> TrainingSession? {
        if case .loaded(let session) = phase(for: sessionId) { return session }
        return nil
    }

    /// Loads the session once; a loaded one is kept (`force` re-reads, for pull-to-refresh and Try again).
    func load(sessionId: String, force: Bool = false) async {
        let k = key(sessionId)
        if !force, case .loaded = phase(for: sessionId) { return }
        if case .loading = phase(for: sessionId) { return }
        // Keep what is on screen while refreshing; only a first load shows the skeleton.
        if session(sessionId) == nil { phases[k] = .loading }
        do {
            if let session = try await backend.trainingSession(id: sessionId) {
                phases[k] = .loaded(session)
            } else {
                phases[k] = .unavailable
            }
        } catch let error as AppError {
            Log.error(error, in: Log.data, context: "training.load")
            if case .unauthorized = error { await auth.handleUnauthorized(); return }
            if session(sessionId) == nil { phases[k] = .failed(error.userMessage) }
        } catch {
            if session(sessionId) == nil { phases[k] = .failed(String(describing: error)) }
        }
    }

    /// Loads the library; a loaded one stays on screen while it refreshes.
    func loadLibrary(force: Bool = false) async {
        if !force, case .loaded = library { return }
        if case .loading = library { return }
        var hadItems = false
        if case .loaded = library { hadItems = true } else { library = .loading }
        do {
            library = .loaded(try await backend.workoutLibrary())
        } catch let error as AppError {
            Log.error(error, in: Log.data, context: "training.library")
            if case .unauthorized = error { await auth.handleUnauthorized(); return }
            if !hadItems { library = .failed(error.userMessage) }
        } catch {
            if !hadItems { library = .failed(String(describing: error)) }
        }
    }

    /// Writes one run. Returns nil when it was saved, else the member's words for what went wrong (inputs stay on screen).
    func logRun(_ run: TrainingRunWrite, totalBlocks: Int) async -> String? {
        await logRunReturningId(run, totalBlocks: totalBlocks).error
    }

    /// The same write, keeping the run's id (a workout opened from the calendar passes it to `member_complete_calendar_entry`).
    struct RunLogResult: Sendable, Equatable {
        let runId: String?
        let error: String?
    }

    func logRunReturningId(_ run: TrainingRunWrite, totalBlocks: Int) async -> RunLogResult {
        do {
            let id = try await backend.logTrainingRun(TrainingLogic.clamped(run, totalBlocks: totalBlocks))
            return RunLogResult(runId: id, error: nil)
        } catch let error as AppError {
            Log.error(error, in: Log.data, context: "training.logRun")
            if case .unauthorized = error { await auth.handleUnauthorized() }
            return RunLogResult(runId: nil, error: error.userMessage)
        } catch {
            return RunLogResult(runId: nil, error: String(describing: error))
        }
    }
}
