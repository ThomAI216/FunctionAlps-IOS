import Foundation

/// What the "Your day" widget knows. The app writes it, the widget only reads it: no account, no network, no health answer in it, just
/// the plan of the day and what is ticked. It is compiled into both, so it stands on Foundation alone.
struct YourDaySnapshot: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable { case meal, move, calm, writing }

    /// The drawing that goes with a thing: the same as on its card in the app.
    enum Art: String, Codable, Sendable { case food, move, walk, breath, mind, sun, sleep, plan }

    /// Something that has its own time: a meal, a session, a quiet moment.
    struct Stop: Codable, Equatable, Sendable {
        let kind: Kind
        let name: String
        let minute: Int
        let length: Int
        /// It happened (a meal that was logged, a walk the watch counted): it keeps its light once passed. Nil = planned.
        var done: Bool? = nil
        /// A drawing of its own, where its kind does not say enough (a walk). Nil = the kind's.
        var art: Art? = nil
        /// Planned, and only so long: minutes after its hour. Then it was not eaten, and leaves nothing. Nil = it leaves a pale trace.
        var open: Int? = nil
    }

    /// The day as it was planned: tomorrow's, until the app is opened.
    struct Usual: Codable, Equatable, Sendable {
        let wake: Int
        let bed: Int
        let stops: [Stop]
    }

    struct Action: Codable, Equatable, Sendable {
        let id: String
        let name: String
        let minute: Int
        /// False when the minute only stands for a part of the day: it is never shown as a time.
        let timed: Bool
        let done: Bool
        var art: Art? = nil
    }

    /// The programme the member is in, for the hours when nothing else is due.
    struct Plan: Codable, Equatable, Sendable {
        let title: String
        let week: Int?
    }

    /// "yyyy-MM-dd": the ticks belong to this day only.
    let date: String
    /// When they really got up, once that is known, and tonight's usual bed.
    let wake: Int
    let bed: Int
    var stops: [Stop]
    var actions: [Action]
    var plan: Plan? = nil
    /// Last night as it was. Nil = the usual one, from bed to waking.
    var night: NightRing? = nil
    var usual: Usual? = nil

    /// Another day than the one it was written on: the usual shape stays, last night and what was done do not.
    func on(_ day: String) -> YourDaySnapshot {
        guard day != date else { return self }
        guard let usual else { return YourDaySnapshot(date: day, wake: wake, bed: bed, stops: stops.filter { $0.done != true }, actions: [], plan: plan) }
        return YourDaySnapshot(date: day, wake: usual.wake, bed: usual.bed, stops: usual.stops, actions: [], plan: plan)
    }
}

extension YourDaySnapshot {
    /// The same day with what was ticked on a widget since.
    func ticked(_ ticks: [OrbiWidgetState.Tick]) -> YourDaySnapshot {
        let mine = ticks.filter { $0.day == date }
        guard !mine.isEmpty else { return self }
        let list: [Action] = actions.map { action in
            guard let tick = mine.last(where: { $0.row == action.id }) else { return action }
            return Action(id: action.id, name: action.name, minute: action.minute, timed: action.timed, done: tick.done, art: action.art)
        }
        var day = self
        day.actions = list
        return day
    }
}

/// The names the phone knows the two "Your day" widgets by: changing one would empty it on everybody's Home Screen.
enum YourDayKind {
    static let circle = "YourDay", arc = "YourDayArc"
    static let all = [circle, arc]
}

/// The day as it stands at one minute. Everything the widget decides is here.
struct YourDayNow: Equatable, Sendable {
    enum Part: Equatable, Sendable { case morning, day, afternoon, evening, night }
    enum Light: Equatable, Sendable { case ahead, now, past }

    struct Row: Equatable, Sendable, Identifiable {
        let id: String
        let name: String
        /// Nil: it has no time of its own.
        let minute: Int?
        let isMeal: Bool
        var art: YourDaySnapshot.Art? = nil

        /// An action of the member's own, not a meal or a session.
        var canTick: Bool { id.hasPrefix("habit.") || id.hasPrefix("track.") }
    }

    /// What the widget speaks of beside the circle.
    enum Head: Equatable, Sendable {
        /// Something of the day: due now, or in so many minutes.
        case row(Row, isNow: Bool, wait: Int)
        case bed(wait: Int)
        case plan(YourDaySnapshot.Plan)
        case night
        /// Nothing is left.
        case rest

        var art: YourDaySnapshot.Art? {
            switch self {
            case .row(let row, _, _): row.art
            case .bed, .night: .sleep
            case .plan: .plan
            case .rest: nil
            }
        }
    }

    var headRow: Row? {
        if case .row(let row, _, _) = head { return row }
        return nil
    }

    let part: Part
    /// Minutes until bed; until waking up at night.
    let left: Int
    /// The one thing of this moment, or the next one.
    let head: Head
    let rows: [Row]

    /// How long after its time something can still be done; then it goes out, without a word.
    static let grace = 60
    /// A thing without a time of its own stands for its part of the day.
    static let looseGrace = 150
    /// This long before its time, a thing is already the thing of the moment.
    static let early = 20
    /// Near enough to speak of it; before that the plan has the place.
    static let near = 90

    static func span(_ from: Int, _ to: Int) -> Int { ((to - from) % 1440 + 1440) % 1440 }

    init(_ day: YourDaySnapshot, at minute: Int) {
        let whole = Self.span(day.wake, day.bed)
        let passed = Self.span(day.wake, minute)
        guard passed < whole else {
            part = .night
            left = Self.span(minute, day.wake)
            head = .night
            rows = []
            return
        }
        left = whole - passed
        part = Self.part(passed: passed, whole: whole)

        var found: [(at: Int, row: Row, timed: Bool)] = []
        for stop in day.stops where stop.done != true {
            let at = Self.span(day.wake, stop.minute)
            guard at < whole, passed <= at + (stop.open ?? max(Self.grace, stop.length)) else { continue }
            let row = Row(id: "\(stop.kind.rawValue)-\(stop.minute)", name: stop.name, minute: stop.minute, isMeal: stop.kind == .meal, art: stop.art ?? Self.art(stop.kind))
            found.append((at, row, true))
        }
        for action in day.actions where !action.done {
            let at = Self.span(day.wake, action.minute)
            guard at < whole, passed <= at + (action.timed ? Self.grace : Self.looseGrace) else { continue }
            let row = Row(id: action.id, name: action.name, minute: action.timed ? action.minute : nil, isMeal: false, art: action.art)
            found.append((at, row, action.timed))
        }
        found.sort { $0.at < $1.at }
        let top = Self.lead(found, passed: passed, left: whole - passed, plan: day.plan)
        head = top
        if case .row(let row, _, _) = top { rows = found.map { $0.row }.filter { $0.id != row.id } } else { rows = found.map { $0.row } }
    }

    /// What has its hour and has begun; then bed when it is near; then what is near; then something of this part of the day;
    /// then the plan; else simply the next thing.
    private static func lead(_ found: [(at: Int, row: Row, timed: Bool)], passed: Int, left: Int, plan: YourDaySnapshot.Plan?) -> Head {
        let timed = found.filter { $0.timed }
        if let now = timed.last(where: { $0.at - early <= passed }) { return .row(now.row, isNow: true, wait: max(0, now.at - passed)) }
        if left <= near { return .bed(wait: left) }
        let next = timed.first
        if let next, next.at - passed <= near { return .row(next.row, isNow: false, wait: next.at - passed) }
        if let loose = found.last(where: { !$0.timed && $0.at <= passed }) { return .row(loose.row, isNow: true, wait: 0) }
        if let plan { return .plan(plan) }
        if let next = next ?? found.first { return .row(next.row, isNow: false, wait: next.at - passed) }
        return .rest
    }

    private static func art(_ kind: YourDaySnapshot.Kind) -> YourDaySnapshot.Art {
        switch kind {
        case .meal: .food
        case .move: .move
        case .calm: .breath
        case .writing: .mind
        }
    }

    static func part(passed: Int, whole: Int) -> Part {
        let share = Double(passed) / Double(max(1, whole))
        if share < 0.25 { return .morning }
        if share < 0.5 { return .day }
        if share < 0.75 { return .afternoon }
        return .evening
    }

    /// `open`: how long after its hour it may still happen; nil = the usual grace.
    static func light(minute: Int, length: Int, now: Int, wake: Int, open: Int? = nil) -> Light {
        let at = span(wake, minute), passed = span(wake, now)
        if passed > at + (open ?? max(grace, length)) { return .past }
        return passed >= at - early ? .now : .ahead
    }

    /// The minutes of a day at which the picture changes.
    static func minutes(from minute: Int, count: Int, step: Int = 5) -> [Int] {
        let first = (minute / step + 1) * step
        return [minute] + (0..<max(0, count - 1)).map { first + $0 * step }
    }
}
