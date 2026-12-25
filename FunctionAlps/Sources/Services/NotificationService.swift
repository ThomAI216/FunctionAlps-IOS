import Foundation
import Observation
import UIKit
import UserNotifications

/// The phone's notification engine: preferences (CM OS row), the local plan (`NotificationPlanner` →
/// `LocalNotifications`), the APNs token (uploaded to the same row so `push-send` can reach this phone),
/// and taps (→ `AppRouter.open`). Re-planned on every foreground, after every meal or check-in.
@MainActor
@Observable
final class NotificationService {
    private(set) var prefs: NotificationPrefs = .default
    private(set) var authorization: UNAuthorizationStatus = .notDetermined
    private(set) var lastPlanCount = 0
    private(set) var apnsRegistered = false

    private let backend: any FunctionAlpsBackend
    private let local = LocalNotifications()
    private let defaults: UserDefaults
    private var patientId: String?
    private var pendingToken: Data?

    private enum Key {
        static let askedOnce = "fa.notifications.askedOnce"
        static let workoutReminders = "fa.notifications.workoutReminders"
        static let walks = "fa.notifications.walks"
    }

    /// "Workout reminders" (Settings → Notifications): on unless the member turns it off. Kept on this phone — the reminders
    /// are local, built from the calendar the member already reads, so no server column is needed.
    private(set) var workoutRemindersEnabled = true
    /// "Your walks" (Settings → Notifications): on unless turned off, kept on this phone like the workouts.
    private(set) var walksEnabled = true
    /// The day Orbi will have a question, read from his own file on this phone (`OrbiCoachDiary.reminder`).
    var coachDay: @MainActor () -> String? = { nil }
    /// The calendar as last read, so a toggle re-plans without a new read.
    private var workouts: [ScheduledWorkout] = []

    init(backend: any FunctionAlpsBackend, defaults: UserDefaults = .standard) {
        self.backend = backend
        self.defaults = defaults
        self.workoutRemindersEnabled = defaults.object(forKey: Key.workoutReminders) as? Bool ?? true
        self.walksEnabled = defaults.object(forKey: Key.walks) as? Bool ?? true
        local.registerCategories()
    }

    var hasAskedOnce: Bool { defaults.bool(forKey: Key.askedOnce) }

    // MARK: Permission

    /// The system prompt, once, at a moment that makes sense (first meal logged / first check-in / Settings).
    func askIfNeeded() async {
        authorization = await local.authorizationStatus()
        guard authorization == .notDetermined else { return }
        defaults.set(true, forKey: Key.askedOnce)
        _ = await local.requestAuthorization()
        authorization = await local.authorizationStatus()
        if authorization == .authorized { UIApplication.shared.registerForRemoteNotifications() }
    }

    func refreshAuthorization() async {
        authorization = await local.authorizationStatus()
        if authorization == .authorized { UIApplication.shared.registerForRemoteNotifications() }
    }

    // MARK: Preferences

    /// Reads the row once per member (Settings re-reads on open); later calls only flush a waiting token.
    func loadPrefs(patientId: String, force: Bool = false) async {
        let fresh = self.patientId != patientId
        self.patientId = patientId
        if fresh || force, let row = try? await backend.notificationPrefs(patientId: patientId) { prefs = row.prefs }
        if let token = pendingToken { await upload(token: token) }
    }

    func save(_ new: NotificationPrefs) async throws {
        guard let patientId else { return }
        try await backend.saveNotificationPrefs(NotificationPrefsRow.write(new, patientId: patientId))
        prefs = new
    }

    // MARK: APNs token

    func deviceTokenReceived(_ data: Data) {
        pendingToken = data
        Task { await upload(token: data) }
    }

    private func upload(token: Data) async {
        guard let patientId else { return }
        let hex = token.map { String(format: "%02x", $0) }.joined()
        #if DEBUG
        let environment = "sandbox"
        #else
        let environment = "production"
        #endif
        let version = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?") + " (" + (Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?") + ")"
        let write = PushTokenWrite(patientId: patientId, apnsToken: hex, apnsEnvironment: environment, apnsTokenUpdatedAt: ISO8601.string(Date()), devicePlatform: "ios", appVersion: version, timezone: TimeZone.current.identifier)
        if (try? await backend.savePushToken(write)) != nil { apnsRegistered = true; pendingToken = nil }
    }

    // MARK: The local plan

    /// The Foundation Track's reminder plan (nil off the track) — set by Home whenever the track's status changes.
    private(set) var track: TrackReminderPlan?
    /// The last Today the plan was built from, so a track-only change re-plans without dropping it.
    private var lastSnapshot: TodaySnapshot?

    /// The track moved (a new day, a submitted module, the review unlocked): re-plan with it.
    func updateTrack(_ plan: TrackReminderPlan?, wearables: WearableService?) async {
        guard plan != track else { return }
        track = plan
        await replan(snapshot: nil, wearables: wearables)
    }

    /// Rebuilds the pending set from today's state. `snapshot` nil = keep the last known state (e.g. before load).
    /// Reactions for the recent meals are read here (one small PostgREST call) so a rated meal never gets its 2.5 h nudge.
    func replan(snapshot: TodaySnapshot?, wearables: WearableService?) async {
        guard authorization == .authorized || authorization == .provisional else { return }
        if let wearables { lastWearables = wearables }
        let wearables = wearables ?? lastWearables
        var state = NotificationPlanner.State(now: Date())
        state.track = track
        state.supplements = supplements
        state.mealTimes = mealTimes
        state.coachDay = coachDay()
        if let fresh = snapshot { lastSnapshot = fresh }
        // A kept Today counts only while it is still today (an app left open overnight must not carry yesterday's ticks).
        if let snapshot = snapshot ?? lastSnapshot.flatMap({ $0.day == ISO8601.dayString(Date()) ? $0 : nil }) {
            state.momentsDone = Set(snapshot.moments.map(\.slot))
            state.mealsToday = snapshot.meals.map(\.loggedAt)
            let cutoff = Date().addingTimeInterval(-4 * 3600)
            let recent = snapshot.meals.filter { $0.loggedAt > cutoff && $0.isAnalysed }
            var rated: Set<String> = ratedLocally
            if !recent.isEmpty, let patientId, let felt = try? await backend.mealReactions(patientId: patientId, since: cutoff) {
                rated.formUnion(felt.keys)
            }
            state.unratedRecentMeals = recent.filter { !rated.contains($0.id) }.map { (id: $0.id, loggedAt: $0.loggedAt) }
        }
        if let wearables { state.appleHealthConnected = wearables.isConnected; state.appleHealthLastSync = wearables.lastSyncAt }
        let plan = NotificationPlanner.respectingQuietHours(NotificationPlanner.plan(prefs: prefs, state: state), prefs: prefs)
        await local.apply(plan)
        lastPlanCount = plan.count
    }

    // MARK: Workout reminders

    /// The calendar was read: the pending `workout-*` set becomes exactly the plan (`WorkoutReminders.plan`). Without
    /// permission, or with the toggle off, every pending workout reminder is removed and none is added.
    func syncWorkoutReminders(_ entries: [ScheduledWorkout]) async {
        workouts = entries
        authorization = await local.authorizationStatus()
        let allowed = workoutRemindersEnabled && (authorization == .authorized || authorization == .provisional)
        await local.applyWorkouts(allowed ? entries : [])
    }

    func setWorkoutReminders(_ on: Bool) {
        guard on != workoutRemindersEnabled else { return }
        workoutRemindersEnabled = on
        defaults.set(on, forKey: Key.workoutReminders)
        let entries = workouts
        Task { await syncWorkoutReminders(entries) }
    }

    // MARK: Walks

    func setWalks(_ on: Bool) {
        walksEnabled = on
        defaults.set(on, forKey: Key.walks)
    }

    /// A walk after a meal, a long one or a hike was counted: said now, or not at all in quiet hours. A tap opens the quick check-in.
    func walked(_ walk: FoundWalk, mark: String) async {
        let status = await local.authorizationStatus()
        guard walksEnabled, status == .authorized || status == .provisional else { return }
        let now = Date()
        let planned = NotificationPlanner.Planned(id: "walk." + PlanLogic.dayKey(now) + "." + mark, kind: .walk, fireAt: now, title: WalkWords.praise(walk),
                                                  body: WalkWords.question(walk), route: "functionalps://checkin/feel", threadId: "walks")
        guard NotificationPlanner.respectingQuietHours([planned], prefs: prefs).first?.fireAt == now else { return }
        await local.add(planned, now: true)
    }

    // MARK: Supplement reminders

    /// The supplements as last read; the plan groups them by moment (`SupplementReminders`).
    private(set) var supplements: [Supplement] = []
    /// The last wearables handed to a re-plan, so a supplement-only change does not drop the Apple Health nudge.
    @ObservationIgnored private weak var lastWearables: WearableService?

    /// The supplements were read or changed (a tick, a new day): re-plan with them. A ticked moment drops out of
    /// the plan, which removes its pending reminder.
    func updateSupplements(_ list: [Supplement]) async {
        guard list != supplements else { return }
        supplements = list
        await replan(snapshot: nil, wearables: nil)
    }

    // MARK: Meal reminders

    /// The member's own lunch and dinner times (their food life); nil = the fixed ones.
    private(set) var mealTimes: MealReminderTimes?

    /// The week or today's food day changed: the two meal reminders move with it. Never one more than before.
    func updateMealTimes(_ times: MealReminderTimes?) async {
        guard times != mealTimes else { return }
        mealTimes = times
        await replan(snapshot: nil, wearables: nil)
    }

    /// A moment's reminder was answered: its delivered banner and any snooze go.
    func supplementAnswered(moment: SupplementMoment, day: String) async {
        await local.clearSupplementReminders(moment: moment.rawValue, day: day)
    }

    /// The web search ended after its page was left. Its name is not said on the lock screen.
    func supplementFound() async {
        guard authorization == .authorized || authorization == .provisional else { return }
        await local.supplementFound()
    }

    /// "Later" on a supplement reminder: the same text again in half an hour, unless that lands in quiet hours.
    func snoozeSupplements(moment: SupplementMoment, day: String, ids: [String]) async {
        guard authorization == .authorized || authorization == .provisional else { return }
        let names = supplements.filter { ids.contains($0.id) }
        guard !names.isEmpty else { return }
        let fireAt = Date().addingTimeInterval(30 * 60)
        let planned = NotificationPlanner.Planned(
            id: LocalNotifications.snoozeIdPrefix + moment.rawValue + "." + day, kind: .supplements, fireAt: fireAt,
            title: SupplementReminders.title(moment: moment, supplements: names), body: SupplementReminders.body(names),
            route: SupplementReminders.route, threadId: SupplementReminders.threadId,
            extra: ["moment": moment.rawValue, "day": day, "ids": ids.joined(separator: ",")])
        guard NotificationPlanner.respectingQuietHours([planned], prefs: prefs).first?.fireAt == fireAt else { return }
        await local.add(planned)
    }

    /// Meals rated on this phone this session (so a replan racing the write never re-adds the nudge).
    private var ratedLocally: Set<String> = []

    /// A meal was just logged: its 2.5 h follow-up joins the plan without waiting for the next replan.
    func mealLogged(id: String, at: Date) async {
        guard prefs.postMealFollowupEnabled, authorization == .authorized || authorization == .provisional else { return }
        let state = NotificationPlanner.State(now: Date(), unratedRecentMeals: [(id: id, loggedAt: at)])
        var only = NotificationPlanner.plan(prefs: NotificationPrefs(morningEnabled: false, middayEnabled: false, eveningEnabled: false, mealRemindersEnabled: false, postMealFollowupEnabled: true, weeklySummaryEnabled: false), state: state)
        only = NotificationPlanner.respectingQuietHours(only, prefs: prefs)
        // apply() removes what is not in the plan — so merge with the pending set by re-adding just this one.
        for p in only { await local.add(p) }
    }

    func mealRated(id: String) {
        ratedLocally.insert(id)
        local.cancel(id: "\(NotificationPlanner.Kind.mealReaction.rawValue).\(id)")
    }

    /// "Felt fine" tapped on the reaction banner: an 8/10 with zero symptoms, without opening the app.
    func quickFine(mealId: String) {
        mealRated(id: mealId)
        guard let patientId else { return }
        let backend = self.backend
        Task {
            let write = MealReactionWrite(patientId: patientId, mealLogId: mealId, overall: 7, bloating: 0, fullness: 0, gasBurden: 0,
                                          burning: 0, fatigue: 0, digestion: 7, energy: nil,
                                          responses: ["overall": 7, "digestion": 7], reactionFlags: nil, reactionTime: ISO8601.string(Date()))
            do { try await backend.saveMealReaction(write) } catch { Log.data.error("quickFine: \(String(describing: error), privacy: .public)") }
        }
    }

    func momentDone(_ slot: MomentSlot, day: String) {
        let kind: NotificationPlanner.Kind = slot == .morning ? .morningCheckin : slot == .midday ? .middayCheckin : .eveningCheckin
        local.cancel(id: "\(kind.rawValue).\(day)")
    }

    func clearBadge() { local.clearBadge() }

    /// Where a tapped push with no route belongs: its notification row's pointers decide (`NotificationRouting`).
    /// Nil when the row cannot be read or names nothing the app has a page for.
    func route(forNotification id: String) async -> URL? {
        guard let data = try? await backend.notificationData(id: id) else { return nil }
        return NotificationRouting.route(data: data)
    }
}
