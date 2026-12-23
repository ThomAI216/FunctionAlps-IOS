import Foundation

/// The fixed form about an ache (docs/orbi.md, "An ache"). No model asks, reads or weighs the answers: the phone asks three
/// questions, sends them to the FunctionAlps team as an ordinary message when the member taps, and offers gentle mobility only when
/// nothing on the form rules it out. An exclusion rule, never a triage and never a treatment.
struct OrbiAche: Sendable, Equatable {
    enum Area: String, CaseIterable, Sendable {
        case neck, shoulder, upperBack = "upper_back", lowerBack = "lower_back", hip, knee, ankle, wristHand = "wrist_hand", elbow, other

        var title: String {
            switch self {
            case .neck: String(localized: "orbi.ache.area.neck", defaultValue: "Neck")
            case .shoulder: String(localized: "orbi.ache.area.shoulder", defaultValue: "Shoulder")
            case .upperBack: String(localized: "orbi.ache.area.upperBack", defaultValue: "Upper back")
            case .lowerBack: String(localized: "orbi.ache.area.lowerBack", defaultValue: "Lower back")
            case .hip: String(localized: "orbi.ache.area.hip", defaultValue: "Hip")
            case .knee: String(localized: "orbi.ache.area.knee", defaultValue: "Knee")
            case .ankle: String(localized: "orbi.ache.area.ankle", defaultValue: "Ankle")
            case .wristHand: String(localized: "orbi.ache.area.wristHand", defaultValue: "Wrist or hand")
            case .elbow: String(localized: "orbi.ache.area.elbow", defaultValue: "Elbow")
            case .other: String(localized: "orbi.ache.area.other", defaultValue: "Something in your body")
            }
        }

        /// The body map's regions an exercise for every day may work (`primary_muscles`).
        var muscles: [String] {
            switch self {
            case .neck: ["neck", "traps"]
            case .shoulder: ["front_delts", "side_delts", "rear_delts", "traps"]
            case .upperBack: ["upper_back", "traps", "lats"]
            case .lowerBack: ["lower_back", "glutes", "abs"]
            case .hip: ["hip_flexors", "glutes", "adductors", "abductors"]
            case .knee: ["quads", "hamstrings", "calves"]
            case .ankle: ["calves", "tibialis"]
            case .wristHand: ["forearms"]
            case .elbow: ["forearms", "biceps", "triceps"]
            case .other: []
            }
        }
    }

    enum Since: String, CaseIterable, Sendable {
        case today, fewDays, overAWeek, overAMonth
        var title: String {
            switch self {
            case .today: String(localized: "orbi.ache.since.today", defaultValue: "Today")
            case .fewDays: String(localized: "orbi.ache.since.fewDays", defaultValue: "A few days")
            case .overAWeek: String(localized: "orbi.ache.since.week", defaultValue: "More than a week")
            case .overAMonth: String(localized: "orbi.ache.since.month", defaultValue: "More than a month")
            }
        }
    }

    enum Start: String, CaseIterable, Sendable {
        case gradual, wokeWithIt, afterEffort, afterShock
        var title: String {
            switch self {
            case .gradual: String(localized: "orbi.ache.start.gradual", defaultValue: "Little by little")
            case .wokeWithIt: String(localized: "orbi.ache.start.woke", defaultValue: "I woke up with it")
            case .afterEffort: String(localized: "orbi.ache.start.effort", defaultValue: "After an effort")
            case .afterShock: String(localized: "orbi.ache.start.shock", defaultValue: "After a shock, a fall or an accident")
            }
        }
    }

    enum Sign: String, CaseIterable, Sendable {
        case tingling, lessStrength, lessFeeling, fever, head, nothing
        var title: String {
            switch self {
            case .tingling: String(localized: "orbi.ache.sign.tingling", defaultValue: "Tingling or numbness")
            case .lessStrength: String(localized: "orbi.ache.sign.strength", defaultValue: "Less strength")
            case .lessFeeling: String(localized: "orbi.ache.sign.feeling", defaultValue: "Less feeling")
            case .fever: String(localized: "orbi.ache.sign.fever", defaultValue: "Fever")
            case .head: String(localized: "orbi.ache.sign.head", defaultValue: "Strong headache or dizziness")
            case .nothing: String(localized: "orbi.ache.sign.none", defaultValue: "None of these")
            }
        }
    }

    enum Sending: Equatable, Sendable { case notSent, sending, sent, failed }

    let area: Area
    var since: Since?
    var start: Start?
    private(set) var signs: Set<Sign> = []
    var sending: Sending = .notSent

    init(area: Area) { self.area = area }
    init(code: String?) { area = code.flatMap(Area.init(rawValue:)) ?? .other }

    /// "None of these" stands alone.
    mutating func toggle(_ sign: Sign) {
        if signs.contains(sign) { signs.remove(sign) }
        else if sign == .nothing { signs = [.nothing] }
        else { signs.remove(.nothing); signs.insert(sign) }
    }

    var complete: Bool { since != nil && start != nil && !signs.isEmpty }

    /// Gentle mobility only when the form is whole, nothing else is noticed, there was no shock and it is not older than a month.
    var offersMobility: Bool { complete && signs == [.nothing] && start != .afterShock && since != .overAMonth }

    /// The published mobility exercises of this area; none when the form rules them out.
    func exercises(from all: [TrainingExercise], limit: Int = 3) -> [TrainingExercise] {
        guard offersMobility else { return [] }
        let muscles = Set(area.muscles)
        return Array(all.filter { $0.pattern == "mobility" && !muscles.isDisjoint(with: $0.primaryMuscles) }.prefix(limit))
    }

    /// What the team reads: the answers in the member's language, nothing added.
    var message: String {
        let since = self.since?.title ?? "", start = self.start?.title ?? ""
        let noticed = Sign.allCases.filter(signs.contains).map(\.title).joined(separator: ", ")
        return [
            "Orbi · " + area.title,
            Self.sinceQuestion + " " + since,
            Self.startQuestion + " " + start,
            Self.signsQuestion + " " + noticed,
        ].joined(separator: "\n")
    }

    static var sinceQuestion: String { String(localized: "orbi.ache.q.since", defaultValue: "Since when?") }
    static var startQuestion: String { String(localized: "orbi.ache.q.start", defaultValue: "How did it start?") }
    static var signsQuestion: String { String(localized: "orbi.ache.q.signs", defaultValue: "Do you also notice?") }
    static var first: String {
        String(localized: "orbi.ache.first", defaultValue: "Your answers go to your FunctionAlps team. I can't make a diagnosis.")
    }
    /// The same for everybody, on the card from the start.
    static var notice: String {
        String(localized: "orbi.ache.notice", defaultValue: "See a health professional if it lasts or gets worse, if it followed a shock or a fall, or if you notice tingling, less strength, less feeling or fever. In an emergency call 144 (Switzerland) or 112 (Europe).")
    }
}
