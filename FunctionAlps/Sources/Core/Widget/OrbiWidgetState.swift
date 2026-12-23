import Foundation

/// What the widgets know of the member's day. The app writes it, the widgets read it and add the ticks made on them. It holds what they
/// show and nothing else, and it stays on the phone (`OrbiShelf`).
struct OrbiWidgetState: Codable, Equatable, Sendable {
    /// The moments a supplement is taken at, as `SupplementMoment` writes them.
    enum PillMoment: String, Codable, Sendable, CaseIterable {
        case morning, noon, evening, bedtime

        var part: Part {
            switch self {
            case .morning: .morning
            case .noon: .midday
            case .evening, .bedtime: .evening
            }
        }

        /// Minutes after midnight, for a member who never set a time.
        var usual: Int {
            switch self {
            case .morning: 8 * 60
            case .noon: 12 * 60 + 30
            case .evening: 19 * 60
            case .bedtime: 22 * 60
            }
        }
    }

    enum Part: Int, Codable, Sendable { case morning, midday, evening }

    struct Workout: Codable, Equatable, Sendable {
        var sessionId: String
        var entryId: String
        /// Minutes after midnight.
        var start: Int
        var minutes: Int?
    }

    struct Pill: Codable, Equatable, Sendable {
        var id: String
        var name: String
        var at: PillMoment
        var taken: Bool
        var row: String { "pill.\(at.rawValue).\(id)" }
    }

    /// One day of supplements. The next days are known too, so the widget is right before the app is opened.
    struct PillDay: Codable, Equatable, Sendable {
        var day: String
        var pills: [Pill]
    }

    struct Action: Codable, Equatable, Sendable {
        /// `habit.<id>`, `track.<key>`, or `kickoff`.
        var row: String
        var title: String
        var part: Part
        var done: Bool
        /// A page to open rather than a line to tick.
        var link: String?
    }

    /// A line ticked on a widget that the app has not written yet.
    struct Tick: Codable, Equatable, Sendable {
        var row: String
        var done: Bool
        var day: String
    }

    /// The member's day everything below belongs to, "yyyy-MM-dd".
    var day = ""
    var sleepTold = false
    /// The hour of the day's latest check-in.
    var lastAnswer: Int?
    var workout: Workout?
    var actions: [Action] = []
    /// `PillMoment` → minutes after midnight, as the member set them.
    var times: [String: Int] = [:]
    var pills: [PillDay] = []
    var ticks: [Tick] = []
    /// Only a link that carries it may open the microphone: a web page cannot know it.
    var talkKey = ""
    #if DEBUG
    /// The minute of the day a screenshot pretends it is.
    var pretend: Int?
    #endif

    /// "yyyy-MM-dd" where the member is, as `ISO8601.dayString` writes it.
    static func key(_ date: Date, _ calendar: Calendar = .current) -> String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let c = gregorian.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    func time(of moment: PillMoment) -> Int { times[moment.rawValue] ?? moment.usual }

    /// That day's supplements at one moment, with the ticks made on the widgets.
    func pills(on day: String, at moment: PillMoment? = nil) -> [Pill] {
        guard let found = pills.first(where: { $0.day == day }) else { return [] }
        return found.pills.filter { moment == nil || $0.at == moment }.map { pill in
            var pill = pill
            if let tick = tick(pill.row, on: day) { pill.taken = tick }
            return pill
        }
    }

    /// Today's actions, with the ticks made on the widgets. Another day's are not today's.
    func actions(on day: String) -> [Action] {
        guard day == self.day else { return [] }
        return actions.map { action in
            var action = action
            if let tick = tick(action.row, on: day) { action.done = tick }
            return action
        }
    }

    private func tick(_ row: String, on day: String) -> Bool? { ticks.last { $0.row == row && $0.day == day }?.done }

    /// A line was touched on a widget. `pills.<moment>` stands for every supplement of that moment.
    mutating func tick(_ row: String, done: Bool, day: String) {
        let parts = row.split(separator: ".", maxSplits: 1).map(String.init)
        if parts.first == "pills", let moment = parts.last.flatMap(PillMoment.init(rawValue:)) {
            for pill in pills(on: day, at: moment) where pill.taken != done { tick(pill.row, done: done, day: day) }
            return
        }
        ticks.removeAll { $0.row == row && $0.day == day }
        ticks.append(Tick(row: row, done: done, day: day))
    }

    /// The moment and the supplement a `pill.` line names.
    static func pill(_ row: String) -> (moment: PillMoment, id: String)? {
        let parts = row.split(separator: ".", maxSplits: 2).map(String.init)
        guard parts.count == 3, parts[0] == "pill", let moment = PillMoment(rawValue: parts[1]) else { return nil }
        return (moment, parts[2])
    }
}
