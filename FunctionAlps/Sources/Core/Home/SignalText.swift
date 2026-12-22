import Foundation

/// The words the page writes for the signals.
enum SignalText {
    static func title(_ kind: SignalKind) -> String {
        switch kind {
        case .sleep: String(localized: "trends.signal.sleep", defaultValue: "Sleep")
        case .mood: String(localized: "trends.signal.mood", defaultValue: "Mood")
        case .energy: String(localized: "trends.signal.energy", defaultValue: "Energy")
        case .focus: String(localized: "trends.signal.focus", defaultValue: "Focus")
        case .digestion: String(localized: "trends.signal.digestion", defaultValue: "Digestion")
        case .stress: String(localized: "trends.signal.stress", defaultValue: "Stress")
        case .motivation: String(localized: "feeling.motivation", defaultValue: "Motivation")
        }
    }

    /// The word for an answer of 1…10: the check-in sliders' own words, five per signal.
    static func word(_ kind: SignalKind, _ value: Int) -> String {
        let words: [String]
        switch kind {
        case .sleep:
            words = [String(localized: "w.wrecked", defaultValue: "Wrecked"), String(localized: "w.groggy", defaultValue: "Groggy"), okay,
                     String(localized: "w.rested", defaultValue: "Rested"), String(localized: "w.restored", defaultValue: "Restored")]
        case .mood:
            words = [low, String(localized: "w.down", defaultValue: "Down"), okay, good, String(localized: "w.bright", defaultValue: "Bright")]
        case .energy:
            words = [String(localized: "w.drained", defaultValue: "Drained"), low, String(localized: "w.steady", defaultValue: "Steady"), good,
                     String(localized: "w.buzzing", defaultValue: "Buzzing")]
        case .focus:
            words = [String(localized: "w.foggy", defaultValue: "Foggy"), String(localized: "w.hazy", defaultValue: "Hazy"), okay,
                     String(localized: "w.clear", defaultValue: "Clear"), String(localized: "w.sharp", defaultValue: "Sharp")]
        case .digestion:
            words = [String(localized: "w.upset", defaultValue: "Upset"), String(localized: "w.unsettled", defaultValue: "Unsettled"), okay, good,
                     String(localized: "w.settled", defaultValue: "Settled")]
        case .stress:
            words = [tense, String(localized: "w.edgy", defaultValue: "Edgy"), okay, String(localized: "w.eased", defaultValue: "Eased"), calm]
        case .motivation:
            words = [String(localized: "feeling.w.veryLow", defaultValue: "Very low"), String(localized: "feeling.w.low", defaultValue: "Low"),
                     String(localized: "feeling.w.okay", defaultValue: "Okay"), String(localized: "feeling.w.good", defaultValue: "Good"),
                     String(localized: "feeling.w.great", defaultValue: "Great")]
        }
        return words[FeelingValues.wordIndex(value)]
    }

    /// What a square asks while it waits for its answer.
    static func question(_ kind: SignalKind) -> String {
        switch kind {
        case .focus: String(localized: "home.ask.focus", defaultValue: "How clear is your mind?")
        case .energy: String(localized: "home.ask.energy", defaultValue: "How much today?")
        case .sleep: String(localized: "home.ask.sleep", defaultValue: "How was it?")
        case .mood: String(localized: "home.ask.mood", defaultValue: "How are you?")
        case .digestion: String(localized: "home.ask.digestion", defaultValue: "Settled?")
        case .stress: String(localized: "home.ask.stress", defaultValue: "Calm or tense?")
        case .motivation: String(localized: "home.ask.motivation", defaultValue: "For today")
        }
    }

    static func feeling(_ average: Double) -> String {
        if average >= 8.5 { return String(localized: "feeling.w.great", defaultValue: "Great") }
        if average >= 7 { return String(localized: "feeling.w.good", defaultValue: "Good") }
        if average >= 5 { return String(localized: "feeling.w.okay", defaultValue: "Okay") }
        return String(localized: "feeling.w.low", defaultValue: "Low")
    }

    static func average(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1))) }

    /// The two ends of the stress dial.
    static var calm: String { String(localized: "w.calm", defaultValue: "Calm") }
    static var tense: String { String(localized: "w.tense", defaultValue: "Tense") }

    private static var okay: String { String(localized: "w.okay", defaultValue: "Okay") }
    private static var low: String { String(localized: "w.low", defaultValue: "Low") }
    private static var good: String { String(localized: "w.good", defaultValue: "Good") }
}
