import Foundation

// "What influenced all of this?" (owner, 2026-12-23): the morning asks once what is behind motivation, mood and energy, instead of the
// same question under each of them. What is stored does not change: every answer is still written under each feeling it speaks about
// (`mood_helped`, `energy_why`, ...), because the day's focus and the care team read it there.

extension DayFeelingSchema {
    /// The same reason under two names, in two of the lists: offered once when both lists are open.
    static let twins: [String: String] = ["slept_badly": "poor_sleep", "tired": "woke_tired"]

    /// The name an option goes by in a question that offers these options.
    static func shared(_ key: String, among options: [PillOption]) -> String {
        guard let twin = twins[key], options.contains(where: { $0.key == twin }) else { return key }
        return twin
    }

    /// The options of several feelings as one list, each reason once.
    static func options(_ metrics: [Metric], _ ask: Ask) -> [PillOption] {
        let all = metrics.flatMap { options($0, ask) }
        let keys = Set(all.map(\.key))
        var seen: Set<String> = []
        return all.filter { option in
            if let twin = twins[option.key], keys.contains(twin) { return false }
            return seen.insert(option.key).inserted
        }
    }
}

extension DayFeelingSchema.Ask {
    var influencePath: String { "feeling.any_" + rawValue }

    init?(influencePath path: String) {
        guard let ask = Self.allCases.first(where: { $0.influencePath == path }) else { return nil }
        self = ask
    }
}

extension CheckinSheet {
    /// The one card's questions: what helped the good ones, what got in the way of the low ones. Empty until a feeling is good or low.
    var influences: [CheckinQuestion] {
        guard kind == .morning else { return [] }
        return DayFeelingSchema.Ask.allCases.compactMap { ask in
            let metrics = feelingMetrics(asking: ask)
            guard !metrics.isEmpty else { return nil }
            let title = ask == .helped ? DayFeelingSchema.title(.helped) : String(localized: "checkin.influence.why", defaultValue: "What got in the way?")
            return CheckinQuestion(path: ask.influencePath, title: title, single: false, options: DayFeelingSchema.options(metrics, ask))
        }
    }

    func feelingMetrics(asking ask: DayFeelingSchema.Ask) -> [DayFeelingSchema.Metric] {
        let order: [DayFeelingSchema.Metric] = [.motivation, .mood, .energy]
        return order.filter { DayFeelingSchema.ask(for: feeling[$0]) == ask }
    }

    func pickedInfluences(_ ask: DayFeelingSchema.Ask) -> [String] {
        let metrics = feelingMetrics(asking: ask)
        let options = DayFeelingSchema.options(metrics, ask)
        let keys = metrics.flatMap { feelingPills[DayFeelingSchema.groupKey($0, ask)] ?? [] }.map { DayFeelingSchema.shared($0, among: options) }
        return options.map(\.key).filter(Set(keys).contains)
    }

    /// Written to every feeling that asks and has that reason in its list.
    mutating func setInfluences(_ ask: DayFeelingSchema.Ask, _ keys: [String]) {
        let metrics = feelingMetrics(asking: ask)
        let options = DayFeelingSchema.options(metrics, ask)
        let picked = Set(keys)
        for metric in metrics {
            feelingPills[DayFeelingSchema.groupKey(metric, ask)] = DayFeelingSchema.options(metric, ask).map(\.key)
                .filter { picked.contains(DayFeelingSchema.shared($0, among: options)) }
        }
    }

    /// A slider that joins the others (the third good one, say) takes over what was already answered for them.
    mutating func setFeeling(_ metric: DayFeelingSchema.Metric, _ value: Double?) {
        let before = DayFeelingSchema.ask(for: feeling[metric])
        guard let ask = DayFeelingSchema.ask(for: value), ask != before, !feelingMetrics(asking: ask).isEmpty else {
            feeling[metric] = value
            return
        }
        let answered = pickedInfluences(ask)
        feeling[metric] = value
        setInfluences(ask, answered)
    }
}
