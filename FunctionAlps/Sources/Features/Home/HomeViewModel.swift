import Foundation
import Observation

@MainActor
@Observable
final class HomeViewModel {
    struct Content: Sendable, Equatable {
        let member: Member
        let today: TodaySnapshot
        /// Items the practice sent with a message and the member has not opened (the Home nudge). 0 = no card.
        var newResources: Int = 0
        /// Who the member talks to and the thread's last message (the Home messages card); both fail soft to none.
        var careTeam: CareTeam = .empty
        var lastMessage: PatientMessage? = nil
    }

    enum Blocker: Equatable { case notRegistered }

    var state: Loadable<Content> = .loading
    var blocker: Blocker?
    private(set) var isRefreshing = false
    /// The server-computed scores, read after the first paint (an edge function; Home never waits on it). Nil until read, or when unreachable.
    private(set) var scores: MemberScores?
    private(set) var scoresLoading = false

    /// A re-appearing Home re-reads only when what it holds is older than this (like `TrendsService.staleAfter`).
    static let staleAfter: TimeInterval = 60
    @ObservationIgnored private var loadedAt: Date?
    @ObservationIgnored private var loadedVersion = 0
    @ObservationIgnored private var scoresTask: Task<Void, Never>?
    @ObservationIgnored private var wearablesTask: Task<Void, Never>?
    /// Hours per night, oldest first (≤ 14), and last night's hours — read after the first paint, fail-soft: empty / nil on any miss.
    private(set) var sleepNights: [Double] = []
    private(set) var lastNightSleep: Double?

    private let members: MemberService
    private let dashboard: DashboardService
    private let auth: AuthService
    private let messaging: MessagingService?
    private let freshness: DataFreshness?
    private let wearables: WearableService?
    private let now: @Sendable () -> Date

    init(members: MemberService, dashboard: DashboardService, auth: AuthService, messaging: MessagingService? = nil,
         freshness: DataFreshness? = nil, wearables: WearableService? = nil, now: @escaping @Sendable () -> Date = { Date() }) {
        self.freshness = freshness
        self.wearables = wearables
        self.now = now
        self.members = members
        self.dashboard = dashboard
        self.auth = auth
        self.messaging = messaging
    }

    /// Nothing loaded yet, older than `staleAfter`, or a write Home shows happened since the last read.
    var isStale: Bool {
        guard let loadedAt else { return true }
        return now().timeIntervalSince(loadedAt) > Self.staleAfter || (freshness?.homeVersion ?? 0) != loadedVersion
    }

    /// Back on Home with data already on screen: re-read only when stale. Pull-to-refresh and retries call `load` directly.
    func loadIfStale() async {
        guard state.value != nil, isStale else { return }
        await load(refresh: true)
    }

    func load(refresh: Bool = false, force: Bool = false) async {
        if refresh { isRefreshing = true } else if state.value == nil { state = .loading }
        defer { isRefreshing = false }
        let versionAtStart = freshness?.homeVersion ?? 0   // a write that lands mid-read keeps Home stale
        do {
            let member = try await members.currentMember(forceRefresh: force)
            // The nudge rides its own read and fails soft to 0: Home never waits on it.
            async let fresh = messaging?.unopenedSentCount() ?? 0
            async let team = messaging?.careTeam() ?? .empty
            async let last = messaging?.lastMessage()
            let today = try await dashboard.today(patientId: member.patientId)
            blocker = nil
            state = .loaded(Content(member: member, today: today, newResources: await fresh, careTeam: await team, lastMessage: await last))
            loadedAt = now()
            loadedVersion = versionAtStart
            loadScores()
            loadWearables(patientId: member.patientId)
        } catch MemberService.MemberError.notRegistered {
            blocker = .notRegistered
            state = .empty
        } catch let error as AppError {
            Log.error(error, in: Log.data, context: "home.load")
            if case .unauthorized = error { await auth.handleUnauthorized(); return }
            if state.value == nil { state = .failed(error) }
        } catch {
            Log.data.error("home.load: \(String(describing: error), privacy: .public)")
            if state.value == nil { state = .failed(.unknown(detail: String(describing: error))) }
        }
    }

    /// The scores fill in after the first paint, with their own loading flag; a failure leaves them nil.
    private func loadScores() {
        scoresTask?.cancel()
        scoresLoading = true
        let dashboard = self.dashboard
        scoresTask = Task { [weak self] in
            let read = await dashboard.scores()
            guard !Task.isCancelled, let self else { return }
            self.scores = read ?? self.scores
            self.scoresLoading = false
        }
    }

    /// The sleep tile's nights and last night, from what the wearables hold (server rows of any source; Apple Health on this
    /// phone for last night). Never blocks or fails Home: on any miss the arrays stay as they were.
    private func loadWearables(patientId: String) {
        guard let wearables else { return }
        wearablesTask?.cancel()
        wearablesTask = Task { [weak self] in
            async let recent = wearables.recentDays(patientId: patientId)
            async let local = wearables.lastNightSleepHours()
            let days = await recent.sorted { $0.date < $1.date }
            let nights = days.compactMap(\.sleepHours).filter { $0 > 0 }
            let last = await local
            guard !Task.isCancelled, let self else { return }
            self.sleepNights = Array(nights.suffix(HomeTiles.maxPoints))
            self.lastNightSleep = last ?? nights.last
        }
    }

    /// The six glass tiles, built from what Home already holds. Reads the habits / supplements / wearable snapshot the caller
    /// passes, so the view re-renders when they change.
    func tiles(content: Content, routine: RoutineSummary?, supplements: [SupplementLogic.Row], snapshot: HealthSnapshot?,
               calendar: Calendar = .current) -> [HomeTile] {
        let today = content.today
        #if DEBUG
        if Showcase.isOn { return HomeTiles.build(Self.showcaseInput()) }
        #endif
        var input = HomeTilesInput(today: today.day)
        input.checkinHistory = HomeTilesInput.days(from: today.history, today: today.checkin)
        if let routine { input.routineDone = routine.done; input.routineTotal = routine.total; input.routineStreak = routine.streak }
        input.supplements = HomeTilesInput.supplements(from: supplements)
        input.sleepNights = sleepNights
        input.lastNightSleepHours = lastNightSleep
        let nowDate = now()
        input.weekdayIndex = HomeTilesInput.weekdayIndex(of: nowDate, calendar: calendar)
        if let steps = snapshot?.stat(.steps) {
            input.stepsToday = steps.today
            input.stepsWeek = Self.stepsWeek(series: steps.series, now: nowDate, calendar: calendar)
        }
        return HomeTiles.build(input)
    }

    /// The routine's "X of Y done" and its best running streak, for the actions tile.
    struct RoutineSummary: Equatable, Sendable {
        let done: Int
        let total: Int
        let streak: Int
    }

    /// Mon…Sun of this week from the snapshot's last eight days (oldest first, today last); days not yet lived stay nil.
    static func stepsWeek(series: [Double?], now: Date, calendar: Calendar) -> [Double?] {
        guard !series.isEmpty else { return [] }
        let todayIndex = HomeTilesInput.weekdayIndex(of: now, calendar: calendar)
        var week = [Double?](repeating: nil, count: 7)
        for (i, value) in series.enumerated() {
            let back = series.count - 1 - i
            guard back <= todayIndex else { continue }   // before this Monday
            week[todayIndex - back] = value
        }
        return week
    }

    #if DEBUG
    /// The showcase member's tiles (Marie, no network): filled, so the screenshots show every chart.
    private static func showcaseInput() -> HomeTilesInput {
        var input = HomeTilesInput(today: ShowcaseData.day(0))
        let energies = [55, 60, 48, 66, 70, 62, 58, 74, 68, 72, 64, 70, 76, 72]
        input.checkinHistory = energies.enumerated().map { i, e in
            .init(day: ShowcaseData.day(i - (energies.count - 1)), energy: e, gut: i == energies.count - 1 ? 78 : 70)
        }
        input.routineDone = 5; input.routineTotal = 8; input.routineStreak = 4
        input.supplements = [
            .init(momentId: SupplementMoment.morning.rawValue, label: SupplementMoment.morning.displayName, taken: true),
            .init(momentId: SupplementMoment.noon.rawValue, label: SupplementMoment.noon.displayName, taken: true),
            .init(momentId: SupplementMoment.evening.rawValue, label: SupplementMoment.evening.displayName, taken: false),
            .init(momentId: SupplementMoment.bedtime.rawValue, label: SupplementMoment.bedtime.displayName, taken: false),
        ]
        input.sleepNights = [6.8, 7.1, 6.4, 7.5, 7.0, 6.2, 7.8, 7.4, 6.9, 7.2, 6.6, 7.6, 7.0, 7.2]
        input.lastNightSleepHours = 7.2
        input.stepsToday = 6420
        input.stepsWeek = [8200, 9100, 5400, 7600, 6420, nil, nil]
        input.weekdayIndex = 4
        return input
    }
    #endif

    var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return String(localized: "home.greeting.morning", defaultValue: "Good morning")
        case 12..<18: return String(localized: "home.greeting.afternoon", defaultValue: "Good afternoon")
        default: return String(localized: "home.greeting.evening", defaultValue: "Good evening")
        }
    }
}
