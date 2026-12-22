import Foundation

/// The sums the macro and target pages read from the meal log. Nil always means "nothing to read", never zero.
enum MacroPageMath {
    struct Day: Sendable, Equatable {
        let day: Date
        let value: Double?
    }

    static func value(_ key: String, of meal: MealLog) -> Double? {
        switch key {
        case "kcal": meal.totalCalories
        case "protein": meal.totalProteinG
        case "carbs": meal.totalCarbsG
        case "fat": meal.totalFatG
        case "fibre": meal.totalFiberG ?? meal.micros["fiber_g"]
        default: nil
        }
    }

    /// Zero with no meal at all (nothing eaten yet); nil when meals exist but none carries the value.
    static func total(_ key: String, meals: [MealLog]) -> Double? {
        if meals.isEmpty { return 0 }
        let values: [Double] = meals.compactMap { value(key, of: $0) }
        return values.isEmpty ? nil : values.reduce(0, +)
    }

    /// How much of the target is eaten, for the drawings: 0 without one of the two.
    static func fraction(_ eaten: Double?, of target: Int?) -> Double {
        guard let eaten, let target, target > 0 else { return 0 }
        return eaten / Double(target)
    }

    /// The last `days` days, oldest first; a day without a logged value stays empty.
    static func series(_ key: String, meals: [MealLog], days: Int = 7, now: Date = Date(), calendar: Calendar = .current) -> [Day] {
        (0..<days).reversed().compactMap { back -> Day? in
            guard let day = calendar.date(byAdding: .day, value: -back, to: now) else { return nil }
            let values: [Double] = meals.filter { calendar.isDate($0.loggedAt, inSameDayAs: day) }.compactMap { value(key, of: $0) }
            return Day(day: calendar.startOfDay(for: day), value: values.isEmpty ? nil : values.reduce(0, +))
        }
    }

    /// Mean over the days that have something above zero; nil when there is none.
    static func average(_ series: [Day]) -> Double? {
        let logged: [Double] = series.compactMap(\.value).filter { $0 > 0 }
        return logged.isEmpty ? nil : logged.reduce(0, +) / Double(logged.count)
    }

    /// Meals that hold some of this macro, biggest first.
    static func ranked(_ key: String, meals: [MealLog]) -> [MealLog] {
        meals.filter { (value(key, of: $0) ?? 0) > 0 }.sorted { (value(key, of: $0) ?? 0) > (value(key, of: $1) ?? 0) }
    }

    /// The day's mean of the three food scores over the scored meals (as the Food tab reads them).
    static func quality(_ meals: [MealLog]) -> MealScores? {
        let scored = meals.compactMap(\.scores)
        guard !scored.isEmpty else { return nil }
        func mean(_ pick: (MealScores) -> Int) -> Int {
            let sum: Int = scored.reduce(0) { $0 + pick($1) }
            return Int((Double(sum) / Double(scored.count)).rounded())
        }
        return MealScores(inflammation: mean { $0.inflammation }, glycemic: mean { $0.glycemic }, digestion: mean { $0.digestion })
    }

    /// Each macro's share of the energy in grams; carbs take the rounding remainder.
    static func split(protein: Int, carbs: Int, fat: Int) -> (protein: Int, carbs: Int, fat: Int) {
        let total: Int = protein * 4 + carbs * 4 + fat * 9
        guard total > 0 else { return (0, 0, 0) }
        let p = Int((Double(protein * 4) / Double(total) * 100).rounded())
        let f = Int((Double(fat * 9) / Double(total) * 100).rounded())
        return (p, max(0, 100 - p - f), f)
    }

    /// A day's grams over its meals, along each meal's energy. Whole grams that always add up to the total; none without any energy.
    static func shared(_ total: Int, over energy: [Int]) -> [Int] {
        guard total > 0, energy.contains(where: { $0 > 0 }) else { return [] }
        return NutritionMath.distribute(total, ratios: energy.map { Double(max(0, $0)) })
    }

    /// The catalogue's warnings open with a warning sign; the pages say it with words and a dot instead.
    static func plainWarning(_ message: String) -> String {
        message.replacingOccurrences(of: "\u{26A0}\u{FE0F}", with: "")
            .replacingOccurrences(of: "\u{26A0}", with: "")
            .trimmingCharacters(in: .whitespaces)
    }
}
