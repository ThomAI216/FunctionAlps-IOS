import Foundation

/// Real per-score history from the logged meals (the Expo `score-history.ts`): scored meals bucketed by local
/// calendar day, each day's scores averaged, and from that the 7-day average + trend the explainer hero shows.
enum ScoreHistory {
    struct Day: Sendable, Equatable {
        let date: Date
        let inflammation: Int?
        let glycemic: Int?
        let digestion: Int?

        func value(_ kind: MealScoreKind) -> Int? {
            switch kind {
            case .inflammation: inflammation
            case .glycemic: glycemic
            case .digestion: digestion
            }
        }
    }

    enum Trend: Sendable, Equatable { case up, down, flat }

    /// The last `days` local calendar days (ending today), each with the per-score average of that day's scored
    /// meals, or nil when none were scored.
    static func build(_ meals: [MealLog], days: Int = 14, now: Date = Date(), calendar: Calendar = .current) -> [Day] {
        var byDay: [Date: [MealScores]] = [:]
        for meal in meals {
            guard let scores = meal.scores else { continue }
            byDay[calendar.startOfDay(for: meal.loggedAt), default: []].append(scores)
        }
        let today = calendar.startOfDay(for: now)
        return stride(from: days - 1, through: 0, by: -1).compactMap { back in
            calendar.date(byAdding: .day, value: -back, to: today).map { day($0, byDay[$0] ?? []) }
        }
    }

    /// The same days from what the Trends page already read, for its window (`days`, oldest first).
    static func build(food: [TrendsEngine.FoodDay], days: [String]) -> [Day] {
        let byDay = Dictionary(food.map { ($0.day, $0.meals.compactMap(\.scores)) }, uniquingKeysWith: +)
        return days.compactMap { key in HabitEngine.date(key).map { day($0, byDay[key] ?? []) } }
    }

    private static func day(_ date: Date, _ scores: [MealScores]) -> Day {
        func average(_ value: KeyPath<MealScores, Int>) -> Int? {
            guard !scores.isEmpty else { return nil }
            let sum: Int = scores.reduce(0) { $0 + $1[keyPath: value] }
            return Int((Double(sum) / Double(scores.count)).rounded())
        }
        return Day(date: date, inflammation: average(\.inflammation), glycemic: average(\.glycemic), digestion: average(\.digestion))
    }

    /// The newest scored meals, newest first: what an average is made of.
    static func latest(_ meals: [MealLog], limit: Int) -> [MealLog] {
        Array(meals.filter { $0.scores != nil }.sorted { $0.loggedAt > $1.loggedAt }.prefix(limit))
    }

    /// One value a day for the curve; nil = nothing scored that day.
    static func series(_ history: [Day], _ kind: MealScoreKind) -> [Double?] { history.map { $0.value(kind).map(Double.init) } }

    /// Average over the days WITH data among the last `lastN` days; nil if none.
    static func recentAvg(_ history: [Day], _ kind: MealScoreKind, lastN: Int = 7) -> Int? {
        let vals = history.suffix(lastN).compactMap { $0.value(kind) }
        guard !vals.isEmpty else { return nil }
        return Int((Double(vals.reduce(0, +)) / Double(vals.count)).rounded())
    }

    /// Recent half vs prior half of the window; nil when either half is empty (not enough history to claim a
    /// direction). ±3 points is the flat band.
    static func trend(_ history: [Day], _ kind: MealScoreKind) -> Trend? {
        let half = history.count / 2
        let prior = history.prefix(half).compactMap { $0.value(kind) }
        let recent = history.dropFirst(half).compactMap { $0.value(kind) }
        guard !prior.isEmpty, !recent.isEmpty else { return nil }
        let p = Double(prior.reduce(0, +)) / Double(prior.count)
        let r = Double(recent.reduce(0, +)) / Double(recent.count)
        if r - p >= 3 { return .up }
        if p - r >= 3 { return .down }
        return .flat
    }

    /// True when at least `min` days in the window have data for the score.
    static func hasEnoughData(_ history: [Day], _ kind: MealScoreKind, min: Int = 2) -> Bool {
        history.filter { $0.value(kind) != nil }.count >= min
    }
}
