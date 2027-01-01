import Foundation

/// The discovery (owner, 2027-01-01): Orbi asks, in writing, one thing at a time. What is known already is shown, not asked again.
struct DiscoveryDraft: Codable, Equatable, Sendable {
    var step = 0
    var sex: String?
    var age = ""
    var height = ""
    var weight = ""
    var activity: String?
    var week: String?
    var goals: [String] = []
    var wake = "07:00"

    private static func key(_ userId: String) -> String { "fa.discovery.\(userId)" }
    static func load(userId: String, defaults: UserDefaults = .standard) -> DiscoveryDraft {
        defaults.data(forKey: key(userId)).flatMap { try? JSONDecoder().decode(DiscoveryDraft.self, from: $0) } ?? DiscoveryDraft()
    }
    func save(userId: String, defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key(userId)) }
    }
    static func clear(userId: String, defaults: UserDefaults = .standard) { defaults.removeObject(forKey: key(userId)) }
}

enum DiscoveryStep: Int, CaseIterable, Sendable {
    case hello, body, sex, week, activity, goals, wake, done

    /// How far the first thread has gone round on this page: it closes its loop on the last one.
    var woven: Double { Double(rawValue) / Double(Self.allCases.count - 1) }
}

/// The values are those of day 1's questionnaire, so that it never asks them again.
enum DiscoveryLogic {
    static let questionnaire = "foundation_d1_you_today"
    static let mostGoals = 3
    static let goals = ["energy", "sleep", "stress", "lose_weight", "strength_muscle", "move_comfortably", "digestion", "focus", "healthy_ageing"]
    static let weeks = ["regular", "variable", "shift", "travel", "not_working"]

    static func toggled(_ goal: String, in goals: [String]) -> [String] {
        if goals.contains(goal) { return goals.filter { $0 != goal } }
        return goals.count < mostGoals ? goals + [goal] : goals
    }

    static func canGoOn(_ step: DiscoveryStep, _ draft: DiscoveryDraft) -> Bool {
        switch step {
        case .hello, .wake, .done: true
        case .body: !draft.age.isEmpty && !draft.height.isEmpty && !draft.weight.isEmpty && BaselineLogic.ageError(draft.age) == nil
            && BaselineLogic.heightError(draft.height) == nil && BaselineLogic.weightError(draft.weight) == nil
        case .sex: draft.sex != nil
        case .week: draft.week != nil
        case .activity: draft.activity != nil
        case .goals: !draft.goals.isEmpty
        }
    }

    static func answers(_ draft: DiscoveryDraft) -> [String: JSONValue] {
        var out: [String: JSONValue] = ["wake_time_workdays": .string(draft.wake)]
        if let week = draft.week { out["work_schedule_type"] = .string(week) }
        if !draft.goals.isEmpty { out["primary_goals"] = .array(draft.goals.map(JSONValue.string)) }
        return out
    }

    static func name(goal: String) -> String {
        switch goal {
        case "energy": String(localized: "discovery.goal.energy", defaultValue: "More energy")
        case "sleep": String(localized: "discovery.goal.sleep", defaultValue: "Better sleep")
        case "stress": String(localized: "discovery.goal.stress", defaultValue: "Less stress")
        case "lose_weight": String(localized: "discovery.goal.weight", defaultValue: "Lose weight")
        case "strength_muscle": String(localized: "discovery.goal.strength", defaultValue: "Build strength and muscle")
        case "move_comfortably": String(localized: "discovery.goal.move", defaultValue: "Move more comfortably")
        case "digestion": String(localized: "discovery.goal.digestion", defaultValue: "Better digestion")
        case "focus": String(localized: "discovery.goal.focus", defaultValue: "Focus and clarity")
        default: String(localized: "discovery.goal.ageing", defaultValue: "Healthy ageing")
        }
    }

    static func name(week: String) -> String {
        switch week {
        case "regular": String(localized: "discovery.week.regular", defaultValue: "Regular hours")
        case "variable": String(localized: "discovery.week.variable", defaultValue: "Variable hours")
        case "shift": String(localized: "discovery.week.shift", defaultValue: "Shift work")
        case "travel": String(localized: "discovery.week.travel", defaultValue: "Lots of travel")
        default: String(localized: "discovery.week.none", defaultValue: "Not working at the moment")
        }
    }

    /// The name to say, nil when the account only has a stand-in.
    static func firstName(_ name: String?) -> String? {
        guard let first = name?.split(separator: " ").first.map(String.init), !first.contains("@"), !["Member", "Client"].contains(first) else { return nil }
        return first
    }
}
