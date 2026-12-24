import Foundation

// The Habit Loop on the phone — the clinician's prescribed habits, checked off day by day.
//
// The model: THE CLINICIAN DECIDES, THE SOFTWARE REVEALS (Expo `docs/prd/2026-08-16-habit-loop-design.md`).
// A habit reaches a member only when its care-plan item is patient-visible and approved — enforced by RLS on
// `habits`, not by anything here. The phone's only autonomous act is arithmetic: which habits are due today
// (their RRULE), which are done (a completion row), how long the run is. Nothing below reads a health signal.
//
// `HabitEngine` is a line-for-line port of the Expo pure modules (`lib/plan/{slots,streaks,today,derive,
// plan-headline,day-math}.ts`, `lib/report/rrule-lite.ts`): explicit `YYYY-MM-DD` days, no clock, no I/O.

/// The three moments of the day a habit can belong to; a habit with no slot is "Anytime".
enum HabitSlot: String, Sendable, Hashable, CaseIterable {
    case morning, midday, evening

    static let order: [HabitSlot] = [.morning, .midday, .evening]
    var rank: Int { Self.order.firstIndex(of: self) ?? 0 }

    /// Which routine "now" falls in (patient-local hour), the owner's windows (2026-10-06): the morning routine
    /// 6:00–10:00, the day 10:00–18:00, the evening from 18:00 into the night. Before 6:00 is still the morning
    /// to come: the day key is already the new day, so last night's evening is not offered again.
    static func current(hour: Int) -> HabitSlot {
        if hour < 10 { return .morning }
        if hour < 18 { return .midday }
        return .evening
    }

    /// The routine's name on Home ("Morning routine" · "During the day" · "Evening routine").
    var routineTitle: String {
        switch self {
        case .morning: String(localized: "routine.morning", defaultValue: "Morning routine")
        case .midday: String(localized: "routine.day", defaultValue: "During the day")
        case .evening: String(localized: "routine.evening", defaultValue: "Evening routine")
        }
    }

    /// The routine's symbol on Home.
    var symbol: String {
        switch self {
        case .morning: "sunrise"
        case .midday: "sun.max"
        case .evening: "moon.stars"
        }
    }

    /// The routine's window, as the member reads it.
    var window: String {
        switch self {
        case .morning: String(localized: "routine.window.morning", defaultValue: "6:00 – 10:00")
        case .midday: String(localized: "routine.window.day", defaultValue: "10:00 – 18:00")
        case .evening: String(localized: "routine.window.evening", defaultValue: "From 18:00")
        }
    }

    /// The most actions a routine holds (owner, 2026-10-06): three in the morning, six over the day, three in
    /// the evening. A new member starts at `newMemberCap` in each (`RoutineRules`).
    var cap: Int {
        switch self {
        case .morning: 3
        case .midday: 6
        case .evening: 3
        }
    }

    var label: String {
        switch self {
        case .morning: String(localized: "plan.slot.morning", defaultValue: "Morning")
        case .midday: String(localized: "plan.slot.midday", defaultValue: "Midday")
        case .evening: String(localized: "plan.slot.evening", defaultValue: "Evening")
        }
    }
}

/// One `habits` row the member may read (RLS: own, not cancelled, and — when prescribed — its item approved).
struct HabitRow: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let carePlanItemId: String?
    let title: String
    let description: String?
    /// RFC-5545 RRULE, `FREQ=DAILY` / `FREQ=WEEKLY;BYDAY=…` (with or without the `RRULE:` prefix); nil = daily.
    let frequencyRule: String?
    /// `active` · `paused` · `completed` (cancelled rows never arrive).
    let status: String
    /// `prescribed` (the clinician's, behind a care-plan item) or `self_initiated` (the member's own).
    let source: String
    let pillar: String?
    /// `morning` · `midday` · `evening`; nil or unknown = Anytime.
    let slot: String?
    /// Sequencing: visible today only once this other habit is done today (broken chains fail SAFE → visible).
    let appearsAfterHabitId: String?
    let easyTitle: String?
    let easyDescription: String?
    let revTitle: String?
    let revDescription: String?
    /// ISO timestamp — nothing is due before the habit existed.
    let createdAt: String
    /// The action card this habit opens (`habit_bank`, read live). Nil = the habit's own words only.
    var habitBankId: String? = nil
    /// The member day the habit reached its current card on its ladder (`member_level_up`); nil = since created.
    var levelSince: String? = nil
    /// The clinician keeps this habit at its current level.
    var levelLocked: Bool? = nil
    /// The habit's own "why" (`habits.general_why`): what the card page shows when its card says nothing, or it has
    /// no card.
    var generalWhy: String? = nil
    /// The habit's own links (`habits.resources`), added to its card's.
    var resources: HabitLinks? = nil
    /// The training session this habit prescribes (the sports module: CLINICAL's care-plan item kind `training_session`),
    /// read from a top-level `training_session_id` when `habits` carries one.
    /// CLINICAL confirmed the column: `habits.training_session_id` (uuid, nullable), selected via `HabitRow.trainingColumns`.
    /// The jsonb `meta` fallback below is kept only as a lenient second source.
    var trainingSessionId: String? = nil
    /// A jsonb `meta` column, read leniently, for the case where the link travels there as `{"training_session_id": …}`.
    var meta: HabitMeta? = nil

    /// Extra `habits` columns the training link needs in the select list. The column must exist in CM OS before this build
    /// ships: selecting a missing column fails the whole habits read (set to nil to turn the link off).
    static let trainingColumns: String? = "training_session_id"

    /// The training session this habit opens, from either place; nil for any other habit.
    var linkedTrainingSessionId: String? {
        for raw in [trainingSessionId, meta?.trainingSessionId] {
            if let id = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty { return id }
        }
        return nil
    }

    var slotValue: HabitSlot? { slot.flatMap(HabitSlot.init(rawValue:)) }
    var isActive: Bool { status == "active" }
    var isSelfInitiated: Bool { source == "self_initiated" }
    /// `YYYY-MM-DD` of `createdAt`.
    var createdDay: String { String(createdAt.prefix(10)) }
}

/// The jsonb `meta` of a habit, read for one key only (`training_session_id`); anything else in it is ignored and a
/// malformed value reads as empty, so a stray row never fails the whole plan.
struct HabitMeta: Decodable, Sendable, Equatable {
    var trainingSessionId: String?

    init(trainingSessionId: String? = nil) { self.trainingSessionId = trainingSessionId }

    private struct Key: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { return nil }
    }

    init(from decoder: Decoder) throws {
        guard let container = try? decoder.container(keyedBy: Key.self) else { return }
        // The decoder's snake-case conversion may or may not have run: look for both spellings.
        for name in ["trainingSessionId", "training_session_id"] {
            if let key = Key(stringValue: name), let value = try? container.decodeIfPresent(String.self, forKey: key) {
                trainingSessionId = value
                return
            }
        }
    }
}

/// A habit's own links, `habits.resources`: `[{ kind, title, url, source, minutes }]` (the Expo app's
/// `parseResources` shape). Read leniently: a malformed entry reads as empty, and a value that is not a list reads as
/// no links, so a stray row never fails the whole plan.
struct HabitLinks: Decodable, Sendable, Equatable {
    struct Entry: Decodable, Sendable, Equatable {
        var kind: String?
        var title: String?
        var url: String?

        init(kind: String? = nil, title: String? = nil, url: String? = nil) {
            self.kind = kind
            self.title = title
            self.url = url
        }

        init(from decoder: Decoder) throws {
            let container = try? decoder.container(keyedBy: Key.self)
            func text(_ key: Key) -> String? {
                guard let container else { return nil }
                return try? container.decodeIfPresent(String.self, forKey: key)
            }
            kind = text(.kind)
            title = text(.title)
            url = text(.url)
        }

        private enum Key: String, CodingKey { case kind, title, url }
    }

    var entries: [Entry]

    init(_ entries: [Entry]) { self.entries = entries }

    init(from decoder: Decoder) throws {
        entries = (try? decoder.singleValueContainer().decode([Entry].self)) ?? []
    }
}

/// One `habit_completions` row (the member's own; `completion_date` is the live column).
struct HabitCompletionRow: Decodable, Sendable, Equatable {
    let id: String
    let habitId: String
    let completionDate: String
    /// When it was ticked. Nil from a read that does not ask for it.
    var completedAt: Date? = nil
    var day: String { String(completionDate.prefix(10)) }

    /// Minutes after midnight, for a tick given on its own day.
    func minute(calendar: Calendar = .current) -> Int? {
        guard let completedAt, ISO8601.dayString(completedAt, calendar: calendar) == day else { return nil }
        return DrinkLogic.minute(of: completedAt, calendar: calendar)
    }
}

/// The active `care_plans` header — patient-renderable columns only.
struct HabitPlanHeader: Decodable, Sendable, Equatable {
    let id: String
    let title: String?
    let startDate: String?
    /// Clinician-authored, patient-facing ("Getting towards more stamina") — the headline ladder's first rung.
    let objectiveLine: String?
}

/// One `care_plan_phases` row, patient-renderable columns only (`gate_criteria` is clinician prose, never read).
struct HabitPlanPhase: Decodable, Sendable, Equatable {
    let phaseKey: String
    let weekStart: Int
    let weekEnd: Int?
    let title: String?
    let summary: String?
}

/// Everything the Home card needs for one day, in one value.
struct HabitPlan: Sendable, Equatable {
    /// `YYYY-MM-DD` — the member's own day.
    let day: String
    let header: HabitPlanHeader?
    let phases: [HabitPlanPhase]
    /// Own habits, not cancelled, in creation order.
    let habits: [HabitRow]
    /// The trailing `HabitEngine.completionsLookbackDays` of completions, today included.
    var completions: [HabitCompletionRow]
    /// The plan's patient-visible goals (`care_plan_goals.statement`, in order) — "My health plan" on Home.
    var goals: [String] = []
    /// The clinician's current priorities: the plan items flagged `is_weekly_focus`, as the member reads them.
    var priorities: [String] = []
    /// The care-plan item ids behind those priorities — a habit whose `care_plan_item_id` is here is "this week's focus".
    var focusItemIds: Set<String> = []
    /// The published action cards the habits point at, by `habit_bank` id (absent = unpublished or none).
    var cards: [String: ActionCardRow] = [:]

    var activeHabits: [HabitRow] { habits.filter(\.isActive) }
}

/// Which version of a habit the day shows: as the clinician wrote it, its gentler version, or a step further.
enum HabitFace: Sendable, Equatable {
    case standard, easy, progression
}

/// One line of the Home card: a habit due today, as the member acts on it.
struct HabitAction: Sendable, Equatable, Identifiable {
    /// The HABIT's id, whatever face it shows: an easy-day check-off counts fully.
    let id: String
    let title: String
    let detail: String?
    let slot: HabitSlot?
    /// Today's completion row when done — the undo handle; nil = not done.
    let completionId: String?
    /// Consecutive due days done, today included when done (≥ 2 is worth showing).
    let streak: Int
    var face: HabitFace = .standard
    /// The habit's action card: its type and duration show under the title on Home.
    var cardKind: ActionCardKind? = nil
    var durationMin: Int? = nil

    var done: Bool { completionId != nil }
}

/// Pure arithmetic over the rows. Every date is an explicit `YYYY-MM-DD`; there is no clock in here.
enum HabitEngine {
    /// Trailing completion history fetched for streaks (the Expo `COMPLETIONS_LOOKBACK_DAYS`).
    static let completionsLookbackDays = 70
    /// The flame shows its number from the first day done (owner, 2026-10-06: a flame on every action; the Expo
    /// app waited for two). Below it the flame is drawn empty, never as a lost streak.
    static let streakBadgeMin = 1
    /// Hard cap on the backward walk so pathological rules stay bounded.
    static let streakWalkCapDays = 365
    /// Hard cap on the sequencing chain walk so cyclic data stays bounded.
    static let sequenceHopCap = 20

    // MARK: Day math (UTC midnight, like the Expo `day-math.ts` — a day key is a key, not a moment)

    private static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    static func date(_ day: String) -> Date? {
        let parts = day.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return utc.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    static func dayString(_ date: Date) -> String {
        let c = utc.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// `day` shifted by `delta` calendar days (negative = earlier). An unparseable day comes back unchanged.
    static func shift(_ day: String, by delta: Int) -> String {
        guard let d = date(day), let shifted = utc.date(byAdding: .day, value: delta, to: d) else { return day }
        return dayString(shifted)
    }

    /// Whole days from `a` to `b` (positive when `b` is later); nil when either does not parse.
    static func daysBetween(_ a: String, _ b: String) -> Int? {
        guard let da = date(a), let db = date(b) else { return nil }
        return utc.dateComponents([.day], from: da, to: db).day
    }

    /// 0 = Sunday … 6 = Saturday (the RRULE BYDAY codes).
    static func weekday(_ day: String) -> Int? {
        date(day).map { utc.component(.weekday, from: $0) - 1 }
    }

    // MARK: RRULE (the Expo `rrule-lite.ts`, line for line)

    struct DueRule: Equatable, Sendable {
        enum Freq: Sendable { case daily, weekly, unknown }
        var freq: Freq = .unknown
        var interval = 1
        /// 0 (Sun) – 6 (Sat); empty = unspecified.
        var byday: [Int] = []
    }

    private static let bydayCode: [String: Int] = ["SU": 0, "MO": 1, "TU": 2, "WE": 3, "TH": 4, "FR": 5, "SA": 6]

    /// `FREQ=DAILY` and `FREQ=WEEKLY` with `BYDAY` / `INTERVAL` — everything the clinical push pipeline emits.
    /// Anything else parses as `unknown`, which counts as due every day: a prescribed action is never hidden
    /// by a rule the phone cannot read.
    static func parseRule(_ rule: String?) -> DueRule {
        var out = DueRule()
        guard let rule, !rule.isEmpty else { return out }
        let body = rule.hasPrefix("RRULE:") || rule.hasPrefix("rrule:") ? String(rule.dropFirst(6)) : rule
        for part in body.trimmingCharacters(in: .whitespaces).split(separator: ";") {
            let kv = part.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces).uppercased() }
            let key = kv.first ?? "", value = kv.count > 1 ? kv[1] : ""
            switch key {
            case "FREQ": out.freq = value == "DAILY" ? .daily : value == "WEEKLY" ? .weekly : .unknown
            case "INTERVAL": if let n = Int(value), n >= 1 { out.interval = n }
            case "BYDAY": out.byday = value.split(separator: ",").compactMap { bydayCode[String($0)] }
            default: break
            }
        }
        return out
    }

    /// Is a habit with this rule due on `day`? Nothing is due before `start` (the habit's creation day).
    static func isDue(_ rule: String?, on day: String, start: String?) -> Bool {
        let r = parseRule(rule)
        let sinceStart = start.flatMap { daysBetween($0, day) }
        if let sinceStart, sinceStart < 0 { return false }
        switch r.freq {
        case .unknown: return true
        case .daily:
            if r.interval > 1, let sinceStart { return sinceStart % r.interval == 0 }
            return true
        case .weekly:
            guard let dow = weekday(day) else { return true }
            let dayOk: Bool
            if !r.byday.isEmpty { dayOk = r.byday.contains(dow) }
            else if let start, let startDow = weekday(start) { dayOk = dow == startDow }
            else { dayOk = true }
            guard dayOk else { return false }
            if r.interval > 1, let sinceStart { return (sinceStart / 7) % r.interval == 0 }
            return true
        }
    }

    // MARK: Completions

    /// Habit ids with a completion on `day`.
    static func doneIds(_ completions: [HabitCompletionRow], on day: String) -> Set<String> {
        Set(completions.filter { $0.day == day }.map(\.habitId))
    }

    /// The completion row for a habit on a day — undo needs the row, not a re-query.
    static func completionId(_ completions: [HabitCompletionRow], habit: String, on day: String) -> String? {
        completions.first { $0.habitId == habit && $0.day == day }?.id
    }

    /// Consecutive DUE days done, walking back from today. Non-due days never break a streak, days before the
    /// habit existed are not due, and today due-but-undone is PENDING, not a miss: the walk starts at yesterday.
    static func currentStreak(_ habit: HabitRow, completions: [HabitCompletionRow], today: String) -> Int {
        let done = Set(completions.filter { $0.habitId == habit.id }.map(\.day))
        let start = habit.createdDay
        var streak = 0
        if isDue(habit.frequencyRule, on: today, start: start), done.contains(today) { streak += 1 }
        for back in 1...streakWalkCapDays {
            let day = shift(today, by: -back)
            if day < start { break }
            if !isDue(habit.frequencyRule, on: day, start: start) { continue }
            if !done.contains(day) { break }
            streak += 1
        }
        return streak
    }

    // MARK: Sequencing (the Expo `slots.visibleToday`)

    /// A habit with `appearsAfterHabitId` shows only once that habit is done today. Broken chains fail SAFE:
    /// a dangling reference, a cycle, or a chain longer than the cap all read as visible — bad data never hides
    /// a prescribed habit. An intact chain whose predecessor is undone is genuinely pending → hidden.
    static func visibleToday(_ habit: HabitRow, in habits: [HabitRow], doneIds: Set<String>) -> Bool {
        guard let afterId = habit.appearsAfterHabitId else { return true }
        let byId = Dictionary(habits.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        guard let first = byId[afterId] else { return true }
        if doneIds.contains(first.id) { return true }
        var visited: Set<String> = [habit.id, first.id]
        var current = first
        for _ in 0..<sequenceHopCap {
            guard let nextId = current.appearsAfterHabitId else { return false }
            if visited.contains(nextId) { return true }
            guard let next = byId[nextId] else { return false }
            visited.insert(nextId)
            current = next
        }
        return true
    }

    // MARK: Words

    /// Does this habit show its card's words? A member's OWN habit does: its stored title was frozen in one language
    /// when it was added — by the member, by the default morning routine, or by a level-up — while the card holds
    /// both. So does any habit moved up its ladder (`levelSince` set): `member_level_up` replaced its words with the
    /// card's English, so they are no longer the clinician's. Any other prescribed habit keeps the clinician's words.
    static func followsCard(_ habit: HabitRow) -> Bool {
        habit.isSelfInitiated || habit.levelSince != nil
    }

    /// The words a habit shows: its live card's, in the app's language, when it follows the card (`followsCard`).
    /// Its gentler and further versions come with them, so an own habit's faces are the card's too.
    static func words(_ habit: HabitRow, card: ActionCardRow?, locale: String) -> HabitRow {
        guard followsCard(habit), let card else { return habit }
        func pick(_ en: String?, _ fr: String?) -> String? { ActionCardLogic.pick(en, fr, locale: locale) }
        var shown = HabitRow(
            id: habit.id, carePlanItemId: habit.carePlanItemId,
            title: pick(card.title, card.titleFr) ?? habit.title,
            description: pick(card.description, card.descriptionFr) ?? habit.description,
            frequencyRule: habit.frequencyRule, status: habit.status, source: habit.source, pillar: habit.pillar,
            slot: habit.slot, appearsAfterHabitId: habit.appearsAfterHabitId,
            easyTitle: pick(card.easyTitle, card.easyTitleFr) ?? habit.easyTitle,
            easyDescription: pick(card.easyDescription, card.easyDescriptionFr) ?? habit.easyDescription,
            revTitle: pick(card.revTitle, card.revTitleFr) ?? habit.revTitle,
            revDescription: pick(card.revDescription, card.revDescriptionFr) ?? habit.revDescription,
            createdAt: habit.createdAt, habitBankId: habit.habitBankId)
        shown.levelSince = habit.levelSince
        shown.levelLocked = habit.levelLocked
        shown.generalWhy = habit.generalWhy
        shown.resources = habit.resources
        shown.trainingSessionId = habit.trainingSessionId
        shown.meta = habit.meta
        return shown
    }

    // MARK: Faces

    /// The face a habit shows today (the Expo `habitAction`): its gentler version on a low day, a step further on
    /// a high day — when the clinician wrote them — and itself otherwise. The band is the server's read of the
    /// day (`TodayFocus.readiness`), the same one the focus was decided on; nothing here reads a health signal.
    /// The completion identity never changes: an easy-day check-off counts fully towards streaks and gates.
    static func face(_ habit: HabitRow, band: ReadinessBand?) -> (title: String, detail: String?, face: HabitFace) {
        if band == .low, let easy = habit.easyTitle { return (easy, habit.easyDescription ?? habit.description, .easy) }
        if band == .high, let further = habit.revTitle { return (further, habit.revDescription ?? habit.description, .progression) }
        return (habit.title, habit.description, .standard)
    }

    // MARK: Today

    /// The habits to act on today: the CURRENT moment's first, then Anytime, then the moments still ahead, then
    /// the earlier moments' done ones — completed work never disappears. An earlier moment's habit left undone
    /// is not carried as catch-up (owner, 2026-09-30: the right action at the right time; a skipped morning
    /// action does not hang around all afternoon — it can be corrected later elsewhere). Only active habits due
    /// today, with sequencing applied, each on the face the day's band calls for. Stable: a row does not move
    /// when it is checked off.
    static func todayActions(_ plan: HabitPlan, hour: Int, band: ReadinessBand? = nil, locale: String = TodayFocus.locale()) -> [HabitAction] {
        let now = HabitSlot.current(hour: hour)
        let done = doneIds(plan.completions, on: plan.day)
        let due = plan.activeHabits.filter { isDue($0.frequencyRule, on: plan.day, start: $0.createdDay) }
        var current: [HabitAction] = [], anytime: [HabitAction] = []
        var later: [HabitSlot: [HabitAction]] = [:]
        var earlierDone: [HabitAction] = []

        for habit in due where visibleToday(habit, in: plan.habits, doneIds: done) {
            let shown = face(words(habit, card: habit.habitBankId.flatMap { plan.cards[$0] }, locale: locale), band: band)
            let action = HabitAction(
                id: habit.id, title: shown.title, detail: shown.detail, slot: habit.slotValue,
                completionId: completionId(plan.completions, habit: habit.id, on: plan.day),
                streak: currentStreak(habit, completions: plan.completions, today: plan.day),
                face: shown.face,
                cardKind: habit.habitBankId.flatMap { plan.cards[$0]?.cardKind }.flatMap(ActionCardKind.init(rawValue:)),
                durationMin: habit.habitBankId.flatMap { plan.cards[$0]?.durationMin }
            )
            guard let slot = action.slot else { anytime.append(action); continue }
            if slot == now { current.append(action) }
            else if slot.rank > now.rank { later[slot, default: []].append(action) }
            else if action.done { earlierDone.append(action) }
        }
        var out = current + anytime
        for slot in HabitSlot.order { out += later[slot] ?? [] }
        return out + earlierDone
    }

    // MARK: The routine of the moment (Home)

    /// Home shows ONE routine: the morning's actions in the morning, the day's during the day, the evening's in the
    /// evening (owner, 2026-10-06). Anytime actions belong to the day. Same rows, faces and order as `todayActions`,
    /// up to the routine's cap; `more` counts the rest, which the plan page still lists.
    struct RoutineNow: Sendable, Equatable {
        let slot: HabitSlot
        let actions: [HabitAction]
        let more: Int
    }

    /// Done and total for the routine's header: its actions, plus — in the morning — the morning check-in, which
    /// opens the morning routine for everyone (owner, 2026-10-12). The check-in is not a habit: no cap counts it.
    /// Does the routine card carry the morning check-in? Always in the morning routine, which it opens (owner,
    /// 2026-10-12). Missed before 10:00, it stays at the top of the day's card until it is done or the morning
    /// check-in's window closes at 14:00 (`MomentSlot.current`), when the daily check-in takes over: a late morning
    /// still gets its sleep and its focus. Only the morning routine counts it (`routineCount`).
    static func showsMorningCheckin(_ slot: HabitSlot, hour: Int, done: Bool) -> Bool {
        if slot == .morning { return true }
        return slot == .midday && !done && MomentSlot.current(hour: hour) == .morning
    }

    static func routineCount(_ routine: RoutineNow, morningCheckinDone: Bool) -> (done: Int, total: Int) {
        let done = routine.actions.filter(\.done).count
        guard routine.slot == .morning else { return (done, routine.actions.count) }
        return (done + (morningCheckinDone ? 1 : 0), routine.actions.count + 1)
    }

    /// `whole`: past the routine's cap too, for the page that shows all of the day's actions.
    static func routineNow(_ plan: HabitPlan, hour: Int, band: ReadinessBand? = nil, whole: Bool = false, locale: String = TodayFocus.locale()) -> RoutineNow {
        let now = HabitSlot.current(hour: hour)
        let cap = whole ? Int.max : now.cap
        let inRoutine = todayActions(plan, hour: hour, band: band, locale: locale).filter { ($0.slot ?? .midday) == now }
        return RoutineNow(slot: now, actions: Array(inRoutine.prefix(cap)), more: whole ? 0 : max(0, inRoutine.count - cap))
    }

    // MARK: The line above the habits (the Expo `plan-headline.ts`)

    /// `title` is clinical-voice and often auto-generated ("Care plan — 2026-08-15") — never a member's headline.
    static func isGenericPlanTitle(_ title: String?) -> Bool {
        let t = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return true }
        if t.range(of: #"^care\s*plan\b"#, options: [.regularExpression, .caseInsensitive]) != nil { return true }
        if t.range(of: #"^untitled"#, options: [.regularExpression, .caseInsensitive]) != nil { return true }
        if t.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil { return true }
        return false
    }

    /// The week the member is in (1-based) — nil before the plan started or without a start date.
    static func planWeek(start: String?, today: String) -> Int? {
        guard let start, let days = daysBetween(start, today), days >= 0 else { return nil }
        return days / 7 + 1
    }

    /// The phase covering this week, when the clinician wrote phases.
    static func currentPhase(_ phases: [HabitPlanPhase], start: String?, today: String) -> HabitPlanPhase? {
        guard let week = planWeek(start: start, today: today) else { return nil }
        return phases.first { $0.weekStart <= week && (($0.weekEnd ?? Int.max) >= week) }
    }

    /// Pillars in tie-break order, so a headline never flickers between two equally weighted pillars.
    static let headlinePillarOrder = ["sleep", "nutrition", "exercise", "mind", "emotion", "recovery"]

    /// Descriptive, never promissory: each names what the person is PRACTISING. An outcome-shaped line
    /// ("Managing your bloating") may only ever come from the clinician's `objective_line`.
    static func pillarHeadline(_ pillar: String) -> String? {
        switch pillar {
        case "sleep": String(localized: "plan.headline.sleep", defaultValue: "Your evenings, one night at a time")
        case "nutrition": String(localized: "plan.headline.nutrition", defaultValue: "Eating steadier, day by day")
        case "exercise": String(localized: "plan.headline.exercise", defaultValue: "Moving a little every day")
        case "mind": String(localized: "plan.headline.mind", defaultValue: "A quieter head, day by day")
        case "emotion": String(localized: "plan.headline.emotion", defaultValue: "Room for how you feel")
        case "recovery": String(localized: "plan.headline.recovery", defaultValue: "Proper rest, on purpose")
        default: nil
        }
    }

    /// The headline, by a fixed ladder: the clinician's objective line → the current phase's title → the plan
    /// title when it isn't generic → a line describing the dominant pillar of the active habits → "the habits
    /// you chose" when every habit is the member's own → the neutral default.
    static func headline(_ plan: HabitPlan) -> String {
        if let objective = plan.header?.objectiveLine?.trimmingCharacters(in: .whitespacesAndNewlines), !objective.isEmpty { return objective }
        if let phase = currentPhase(plan.phases, start: plan.header?.startDate, today: plan.day)?.title?.trimmingCharacters(in: .whitespacesAndNewlines), !phase.isEmpty { return phase }
        if let title = plan.header?.title?.trimmingCharacters(in: .whitespacesAndNewlines), !isGenericPlanTitle(title) { return title }

        let active = plan.activeHabits
        let fallback = String(localized: "plan.headline.default", defaultValue: "Today from your plan")
        if active.isEmpty { return fallback }
        var counts: [String: Int] = [:]
        for h in active { if let p = h.pillar, headlinePillarOrder.contains(p) { counts[p, default: 0] += 1 } }
        var best: String?
        for p in headlinePillarOrder {
            let n = counts[p] ?? 0
            if n > 0, best == nil || n > (counts[best!] ?? 0) { best = p }
        }
        if let best, let line = pillarHeadline(best) { return line }
        return active.allSatisfy(\.isSelfInitiated)
            ? String(localized: "plan.headline.selfOnly", defaultValue: "The habits you chose")
            : fallback
    }

    /// The line under the headline: the current moment's count when it has habits, the day's count otherwise,
    /// and "all done" when nothing is left.
    static func subtitle(_ actions: [HabitAction], hour: Int) -> String {
        let done = actions.filter(\.done).count
        if actions.count - done <= 0 { return String(localized: "plan.allDone", defaultValue: "All done for today ✓") }
        let now = HabitSlot.current(hour: hour)
        let inNow = actions.filter { $0.slot == now }
        if !inNow.isEmpty {
            let nowDone = inNow.filter(\.done).count
            return String(localized: "plan.progress.moment", defaultValue: "\(now.label) · \(nowDone) of \(inNow.count) done")
        }
        return String(localized: "plan.progress.day", defaultValue: "\(done) of \(actions.count) done")
    }
}
