import Foundation

/// The look of a moment: its colours, and the shape Orbi holds.
enum OrbiScene: String, Sendable, CaseIterable { case wake, pills, day, workout, evening, done }

/// What Orbi says on a widget: the questions he asks on Home, or the supplements of the moment.
enum OrbiLine: Equatable, Sendable {
    case sleep, start, day, body, evening, more
    case pills(OrbiWidgetState.PillMoment)

    var text: String {
        switch self {
        case .sleep: String(localized: "home.orbi.morning", defaultValue: "How did you sleep?")
        case .start: String(localized: "home.orbi.start", defaultValue: "How is your day starting?")
        case .day: String(localized: "home.orbi.midday", defaultValue: "How is your day going?")
        case .body: String(localized: "home.orbi.training", defaultValue: "How is your body today?")
        case .evening: String(localized: "home.orbi.dayWent", defaultValue: "How did your day go?")
        case .more: String(localized: "home.orbi.more", defaultValue: "Anything else to tell me?")
        case .pills(.morning): String(localized: "orbi.pills.morning", defaultValue: "Your morning supplements")
        case .pills(.noon): String(localized: "orbi.pills.noon", defaultValue: "Your midday supplements")
        case .pills(.evening): String(localized: "orbi.pills.evening", defaultValue: "Your evening supplements")
        case .pills(.bedtime): String(localized: "orbi.pills.bedtime", defaultValue: "Your bedtime supplements")
        }
    }
}

/// One line of a widget: ticked there, or a page to open.
struct OrbiRow: Equatable, Sendable, Identifiable {
    enum Title: Equatable, Sendable {
        case name(String)
        case line(OrbiLine)
        case allTaken
    }
    let id: String
    let title: Title
    let done: Bool
    var link: URL?

    var text: String {
        switch title {
        case .name(let name): name
        case .line(let line): line.text
        case .allTaken: String(localized: "orbi.pills.all", defaultValue: "I took them all")
        }
    }
}

/// The sky behind Orbi's widgets: Home's own, by the hour (owner, 2026-12-24). A widget cannot run Home's shader, so each is a still picture painted with the same
/// colours (`WidgetArt.xcassets`): pink with clouds and a few stars at dawn, the day's colours, then clouds and more and more stars.
enum OrbiGround: String, CaseIterable, Sendable {
    case dawn, morning, forenoon, noon, afternoon, dusk, evening, late, night

    /// The minute of the day it begins. The night goes on until dawn. Light and dark change when Home does (`LivingHour`).
    var start: Int {
        switch self {
        case .dawn: 330
        case .morning: 450
        case .forenoon: 550
        case .noon: 690
        case .afternoon: 870
        case .dusk: 1044
        case .evening: 1155
        case .late: 1245
        case .night: 1350
        }
    }

    static func at(_ minute: Int) -> OrbiGround { allCases.last { $0.start <= minute } ?? .night }

    var picture: String { "orbi-ground-\(rawValue)" }
    /// White words on it, or dark ones.
    var dark: Bool { start >= Self.dusk.start }
    /// Orbi on it: white at night, by day the hour's own deep hue, as Home's foot has it.
    var orb: UInt32 {
        switch self {
        case .dawn: 0x8C1C52
        case .morning: 0x8A3208
        case .forenoon: 0x324384
        case .noon: 0x0E4790
        case .afternoon: 0x0A5238
        case .dusk, .evening, .late, .night: 0xFFFFFF
        }
    }
}

/// A widget at one moment, worked out from the clock and from what the app last wrote. Pure: the same words and rows whatever its size.
struct OrbiFace: Equatable, Sendable {
    enum Second: Equatable, Sendable { case meal, workout(URL) }

    let scene: OrbiScene
    let line: OrbiLine
    let rows: [OrbiRow]
    /// The day the rows belong to: a tick made just after midnight still counts for the day it was shown on.
    let day: String
    /// The supplements still to take now.
    var left = 0
    /// The supplements of the whole day.
    var pills = 0
    var pillsTaken = 0
    var second: Second?
    let link: URL
    let talk: URL
    var ground = OrbiGround.noon
    /// Nil: Home's sky of the hour.
    var scenery: DayScenery?

    static let rowLimit = 3
    /// How long before their time supplements come up, and how long they stay.
    static let pillsBefore = 30, pillsAfter = 120
    static let nightEnds = 4 * 60

    // MARK: Which moment

    static func make(_ state: OrbiWidgetState?, at date: Date, calendar: Calendar = .current) -> OrbiFace {
        let state = state ?? OrbiWidgetState()
        let day = OrbiWidgetState.key(date, calendar)
        let minute = minute(of: date, state, calendar)
        let current = state.day == day
        let home = URL(string: "functionalps://orbi")!
        let talk = state.talkKey.isEmpty ? home : URL(string: "functionalps://orbi/talk?k=\(state.talkKey)") ?? home
        let all = state.pills(on: day)

        func face(_ scene: OrbiScene, _ line: OrbiLine, rows: [OrbiRow], left: Int = 0, second: Second? = nil, link: URL? = nil) -> OrbiFace {
            OrbiFace(scene: scene, line: line, rows: rows, day: day, left: left, pills: all.count, pillsTaken: all.filter(\.taken).count,
                     second: second, link: link ?? home, talk: talk, ground: .at(minute), scenery: .pick(day: day, minute: minute, clouds: true))
        }
        let rows = dayRows(state, day: day, minute: minute)

        if current, let workout = state.workout, window(workout).contains(minute) {
            let page = URL(string: "functionalps://training/\(workout.sessionId)?entry=\(workout.entryId)")
            return face(.workout, .body, rows: rows, second: page.map(Second.workout))
        }
        for moment in OrbiWidgetState.PillMoment.allCases where window(state.time(of: moment)).contains(minute) {
            let due = all.filter { $0.at == moment }, open = due.filter { !$0.taken }
            guard !open.isEmpty else { continue }
            return face(.pills, .pills(moment), rows: pillRows(due, moment: moment), left: open.count,
                        link: URL(string: "functionalps://orbi/supplements/\(moment.rawValue)"))
        }
        if minute < nightEnds { return face(.evening, .more, rows: rows) }
        let part = part(minute), told = current && state.lastAnswer.map { Self.part($0 * 60) } == part
        switch part {
        case .morning: return face(.wake, current && state.sleepTold ? .start : .sleep, rows: rows)
        case .midday: return face(.day, told ? .more : .day, rows: rows, second: .meal)
        case .evening: return told ? face(.done, .more, rows: rows) : face(.evening, .evening, rows: rows)
        }
    }

    /// Home's own parts of the day.
    static func part(_ minute: Int) -> OrbiWidgetState.Part {
        if minute < 10 * 60 { return .morning }
        return minute < 18 * 60 ? .midday : .evening
    }

    private static func window(_ pillTime: Int) -> Range<Int> { pillTime - pillsBefore..<pillTime + pillsAfter }

    /// As on Home: from an hour before the workout until it should be over.
    private static func window(_ workout: OrbiWidgetState.Workout) -> Range<Int> {
        workout.start - 60..<workout.start + max(30, workout.minutes ?? 45) + 30
    }

    private static func minute(of date: Date, _ state: OrbiWidgetState, _ calendar: Calendar) -> Int {
        #if DEBUG
        if let pretend = state.pretend { return pretend }
        #endif
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    // MARK: The rows

    /// The supplements themselves; when there are too many, the first ones and a line that ticks them all.
    private static func pillRows(_ due: [OrbiWidgetState.Pill], moment: OrbiWidgetState.PillMoment) -> [OrbiRow] {
        func row(_ pill: OrbiWidgetState.Pill) -> OrbiRow { OrbiRow(id: pill.row, title: .name(pill.name), done: pill.taken) }
        guard due.count > rowLimit else { return due.map(row) }
        let open = due.filter { !$0.taken } + due.filter(\.taken)
        return open.prefix(rowLimit - 1).map(row) + [OrbiRow(id: "pills.\(moment.rawValue)", title: .allTaken, done: false)]
    }

    /// The day: this part's supplements on one line, then what is open from now on, then what was done last.
    private static func dayRows(_ state: OrbiWidgetState, day: String, minute: Int) -> [OrbiRow] {
        let part = part(minute)
        var rows: [OrbiRow] = []
        for moment in OrbiWidgetState.PillMoment.allCases where moment.part == part {
            let due = state.pills(on: day, at: moment)
            guard !due.isEmpty else { continue }
            rows.append(OrbiRow(id: "pills.\(moment.rawValue)", title: due.count == 1 ? .name(due[0].name) : .line(.pills(moment)), done: due.allSatisfy(\.taken)))
        }
        for action in state.actions(on: day) where action.done || action.part.rawValue >= part.rawValue {
            rows.append(OrbiRow(id: action.row, title: .name(action.title), done: action.done, link: action.link.flatMap(URL.init(string:))))
        }
        return Array((rows.filter { !$0.done } + rows.filter(\.done).reversed()).prefix(rowLimit))
    }

    // MARK: The next two days

    /// The faces to come, each with the time it starts. The phone shows them in turn without running anything.
    static func timeline(_ state: OrbiWidgetState?, from now: Date, days: Int = 2, calendar: Calendar = .current) -> [(date: Date, face: OrbiFace)] {
        let known = state ?? OrbiWidgetState()
        var minutes: Set<Int> = Set([0, nightEnds, 10 * 60, 18 * 60] + OrbiGround.allCases.map(\.start))
        for moment in OrbiWidgetState.PillMoment.allCases {
            let open = window(known.time(of: moment))
            minutes.formUnion([open.lowerBound, open.upperBound])
        }
        if let workout = known.workout { minutes.formUnion([window(workout).lowerBound, window(workout).upperBound]) }

        var dates = [now]
        let today = calendar.startOfDay(for: now)
        for offset in 0...days {
            guard let start = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            for minute in minutes where (0..<24 * 60).contains(minute) {
                // By the wall clock, so a day that changes its hour keeps its moments.
                if let date = calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: start), date > now { dates.append(date) }
            }
        }
        var out: [(date: Date, face: OrbiFace)] = []
        for date in dates.sorted() {
            let face = make(state, at: date, calendar: calendar)
            if out.last?.face != face { out.append((date, face)) }
        }
        return out
    }
}
