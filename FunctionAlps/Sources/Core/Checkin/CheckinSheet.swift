import Foundation

/// Everything the check-in page holds, before it is written anywhere. Pure: the page draws it, `CheckinPageModel` loads and saves it.
///
/// The questions are the app's own (`FunctionalSchema`, `DayFeelingSchema`, `GutSchema`, `PillCatalog`). An answer is named by a path,
/// the same one "tell me" sends to `checkin-extract`: "energy.body", "sleep.kept_up", "feeling.mood", "gut.comfort.symptoms", "catalog.fuelled".
struct CheckinSheet: Sendable, Equatable {
    /// The morning asks last night and how the day starts; the daily one looks at the day itself.
    enum Kind: Sendable, Equatable { case morning, daily }

    let kind: Kind
    var night: DimAnswers = .empty
    /// Energy, focus, mood and calm. In the morning only focus and calm are used: mood and energy are then the day's feeling.
    var answers: FunctionalAnswers = .blank
    var catalog: [String: [String]] = [:]
    var feeling: [DayFeelingSchema.Metric: Double] = [:]
    var feelingPills: [String: [String]] = [:]
    var gut: GutAnswerSet = .blank
    var redFlags = RedFlags.none
    var note = ""

    init(kind: Kind) { self.kind = kind }

    // MARK: Cards

    /// The cards always on the page, and the ones behind "Reveal the rest of the day".
    static func cards(_ kind: Kind) -> [SignalKind] {
        kind == .morning ? [.sleep, .motivation, .mood, .energy] : [.sleep, .energy, .focus, .mood, .stress, .digestion]
    }
    static func hidden(_ kind: Kind) -> [SignalKind] { kind == .morning ? [.focus, .stress, .digestion] : [] }

    /// The path of a card's own slider.
    static func path(_ card: SignalKind, _ kind: Kind) -> String {
        switch card {
        case .sleep: "sleep.refreshed"
        case .motivation: "feeling.motivation"
        case .mood: kind == .morning ? "feeling.mood" : "mood.mood"
        case .energy: kind == .morning ? "feeling.energy" : "energy.body"
        case .focus: "energy.mind"
        case .stress: "stress.calm"
        case .digestion: "gut.comfort.comfort"
        }
    }

    /// A card's answer on the page's 1…10; nil while it waits.
    func step(_ card: SignalKind) -> Int? { slider(Self.path(card, kind)).map { FeelingValues.step(Int($0.rounded())) ?? 1 } }
    mutating func setStep(_ card: SignalKind, _ step: Int) { setSlider(Self.path(card, kind), Double(FeelingValues.stored(step))) }

    /// The ring's six answers.
    var values: FeelingValues {
        var out = FeelingValues()
        for card in FeelingValues.order { out[card] = step(card) }
        return out
    }

    // MARK: Answers by path

    func slider(_ path: String) -> Double? {
        let p = Self.parts(path)
        switch p[0] {
        case "sleep": return night.sliders[p[1]]
        case "feeling": return DayFeelingSchema.Metric(rawValue: p[1]).flatMap { feeling[$0] }
        case "gut": return GutDimKey(rawValue: p[1]).flatMap { gut[$0]?.sliders[p[2]] }
        default: return DimKey(rawValue: p[0]).flatMap { answers[$0]?.sliders[p[1]] }
        }
    }

    mutating func setSlider(_ path: String, _ value: Double?) {
        let p = Self.parts(path)
        switch p[0] {
        case "sleep": night.sliders[p[1]] = value
        case "feeling": if let metric = DayFeelingSchema.Metric(rawValue: p[1]) { setFeeling(metric, value) }
        case "gut": if let dim = GutDimKey(rawValue: p[1]) { gut[dim, default: .empty].sliders[p[2]] = value }
        default: if let dim = DimKey(rawValue: p[0]) { answers[dim, default: .empty].sliders[p[1]] = value }
        }
    }

    func picked(_ path: String) -> [String] {
        let p = Self.parts(path)
        switch p[0] {
        case "sleep" where p[1] == "latency": return night.specials.latency.map { [$0] } ?? []
        case "sleep" where p[1] == "wakeCount": return night.specials.wakeCount.map { [$0] } ?? []
        case "sleep": return night.pills[p[1]] ?? []
        case "feeling":
            if let ask = DayFeelingSchema.Ask(influencePath: path) { return pickedInfluences(ask) }
            return feelingPills[p[1]] ?? []
        case "catalog": return catalog[p[1]] ?? []
        case "gut": return GutDimKey(rawValue: p[1]).flatMap { gut[$0]?.pills[p[2]] } ?? []
        default: return DimKey(rawValue: p[0]).flatMap { answers[$0]?.pills[p[1]] } ?? []
        }
    }

    mutating func setPicked(_ path: String, _ keys: [String]) {
        let p = Self.parts(path)
        switch p[0] {
        case "sleep" where p[1] == "latency": night.specials.latency = keys.first
        case "sleep" where p[1] == "wakeCount": night.specials.wakeCount = keys.first
        case "sleep": night.pills[p[1]] = keys
        case "feeling": if let ask = DayFeelingSchema.Ask(influencePath: path) { setInfluences(ask, keys) } else { feelingPills[p[1]] = keys }
        case "catalog": catalog[p[1]] = keys
        case "gut": if let dim = GutDimKey(rawValue: p[1]) { gut[dim, default: .empty].pills[p[2]] = keys }
        default: if let dim = DimKey(rawValue: p[0]) { answers[dim, default: .empty].pills[p[1]] = keys }
        }
    }

    mutating func toggle(_ question: CheckinQuestion, _ key: String) {
        var keys = picked(question.path)
        if let i = keys.firstIndex(of: key) { keys.remove(at: i) } else if question.single { keys = [key] } else { keys.append(key) }
        setPicked(question.path, keys)
    }

    private static func parts(_ path: String) -> [String] {
        let p = path.split(separator: ".").map(String.init)
        return p + Array(repeating: "", count: max(0, 3 - p.count))
    }

    // MARK: The night

    var bed: String? { night.specials.bedTime }
    var wake: String? { night.specials.wakeTime }
    var hours: Double? { night.specials.durationMin.map { Double($0) / 60 } }

    mutating func setNight(bed: String, wake: String) {
        night.specials.bedTime = bed
        night.specials.wakeTime = wake
        night.specials.durationMin = SleepSpecials.windowMinutes(bed: bed, wake: wake)
    }

    mutating func apply(_ recorded: WearableNight) {
        if let bed = recorded.bedTime { night.specials.bedTime = bed }
        if let wake = recorded.wakeTime { night.specials.wakeTime = wake }
        if let duration = recorded.durationMin { night.specials.durationMin = duration }
        if let latency = recorded.latency { night.specials.latency = latency }
        if let wakeCount = recorded.wakeCount { night.specials.wakeCount = wakeCount }
    }

    // MARK: Later the same day

    /// What the morning already said, for the daily check-in to open on: the same sliders, from the places the morning keeps them.
    static func carried(morning: CheckinMoment?, feeling: DayFeeling?) -> [SignalKind: Int] {
        var out: [SignalKind: Int] = [:]
        out[.mood] = FeelingValues.step(feeling?.mood)
        out[.energy] = FeelingValues.step(feeling?.energy)
        out[.focus] = FeelingValues.step(morning?.energyMind)
        out[.stress] = FeelingValues.step(morning?.stressScore)
        return out
    }

    // MARK: What changed

    /// Last night lives on the MORNING row, whichever check-in it was told in; so do the morning's focus and calm and the morning's words.
    func changesMorningRow(from saved: CheckinSheet) -> Bool {
        night != saved.night || (kind == .morning && (answers != saved.answers || note != saved.note))
    }
    func changesDailyRow(from saved: CheckinSheet) -> Bool {
        kind == .daily && (answers != saved.answers || catalog != saved.catalog || note != saved.note)
    }
    func changesFeeling(from saved: CheckinSheet) -> Bool {
        kind == .morning && (feeling != saved.feeling || feelingPills != saved.feelingPills)
    }
    func changesDigestion(from saved: CheckinSheet) -> Bool { gut != saved.gut || redFlags != saved.redFlags }

    /// Digestion alone is a digestion answer, not the moment's check-in: its reminder stays.
    func countsAsCheckin(from saved: CheckinSheet) -> Bool {
        changesMorningRow(from: saved) || changesDailyRow(from: saved) || changesFeeling(from: saved)
    }
}
