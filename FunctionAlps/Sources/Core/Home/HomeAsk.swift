import Foundation

/// What Orbi asks at the top of Home. He always asks something: first what belongs to the moment, then what is still open today.
enum HomeAsk: Sendable, Equatable {
    case sleep, start, day, body, evening, more
    case signal(SignalKind)

    /// `lastAnswer` = the hour of today's latest check-in: a part of the day already told is not asked about again.
    static func pick(_ moment: HomeMoment, hour: Int, values: FeelingValues, lastAnswer: Int?) -> HomeAsk {
        let told = lastAnswer.map { HomeLayout.moment(hour: $0, workout: false) == HomeLayout.moment(hour: hour, workout: false) } ?? false
        func open(_ kinds: [SignalKind]) -> HomeAsk? { kinds.first { values[$0] == nil }.map(HomeAsk.signal) }
        switch moment {
        case .morning:
            if values[.sleep] == nil { return .sleep }
            return open([.mood, .energy]) ?? .start
        case .training: return .body
        case .midday: return told ? open([.mood, .energy, .digestion, .focus, .stress]) ?? .more : .day
        case .evening: return told ? open([.mood, .energy, .digestion, .focus, .stress]) ?? .more : .evening
        }
    }

    var text: String {
        switch self {
        case .sleep, .signal(.sleep): String(localized: "home.orbi.morning", defaultValue: "How did you sleep?")
        case .start: String(localized: "home.orbi.start", defaultValue: "How is your day starting?")
        case .day: String(localized: "home.orbi.midday", defaultValue: "How is your day going?")
        case .body: String(localized: "home.orbi.training", defaultValue: "How is your body today?")
        case .evening: String(localized: "home.orbi.dayWent", defaultValue: "How did your day go?")
        case .more: String(localized: "home.orbi.more", defaultValue: "Anything else to tell me?")
        case .signal(.mood): String(localized: "feel.title", defaultValue: "How do you feel?")
        case .signal(.energy): String(localized: "home.orbi.energy", defaultValue: "How is your energy?")
        case .signal(.digestion): String(localized: "home.orbi.digestion", defaultValue: "How is your digestion?")
        case .signal(let kind): SignalText.question(kind)
        }
    }
}
