import Foundation

/// What the member picked in their last check-ins, so a long question shows their own answers first and keeps the rest behind a tap
/// (owner, 2026-12-23). Pure: `CheckinPageModel` fills it, `CheckinPillsView` draws it.
struct PickHistory: Sendable, Equatable {
    /// How far back it looks.
    static let days = 30
    /// A question this short, or with one answer (a scale), is always shown whole and in its own order.
    static let short = 6

    /// Question path -> option key -> how many check-ins picked it.
    private(set) var counts: [String: [String: Int]] = [:]

    mutating func add(_ path: String, _ keys: [String]) {
        for key in Set(keys) { counts[path, default: [:]][key, default: 0] += 1 }
    }

    /// A moment's groups carry no card: every path a group can stand for gets it, and only the one on the page reads it.
    mutating func add(moment pills: [String: [String]]) {
        for (key, keys) in pills {
            let group = SnakeKeys.snake(key)
            for card in ["sleep", "energy", "mood", "stress", "catalog"] { add(card + "." + group, keys) }
        }
    }

    mutating func add(feeling pills: [String: [String]]) {
        for ask in DayFeelingSchema.Ask.allCases {
            var day: Set<String> = []
            for (key, keys) in pills where SnakeKeys.snake(key).hasSuffix("_" + ask.rawValue) {
                // Under both names of a choice two lists share: only the one the question offers is looked up.
                for key in keys { day.formUnion([key, DayFeelingSchema.twins[key] ?? key]) }
            }
            add(ask.influencePath, Array(day))
        }
    }

    /// The options in the order to show them, and how many of them stand in front. The member's own come first, the most picked leading;
    /// the question's own order follows. All stand in front when only one would be left behind.
    func arranged(_ question: CheckinQuestion) -> (options: [PillOption], front: Int) {
        let all = question.options
        guard !question.single, all.count > Self.short else { return (all, all.count) }
        let seen = counts[question.path] ?? [:]
        let own = all.enumerated().filter { seen[$0.element.key] != nil }
            .sorted { (seen[$0.element.key] ?? 0, -$0.offset) > (seen[$1.element.key] ?? 0, -$1.offset) }
            .map(\.element)
        let rest = all.filter { seen[$0.key] == nil }
        let front = max(Self.short, own.count)
        return (own + rest, all.count - front <= 1 ? all.count : front)
    }
}
