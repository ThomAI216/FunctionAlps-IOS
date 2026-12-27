import Foundation
import Observation

/// The days of the last month with a check-in, and with a meal: what the 14-day trial reads its steps from. Nothing is locked by it any more
/// (owner, 2026-12-27: each day presents a part of the app instead). Read once per tab change and whenever the app comes forward.
@MainActor
@Observable
final class TrialDaysService {
    private(set) var checkins: Set<String> = []
    private(set) var meals: Set<String> = []

    private let backend: any FunctionAlpsBackend
    private let members: MemberService?
    private let now: @Sendable () -> Date
    private let freshness: DataFreshness?
    private var refreshedAt: Date?
    private var refreshedVersion = 0
    private var isRefreshing = false

    /// A tab switch or a foreground inside this window re-uses what is held; a real write calls `refresh(force: true)`.
    static let staleAfter: TimeInterval = 60

    init(backend: any FunctionAlpsBackend, members: MemberService? = nil, freshness: DataFreshness? = nil, now: @escaping @Sendable () -> Date = { Date() }) {
        self.freshness = freshness
        self.backend = backend
        self.members = members
        self.now = now
    }

    /// Sign-out: nothing of the previous member stays.
    func reset() {
        checkins = []
        meals = []
        refreshedAt = nil
        refreshedVersion = 0
    }

    /// A failed read keeps what is held: a step shows as open, never as an error.
    func refresh(force: Bool = false) async {
        guard force || !isRefreshing else { return }
        let version = freshness?.homeVersion ?? 0   // a check-in or meal since the last read moves it
        if !force, version == refreshedVersion, let refreshedAt, now().timeIntervalSince(refreshedAt) < Self.staleAfter { return }
        isRefreshing = true
        defer { isRefreshing = false; refreshedAt = now(); refreshedVersion = version }
        do {
            guard let patientId = try await MemberService.patientId(via: members, backend: backend) else { return }
            let since = Calendar.current.date(byAdding: .day, value: -30, to: now()) ?? now()
            async let mealsRead = backend.meals(patientId: patientId, since: since)
            async let checkinsRead = backend.dailyCheckins(patientId: patientId, since: ISO8601.dayString(since))
            let (m, c) = try await (mealsRead, checkinsRead)
            checkins = Set(c.filter(\.isFunctionalDone).map(\.day))
            meals = Set(m.map { ISO8601.dayString($0.loggedAt, calendar: .current) })
        } catch {
            if let app = error as? AppError, app == .forbidden || app == .unauthorized { await members?.invalidate() }
        }
    }
}
