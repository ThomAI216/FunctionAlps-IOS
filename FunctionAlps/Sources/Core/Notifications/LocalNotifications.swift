import Foundation
import UserNotifications

/// UNUserNotificationCenter, the thin way: permission, categories, and "make the pending set equal
/// this plan". Every request we own carries the `fa.` prefix so foreign ones are never touched.
@MainActor
final class LocalNotifications {
    static let prefix = "fa."
    /// A "Later" snooze lives under this id prefix; `apply` leaves it alone.
    static let snoozeIdPrefix = "supp.later."

    private let center = UNUserNotificationCenter.current()

    /// One family of buttons per kind of notification, the server's included (`NoteFamily`).
    func registerCategories() {
        center.setNotificationCategories(Set(NoteFamily.allCases.map { family in
            UNNotificationCategory(identifier: family.rawValue, actions: family.buttons.map { button in
                UNNotificationAction(identifier: button.rawValue, title: button.title, options: button.staysOutside ? [] : [.foreground])
            }, intentIdentifiers: [])
        }))
    }

    /// The words, the picture and the buttons changed (2026-12-31): what an older build left waiting goes once, and the next plan writes it anew.
    func renew(_ defaults: UserDefaults) async {
        let key = "fa.notifications.look", look = 2
        guard defaults.integer(forKey: key) < look else { return }
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.prefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        defaults.set(look, forKey: key)
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    /// Asks once; later calls return the stored answer.
    @discardableResult
    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// Replaces our pending requests with the plan (adds new ids, removes the ones no longer planned).
    func apply(_ plan: [NotificationPlanner.Planned]) async {
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.prefix) }
        let wanted = Set(plan.map { Self.prefix + $0.id })
        let stale = pending.filter { !wanted.contains($0) && !$0.hasPrefix(Self.prefix + Self.snoozeIdPrefix) }
        if !stale.isEmpty { center.removePendingNotificationRequests(withIdentifiers: stale) }
        let existing = Set(pending)
        for p in plan where !existing.contains(Self.prefix + p.id) {
            await add(p)
        }
    }

    /// One request, on top of what is pending (used right after a meal is logged).
    func add(_ p: NotificationPlanner.Planned, now: Bool = false) async {
        let content = UNMutableNotificationContent()
        content.title = p.title
        content.body = p.body
        content.sound = p.kind.isQuiet ? nil : .default
        content.interruptionLevel = p.kind.isQuiet ? .passive : .active
        content.threadIdentifier = p.threadId
        content.attachments = [NotificationPicture.attachment(at: now ? Date() : p.fireAt)].compactMap { $0 }
        content.userInfo = ["route": p.route, "kind": p.kind.rawValue].merging(p.extra) { current, _ in current }
        content.categoryIdentifier = p.kind.family.rawValue
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: p.fireAt)
        let trigger: UNNotificationTrigger? = now ? nil : UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: Self.prefix + p.id, content: content, trigger: trigger))
    }

    /// At once, and only one of them: what was looked for is there. Outside the `fa.` plan, which would take it away.
    func supplementFound() async {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "supp.search.note.title", defaultValue: "I found your supplement")
        content.body = String(localized: "supp.search.note.body", defaultValue: "Have a look and add it.")
        content.sound = .default
        content.threadIdentifier = "supplements"
        content.categoryIdentifier = NoteFamily.words.rawValue
        content.attachments = [NotificationPicture.attachment(at: Date())].compactMap { $0 }
        content.userInfo = ["route": "functionalps://supplements/add", "kind": "supplement-found"]
        try? await center.add(UNNotificationRequest(identifier: "supplement-found", content: content, trigger: nil))
    }

    /// Makes the pending `workout-*` requests equal the plan for `entries`: stale ones removed, wanted ones (re)added.
    /// The `fa.` planner never sees these ids, so neither side touches the other's requests.
    func applyWorkouts(_ entries: [ScheduledWorkout], now: Date = Date()) async {
        let pending = await center.pendingNotificationRequests().map(\.identifier)
        let plan = WorkoutReminders.plan(entries: entries, pendingIds: pending, now: now)
        let gone = plan.removeIds + WorkoutReminders.laterToDrop(entries: entries, pendingIds: pending)
        if !gone.isEmpty { center.removePendingNotificationRequests(withIdentifiers: gone) }
        for r in plan.add {
            let content = UNMutableNotificationContent()
            content.title = r.title
            content.body = r.body
            content.sound = .default
            content.threadIdentifier = "workouts"
            content.categoryIdentifier = NoteFamily.workout.rawValue
            content.attachments = [NotificationPicture.attachment(at: r.fireAt)].compactMap { $0 }
            content.userInfo = ["route": r.route, "kind": "workout", "entry_id": r.entryId, "session_id": r.sessionId]
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: r.fireAt)
            try? await center.add(UNNotificationRequest(identifier: r.id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        }
    }

    /// "In an hour" on a workout's reminder: the same words again.
    func workoutLater(entryId: String, title: String, body: String, route: String, at date: Date) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.threadIdentifier = "workouts"
        content.categoryIdentifier = NoteFamily.workout.rawValue
        content.attachments = [NotificationPicture.attachment(at: date)].compactMap { $0 }
        content.userInfo = ["route": route, "kind": "workout", "entry_id": entryId]
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        try? await center.add(UNNotificationRequest(identifier: WorkoutReminders.laterPrefix + entryId.lowercased(), content: content,
                                                    trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
    }

    func cancel(id: String) {
        center.removePendingNotificationRequests(withIdentifiers: [Self.prefix + id])
        center.removeDeliveredNotifications(withIdentifiers: [Self.prefix + id])
    }

    /// A grouped supplement reminder was answered (ticked in the app or from its button): its delivered banner and
    /// any "Later" snooze for that moment and day go.
    func clearSupplementReminders(moment: String, day: String) async {
        center.removePendingNotificationRequests(withIdentifiers: [Self.prefix + Self.snoozeIdPrefix + moment + "." + day])
        let delivered = await center.deliveredNotifications()
        let ids = delivered.filter {
            let info = $0.request.content.userInfo
            return info["kind"] as? String == NotificationPlanner.Kind.supplements.rawValue && info["moment"] as? String == moment && info["day"] as? String == day
        }.map(\.request.identifier)
        if !ids.isEmpty { center.removeDeliveredNotifications(withIdentifiers: ids) }
    }

    func clearBadge() {
        center.setBadgeCount(0) { _ in }
    }
}
