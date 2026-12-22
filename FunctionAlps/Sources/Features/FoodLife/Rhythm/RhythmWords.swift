import Foundation

/// The dial's clock with what the steppers and drawings need on top.
enum RhythmClock {
    static let day = 24 * 60

    static func minutes(_ text: String) -> Int? { DialClock.minutes(text) }
    static func text(_ minutes: Int) -> String { DialClock.text(minutes) }

    static func shift(_ text: String, by delta: Int) -> String {
        guard let now = DialClock.minutes(text) else { return text }
        return DialClock.text(now + delta)
    }

    /// Minutes from one time to the next time the clock shows the other.
    static func span(from start: String, to end: String) -> Int? {
        guard let a = DialClock.minutes(start), let b = DialClock.minutes(end) else { return nil }
        return DialClock.span(from: a, to: b)
    }

    /// 18:45 as 18.75, for the drawings.
    static func hour(_ text: String) -> Double? { DialClock.minutes(text).map { Double($0) / 60 } }
}

/// The few words the dial and the day pages (`DayWords`, `DialWords`) do not have.
enum RhythmWords {
    static func weekdayLetter(_ weekday: Int) -> String {
        let letters = Calendar.current.veryShortStandaloneWeekdaySymbols
        let index = weekday % 7
        return letters.indices.contains(index) ? letters[index] : ""
    }

    static func trainingFood(_ choice: TrainingFood) -> String {
        switch choice {
        case .before: String(localized: "rhythm.before", defaultValue: "Before")
        case .after: String(localized: "rhythm.after", defaultValue: "After")
        case .both: String(localized: "rhythm.both", defaultValue: "Both")
        }
    }

    /// "Strength, 45 min"
    static func session(_ training: LifeTraining) -> String {
        "\(DayWords.training(training)), \(DialWords.duration(training.minutes))"
    }

    /// The meals of a day by name. A snack is named after its hour, and numbered when two fall in the same part of the day.
    static func meals(_ meals: [(LifeMeal.Slot, String)]) -> [String] {
        let names: [String] = meals.map { slot, at in slot == .snack ? snack(at) : DayWords.meal(slot) }
        return names.indices.map { i in
            guard meals[i].0 == .snack, names.filter({ $0 == names[i] }).count > 1 else { return names[i] }
            return "\(names[i]) \(names[...i].filter { $0 == names[i] }.count)"
        }
    }

    private static func snack(_ at: String) -> String {
        switch RhythmClock.minutes(at) ?? 0 {
        case 4 * 60..<12 * 60: String(localized: "slot.morningSnack", defaultValue: "Morning snack")
        case 12 * 60..<18 * 60: String(localized: "slot.afternoonSnack", defaultValue: "Afternoon snack")
        default: String(localized: "slot.eveningSnack", defaultValue: "Evening snack")
        }
    }

    /// The button that leaves a meal out, and the line that stays in its place.
    static func without(_ slot: LifeMeal.Slot) -> String {
        switch slot {
        case .breakfast: String(localized: "rhythm.meals.no.breakfast", defaultValue: "No breakfast")
        case .lunch: String(localized: "rhythm.meals.no.lunch", defaultValue: "No lunch")
        case .dinner: String(localized: "rhythm.meals.no.dinner", defaultValue: "No dinner")
        case .snack: remove
        }
    }

    static var remove: String { String(localized: "rhythm.meals.remove", defaultValue: "Remove") }
    static var change: String { String(localized: "rhythm.training.change", defaultValue: "Change") }

    /// "Dinner, 19:30"
    static func meal(_ meal: FoodDayMeal) -> String { "\(DayWords.meal(meal.slot)), \(meal.at)" }
}
