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
        "\(DayWords.sport(training.kind)), \(DialWords.duration(training.minutes))"
    }

    /// "Dinner, 19:30"
    static func meal(_ meal: FoodDayMeal) -> String { "\(DayWords.meal(meal.slot)), \(meal.at)" }
}
