import Foundation
import Observation

/// The member's workout calendar (`member_scheduled_workouts`): yesterday … today + 13 days, kept for Home's "next session"
/// card and "Your week", and the source of the phone's workout reminders. Reading never blocks anything: a failed read keeps
/// what was on screen (Home shows the calendar only when it has entries), and completing an entry is fail-soft.
@MainActor
@Observable
final class ScheduleService {
    enum Phase: Equatable {
        case idle, loading
        case loaded
        case failed(String)
    }

    private(set) var phase: Phase = .idle
    private(set) var entries: [ScheduledWorkout] = []

    /// A re-appearing Home re-reads only when what it holds is older than this.
    static let staleAfter: TimeInterval = 60

    private let backend: any FunctionAlpsBackend
    private let auth: AuthService
    private let notifications: NotificationService?
    private let now: @Sendable () -> Date
    @ObservationIgnored private var loadedAt: Date?

    init(backend: any FunctionAlpsBackend, auth: AuthService, notifications: NotificationService? = nil,
         now: @escaping @Sendable () -> Date = { Date() }) {
        self.backend = backend
        self.auth = auth
        self.notifications = notifications
        self.now = now
    }

    /// Reads the window and re-plans the reminders. Cached for a minute unless `force`.
    func load(force: Bool = false) async {
        if case .loading = phase { return }
        if !force, let loadedAt, now().timeIntervalSince(loadedAt) < Self.staleAfter, case .loaded = phase { return }
        let hadEntries = !entries.isEmpty
        if !hadEntries { phase = .loading }
        let range = ScheduleLogic.range(now: now())
        do {
            let fresh = try await backend.scheduledWorkouts(from: range.from, to: range.to)
            entries = fresh
            loadedAt = now()
            phase = .loaded
            await notifications?.syncWorkoutReminders(fresh)
        } catch let error as AppError {
            Log.error(error, in: Log.data, context: "schedule.load")
            if case .unauthorized = error { await auth.handleUnauthorized(); return }
            phase = hadEntries ? .loaded : .failed(error.userMessage)
        } catch {
            phase = hadEntries ? .loaded : .failed(String(describing: error))
        }
    }

    /// The workout opened from this entry was logged: mark it done on the server (fail-soft — the run is already saved, so a
    /// miss is logged and never shown), tick it here at once, and refresh.
    func complete(entryId: String, runId: String) async {
        do {
            let marked = try await backend.completeCalendarEntry(entryId: entryId, runId: runId)
            if !marked { Log.data.error("schedule.complete: the server did not mark entry \(entryId, privacy: .public)") }
        } catch {
            Log.data.error("schedule.complete: \(String(describing: error), privacy: .public)")
        }
        await load(force: true)
    }

    // MARK: Reading (Home)

    func nextToday() -> ScheduledWorkout? { ScheduleLogic.nextToday(entries, now: now()) }
    func week() -> [ScheduleLogic.DaySection] { ScheduleLogic.week(entries, now: now()) }
}
