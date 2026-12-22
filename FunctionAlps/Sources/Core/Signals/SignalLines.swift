import Foundation

// The small floating lines: where each day stands on them, and which of the member's own lines belongs beside an influence.
// Reads back what was logged; a day not logged stays empty.

extension TrendLine {
    /// Each day between the window's own lowest (0) and highest (1), and the average on the same scale. Days that barely
    /// differ stay close together: the line never turns a tenth of a point into a mountain. One day alone sits in the middle.
    var floating: (days: [Double?], average: Double?) {
        let present = values.compactMap { $0 }
        guard let low = present.min(), let high = present.max() else { return (values.map { _ in nil }, nil) }
        let least: Double = unit == .outOfHundred ? 10 : 1
        let span: Double = max(least, high - low)
        let base: Double = (low + high) / 2 - span / 2
        let mean: Double = present.reduce(0, +) / Double(present.count)
        return (values.map { $0.map { ($0 - base) / span } }, (mean - base) / span)
    }
}

/// The member's own days of the thing an influence is about ("Your nights, 7 h 12").
struct SignalOwnLine: Equatable, Sendable {
    let label: String
    let line: TrendLine
}

/// One influence as its card shows it.
struct SignalInfluenceCard: Equatable, Sendable, Identifiable {
    let id: Int
    let influence: SignalExplanation.Influence
    let own: SignalOwnLine?
    /// Set when the card is about one of the six signals: it shows that signal's own drawing.
    let signal: TrendSignal?
    /// Where the member's own days average on it, 1 to 10 (stress as calm); nil when nothing was logged.
    let level: Double?
    /// The nights' average, for the mark among the night's bars.
    let hours: Double?

    var theme: SignalTheme { SignalTheme(icon: influence.icon) }
    var evidence: SignalEvidence { SignalEvidence(raw: influence.evidence) }

    /// The practice's line, its opening large when it is written "Sleep sets the ceiling: after a short night…". Nothing is
    /// added or left out but that colon and the capital after it.
    var text: (head: String, rest: String?) { Self.split(influence.line) }

    static func split(_ line: String) -> (head: String, rest: String?) {
        guard let colon = line.firstIndex(of: ":") else { return (line, nil) }
        let head = line[..<colon].trimmingCharacters(in: .whitespaces)
        let rest = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        // "14:00" is no opening, and neither is half a paragraph.
        let after = line.index(after: colon)
        guard head.count >= 8, head.count <= 60, !rest.isEmpty, after < line.endIndex, line[after].isWhitespace else { return (line, nil) }
        return (head, rest.prefix(1).uppercased() + rest.dropFirst())
    }

    /// The cards of a page, in the content's order. Each of the member's lines shows once, on the first card it belongs to.
    static func cards(_ influences: [SignalExplanation.Influence], on key: SignalAboutKey, page: TrendsEngine.Page?) -> [SignalInfluenceCard] {
        var shown = Set<String>()
        return influences.enumerated().map { i, influence in
            var own = page?.ownLine(influence.icon, on: key)
            if let label = own?.label, !shown.insert(label).inserted { own = nil }
            let signal = signal(influence.icon, on: key)
            let line = signal.flatMap { page?.line($0) }
            return SignalInfluenceCard(id: i, influence: influence, own: own, signal: signal, level: line.flatMap { TrendsEngine.mean($0.scores) },
                                       hours: line?.unit == .hours ? line?.average : nil)
        }
    }

    /// The signal an icon stands for. "mind" is mood and motivation on Energy; on Stress it is meditation, which is no signal.
    static func signal(_ icon: String, on key: SignalAboutKey) -> TrendSignal? {
        switch icon {
        case "sleep": .sleep
        case "stress": .stress
        case "energy": .energy
        case "digestion": .digestion
        case "mind": key == .energy ? .mood : nil
        default: nil
        }
    }
}

extension TrendsEngine.Page {
    /// Only for what the member really logs or wears; nil hides the line.
    func ownLine(_ icon: String, on key: SignalAboutKey) -> SignalOwnLine? {
        switch icon {
        case "sleep":
            let nights = line(.sleep)
            guard let average = nights.average else { return nil }
            if nights.unit == .hours {
                let slept = TrendsFormat.hours(average)
                return SignalOwnLine(label: String(localized: "signal.about.own.nights", defaultValue: "Your nights, \(slept)"), line: nights)
            }
            let felt = nights.averageText(average)
            return SignalOwnLine(label: String(localized: "signal.about.own.sleep", defaultValue: "Your sleep, \(felt)"), line: nights)
        case "stress":
            let stress = line(.stress)
            guard let average = stress.average.map(stress.averageText) else { return nil }
            return SignalOwnLine(label: String(localized: "signal.about.own.stress", defaultValue: "Your stress, \(average)"), line: stress)
        case "mind":
            let mood = line(.mood)
            guard SignalInfluenceCard.signal(icon, on: key) == .mood, let average = mood.average.map(mood.averageText) else { return nil }
            return SignalOwnLine(label: String(localized: "signal.about.own.mood", defaultValue: "Your mood, \(average)"), line: mood)
        case "move":
            guard let steps = deviceMetrics.sorted(by: { $0.key < $1.key }).flatMap(\.value).first(where: { $0.kind == .steps }),
                  let average = steps.average else { return nil }
            let text = HealthFormat.integer(average, locale: .current)
            return SignalOwnLine(label: String(localized: "signal.about.own.steps", defaultValue: "Your steps, \(text) a day"), line: plain(steps.values))
        case "food":
            // Focus speaks of refined carbohydrates; the other pages of fibre and whole foods.
            let carbs = key == .focus
            let meals = plain(mealScores { carbs ? $0.glycemic : $0.digestion })
            guard let average = meals.average.map(meals.averageText) else { return nil }
            return SignalOwnLine(label: carbs
                ? String(localized: "signal.about.own.carbs", defaultValue: "Your meals, carb quality \(average)")
                : String(localized: "signal.about.own.plants", defaultValue: "Your meals, plants and fibre \(average)"), line: meals)
        default:
            return nil
        }
    }

    /// Each day's meals averaged; a day without a scored meal stays empty.
    private func mealScores(_ pick: (MealScores) -> Int) -> [Double?] {
        let byDay = Dictionary(food.map { ($0.day, $0.meals) }, uniquingKeysWith: { a, _ in a })
        return days.map { day in
            let scores = (byDay[day] ?? []).compactMap { $0.scores.map(pick) }
            return TrendsEngine.mean(scores.map { Double($0) })
        }
    }

    private func plain(_ values: [Double?]) -> TrendLine {
        TrendLine(days: days, values: values, scores: days.map { _ in nil }, unit: .outOfHundred, average: TrendsEngine.mean(values), previousAverage: nil)
    }
}

/// How often an action already in the plan was done in the last week.
struct SignalActionDays: Equatable, Sendable {
    /// Oldest first, today last; no day from before the action was there.
    let done: [Bool]
    var count: Int { done.filter { $0 }.count }

    /// Nil on its first day and while it was never done: there is nothing to show yet.
    static func of(_ habit: HabitRow, in plan: HabitPlan) -> SignalActionDays? {
        let age: Int = HabitEngine.daysBetween(habit.createdDay, plan.day) ?? 6
        let length = min(7, age + 1)
        guard length > 1 else { return nil }
        let ticked = Set(plan.completions.filter { $0.habitId == habit.id }.map(\.day))
        let days = SignalActionDays(done: (0..<length).reversed().map { ticked.contains(HabitEngine.shift(plan.day, by: -$0)) })
        return days.count > 0 ? days : nil
    }
}
