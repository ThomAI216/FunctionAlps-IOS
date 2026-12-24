import Foundation

/// What Orbi says when he opens, and three or four things to try: those that fit the page he was called from, then those of the hour.
enum OrbiOpening {
    static func greeting(hour: Double, name: String?) -> String {
        let moment: String = switch hour {
        case 5..<11: String(localized: "orbi.open.morning", defaultValue: "Good morning")
        case 11..<12: String(localized: "orbi.open.noon", defaultValue: "Almost noon")
        case 12..<LivingHour.darkFrom: String(localized: "orbi.open.afternoon", defaultValue: "Good afternoon")
        default: String(localized: "orbi.open.evening", defaultValue: "Good evening")
        }
        let name = name?.trimmingCharacters(in: .whitespaces) ?? ""
        let hello: String = name.isEmpty ? moment + "." : moment + ", " + name + "."
        return hello + "\n" + String(localized: "orbi.open.listening", defaultValue: "I'm listening.")
    }

    static let most = 4

    static func tries(hour: Double, page: String) -> [OrbiTry] {
        let here: [OrbiTry] = switch page {
        case "food", "recipes", "pantry", "groceries": [.cook, .meal]
        case "workouts": [.short]
        case "trends", "health": [.week, .dip]
        case "messages", "careplan": [.team]
        case "library": [.read]
        case "day", "actions": [.late]
        default: []
        }
        let now: [OrbiTry] = switch hour {
        case 5..<11: [.night, .meal, .short, .cook]
        case 11..<14.5: [.meal, .menu, .short, .dip]
        case 14.5..<LivingHour.darkFrom: [.dip, .short, .cook, .meal]
        case LivingHour.darkFrom..<21: [.menu, .cook, .day, .short]
        default: [.day, .meal, .team, .read]
        }
        var out: [OrbiTry] = []
        for item in here + now where !out.contains(item) { out.append(item) }
        return Array(out.prefix(most))
    }
}

/// One thing to try. Said as the member would say it; a tap says it for them, or opens what it needs.
enum OrbiTry: String, CaseIterable, Sendable, Identifiable {
    case meal, menu, short, dip, night, day, cook, week, read, team, late

    enum Way: Equatable, Sendable {
        /// The member tells it: the microphone opens.
        case talk
        case say
        case menuPhoto
    }

    var id: String { rawValue }

    var way: Way {
        switch self {
        case .meal, .night, .day, .team: .talk
        case .menu: .menuPhoto
        case .short, .dip, .cook, .week, .read, .late: .say
        }
    }

    var tone: OrbiTone {
        switch self {
        case .meal: .meal
        case .menu: .energy
        case .short: .move
        case .dip: .stress
        case .night, .week: .sleep
        case .day: .mood
        case .cook: .kitchen
        case .read: .answer
        case .team, .late: .plan
        }
    }

    var words: String {
        switch self {
        case .meal: String(localized: "orbi.try.meal", defaultValue: "Tell you what I ate")
        case .menu: String(localized: "orbi.try.menu", defaultValue: "Read a restaurant menu")
        case .short: String(localized: "orbi.try.short", defaultValue: "I only have 20 minutes")
        case .dip: String(localized: "orbi.try.dip", defaultValue: "Why do I dip at 3 pm?")
        case .night: String(localized: "orbi.try.night", defaultValue: "Tell you how I slept")
        case .day: String(localized: "orbi.try.day", defaultValue: "Tell you about my day")
        case .cook: String(localized: "orbi.try.cook", defaultValue: "What can I cook with what I have?")
        case .week: String(localized: "orbi.try.week", defaultValue: "How did I sleep this week?")
        case .read: String(localized: "orbi.try.read", defaultValue: "Something to read about sleep")
        case .team: String(localized: "orbi.try.team", defaultValue: "Write to my team")
        case .late: String(localized: "orbi.try.late", defaultValue: "I'm home late tonight")
        }
    }
}
