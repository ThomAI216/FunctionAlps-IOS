import Foundation

// The new 14-day trial (owner, 2026-12-27): every day is one theme and the same three steps, read, do, tell. What a day holds is DATA
// (`track_day.plan`); the approved actions, articles and questionnaires stay where they were. A day without a plan still shows its actions.

enum TrialTheme: String, Sendable, CaseIterable {
    case start, food, move, sleep, mind, link, keep
}

/// A guided session of the workout library, and who it is meant for.
struct TrialSession: Sendable, Equatable, Identifiable {
    let id: String
    let titleEn: String
    var titleFr: String?
    var minutes: Int?
    /// nil: for everybody.
    var sex: MemberProfile.Sex?
}

/// One thing to do on a day.
struct TrialDo: Sendable, Equatable, Identifiable {
    /// `action`: one of the day's approved actions, by its key. The others are the app's own parts.
    enum Kind: String, Sendable { case action, checkin, meal, drinks, workout, keep }

    let kind: Kind
    let key: String
    /// The day's step is done when these are.
    var lead = false
    var titleEn: String?
    var titleFr: String?
    var noteEn: String?
    var noteFr: String?
    var minutes: Int?
    var sessions: [TrialSession] = []
    /// Offered beside the one chosen.
    var also: [TrialSession] = []

    var id: String { kind.rawValue + "." + key }
    /// The key its tick is stored under (`track_activity.item_key`); an action keeps its own, so Home ticks the same one.
    var tick: String { kind == .action ? key : "plan." + key }

    /// The session for this member, then what else they may choose.
    func pick(sex: MemberProfile.Sex?) -> (session: TrialSession, others: [TrialSession])? {
        let fits = sessions.filter { $0.sex == nil || $0.sex == sex }
        guard let first = fits.first else { return nil }
        return (first, also)
    }

    func holds(session id: String) -> Bool { (sessions + also).contains { $0.id.lowercased() == id.lowercased() } }
}

/// What the day opens in the app.
struct TrialOpens: Sendable, Equatable {
    let textEn: String
    var textFr: String?
    let to: String
    var url: URL? { URL(string: to) }
}

struct TrialPlan: Sendable, Equatable {
    var theme: TrialTheme
    var shortEn: String?
    var shortFr: String?
    var lineEn: String?
    var lineFr: String?
    var things: [TrialDo] = []
    var opens: TrialOpens?

    static func decode(_ value: JSONValue?) -> TrialPlan? {
        guard case .object(let o)? = value, let theme = o["theme"]?.stringValue.flatMap(TrialTheme.init(rawValue:)) else { return nil }
        var plan = TrialPlan(theme: theme)
        plan.shortEn = o["short_en"]?.stringValue
        plan.shortFr = o["short_fr"]?.stringValue
        plan.lineEn = o["line_en"]?.stringValue
        plan.lineFr = o["line_fr"]?.stringValue
        // A thing this version does not know is left out; the rest of the day stands.
        if case .array(let items)? = o["do"] { plan.things = items.compactMap(thing) }
        if case .object(let p)? = o["opens"], let text = p["text_en"]?.stringValue, let to = p["to"]?.stringValue {
            plan.opens = TrialOpens(textEn: text, textFr: p["text_fr"]?.stringValue, to: to)
        }
        return plan
    }

    private static func thing(_ value: JSONValue) -> TrialDo? {
        guard case .object(let o) = value, let kind = o["kind"]?.stringValue.flatMap(TrialDo.Kind.init(rawValue:)), let key = o["key"]?.stringValue else { return nil }
        var item = TrialDo(kind: kind, key: key)
        item.lead = o["lead"] == .bool(true)
        item.titleEn = o["title_en"]?.stringValue
        item.titleFr = o["title_fr"]?.stringValue
        item.noteEn = o["note_en"]?.stringValue
        item.noteFr = o["note_fr"]?.stringValue
        item.minutes = o["minutes"]?.doubleValue.map { Int($0) }
        item.sessions = sessions(o["sessions"])
        item.also = sessions(o["also"])
        return kind == .workout && item.sessions.isEmpty ? nil : item
    }

    private static func sessions(_ value: JSONValue?) -> [TrialSession] {
        guard case .array(let items)? = value else { return [] }
        return items.compactMap { item in
            guard case .object(let o) = item, let id = o["id"]?.stringValue, let title = o["title_en"]?.stringValue else { return nil }
            return TrialSession(id: id, titleEn: title, titleFr: o["title_fr"]?.stringValue, minutes: o["minutes"]?.doubleValue.map { Int($0) },
                                sex: o["sex"]?.stringValue.flatMap(MemberProfile.Sex.init(rawValue:)))
        }
    }

    /// The day's plan, or one made of its new actions where the practice wrote none.
    static func of(_ day: TrackDay) -> TrialPlan {
        if let plan = day.plan { return plan }
        let themes: [TrialTheme] = [.start, .food, .move, .sleep, .mind, .start, .start, .food, .move, .sleep, .link, .move, .keep, .keep]
        let theme = themes.indices.contains(day.day - 1) ? themes[day.day - 1] : .start
        return TrialPlan(theme: theme, things: day.actions.filter(\.isNew).map { TrialDo(kind: .action, key: $0.key, lead: true) })
    }
}

/// Where a day stands. nil: the day has no such step.
struct TrialProgress: Sendable, Equatable {
    var read: Bool?
    var done: Bool?
    var told: Bool

    var steps: [Bool] { [read, done, told].compactMap { $0 } }
    var isWhole: Bool { !steps.contains(false) }
    var hasBegun: Bool { steps.contains(true) }
}

/// What the member did, as the days need it.
struct TrialRecord: Sendable, Equatable {
    var activity: Set<TrackActivityItem> = []
    var submitted: Set<String> = []
    /// `YYYY-MM-DD`, the member's own calendar.
    var checkins: Set<String> = []
    var meals: Set<String> = []
}

enum TrialLogic {
    /// The calendar day of day `day`, when today is day `current`.
    static func date(of day: Int, current: Int, today: String) -> String { HabitEngine.shift(today, by: day - current) }

    static func isDone(_ thing: TrialDo, day: Int, on date: String, record: TrialRecord) -> Bool {
        if record.activity.contains(TrackActivityItem(day: day, kind: .action, itemKey: thing.tick)) { return true }
        switch thing.kind {
        case .checkin: return record.checkins.contains(date)
        case .meal: return record.meals.contains(date)
        default: return false
        }
    }

    static func progress(_ day: TrackDay, on date: String, record: TrialRecord) -> TrialProgress {
        let leads = TrialPlan.of(day).things.filter(\.lead)
        let read = day.readSlug.map { _ in record.activity.contains(TrackActivityItem(day: day.day, kind: .read, itemKey: "day")) }
        let done = leads.isEmpty ? nil : leads.allSatisfy { isDone($0, day: day.day, on: date, record: record) }
        // A day without questions is told by its check-in.
        let told = day.questionnaireId.map(record.submitted.contains) ?? record.checkins.contains(date)
        return TrialProgress(read: read, done: done, told: told)
    }

    /// The day a finished session belongs to: the latest one reached that offers it and has not got it yet.
    static func day(forSession id: String, days: [TrackDay], current: Int, record: TrialRecord) -> (day: Int, thing: TrialDo)? {
        for day in days.sorted(by: { $0.day > $1.day }) where day.day <= current {
            for thing in TrialPlan.of(day).things where thing.kind == .workout && thing.holds(session: id) {
                if !record.activity.contains(TrackActivityItem(day: day.day, kind: .action, itemKey: thing.tick)) { return (day.day, thing) }
            }
        }
        return nil
    }

    /// One question to a page (owner, 2026-12-27); a plain sentence stays under the question it belongs to.
    static func onePerPage(_ questions: [TrackQuestion]) -> [TrackQuestion] {
        var page = 0
        return questions.enumerated().sorted { a, b in
            (a.element.screen, a.element.position, a.offset) < (b.element.screen, b.element.position, b.offset)
        }.map { _, question in
            let stays = question.kind == .info && page > 0 && question.key != "week1_recap" && question.key != "two_weeks_compare"
            if !stays { page += 1 }
            var moved = question
            moved.screen = page
            return moved
        }
    }

    /// How often an action was ticked, of the days it was there.
    struct Kept: Sendable, Equatable, Identifiable {
        let action: TrackAction
        let done: Int
        let of: Int
        var id: String { action.key }
    }

    /// The actions one can keep (they have a card of the practice), the ones done most often first.
    static func kept(days: [TrackDay], through current: Int, activity: Set<TrackActivityItem>) -> [Kept] {
        guard let last = days.first(where: { $0.day == min(current, 14) }) else { return [] }
        return last.actions.filter { $0.habitBankId != nil }.map { action in
            let there = days.filter { $0.day <= current && $0.actions.contains { $0.key == action.key } }.map(\.day)
            let done = there.filter { activity.contains(TrackActivityItem(day: $0, kind: .action, itemKey: action.key)) }.count
            return Kept(action: action, done: done, of: there.count)
        }
        .enumerated().sorted { a, b in a.element.done == b.element.done ? a.offset < b.offset : a.element.done > b.element.done }.map(\.element)
    }

    /// The first days beside the last: the mean of the answers of each, on the scale the member reads. nil where one side has none.
    struct Change: Sendable, Equatable, Identifiable {
        let signal: TrendSignal
        let before: Double
        let after: Double
        var id: String { signal.rawValue }
    }

    static let compared = 3

    /// `values` run to today, oldest first; `current` is the day of the trial today is (14, or later when the page is opened later).
    static func changes(_ series: [TrendSignal: [Double?]], current: Int) -> [Change] {
        let last = min(current, 14), since = current - last
        return [TrendSignal.energy, .sleep, .focus, .mood, .digestion, .stress].compactMap { signal in
            guard let all = series[signal], all.count >= current, last > compared * 2 else { return nil }
            let days = Array(all.suffix(current).dropLast(since))
            func mean(_ part: ArraySlice<Double?>) -> Double? {
                let known = part.compactMap { $0 }
                return known.isEmpty ? nil : known.reduce(0, +) / Double(known.count) / 10
            }
            guard let before = mean(days.prefix(compared)), let after = mean(days.suffix(compared)) else { return nil }
            return Change(signal: signal, before: before, after: after)
        }
    }
}
