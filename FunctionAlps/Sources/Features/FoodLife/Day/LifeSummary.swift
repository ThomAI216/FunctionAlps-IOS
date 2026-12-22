import Foundation

/// Each part of the member's week in one line. Nil = not told yet.
enum LifeSummary {
    static func line(_ topic: LifeTopic, _ life: FoodLife, weekday: Int) -> String? {
        switch topic {
        case .sleep: return sleep(life.day(weekday: weekday))
        case .work: return work(life)
        case .meals: return meals(life.day(weekday: weekday))
        case .training: return training(life)
        case .household: return household(life)
        case .kitchen: return kitchen(life)
        case .cooking: return cooking(life)
        case .budget: return budget(life)
        case .coffee: return coffee(life)
        }
    }

    static func title(_ topic: LifeTopic) -> String {
        switch topic {
        case .sleep: return String(localized: "life.topic.sleep", defaultValue: "Your sleep")
        case .work: return String(localized: "life.topic.work", defaultValue: "Your work")
        case .meals: return String(localized: "life.topic.meals", defaultValue: "Your meals")
        case .training: return String(localized: "life.topic.training", defaultValue: "Your sport")
        case .household: return String(localized: "life.topic.household", defaultValue: "Who you cook for")
        case .kitchen: return String(localized: "life.topic.kitchen", defaultValue: "Lunch at work")
        case .cooking: return String(localized: "life.topic.cooking", defaultValue: "Time to cook")
        case .budget: return String(localized: "life.topic.budget", defaultValue: "Your budget")
        case .coffee: return String(localized: "life.topic.coffee", defaultValue: "Your last coffee")
        }
    }

    static var notTold: String { String(localized: "life.summary.notTold", defaultValue: "Not told yet") }

    static func sleep(_ day: LifeDay) -> String {
        String(localized: "life.summary.sleep", defaultValue: "Bed at \(day.sleep), up at \(day.wake)")
    }

    static func meals(_ day: LifeDay) -> String {
        let times = day.meals.compactMap { DialClock.minutes($0.at) }.sorted().map(DialClock.text)
        return times.formatted(.list(type: .and))
    }

    /// "Office: Mon, Tue and Thu. Home: Wed."
    static func work(_ life: FoodLife) -> String? {
        guard life.days.contains(where: { $0.work != nil }) else { return nil }
        let parts: [String] = [LifeWork.Kind.office, .home].compactMap { kind in
            let days = life.days.filter { $0.work?.kind == kind }.map(\.weekday)
            return days.isEmpty ? nil : named(DayWords.work(kind), days)
        }
        return parts.isEmpty ? String(localized: "life.summary.noWork", defaultValue: "No work days") : parts.joined(separator: ". ")
    }

    static func training(_ life: FoodLife) -> String {
        let parts: [String] = LifeTraining.Kind.allCases.compactMap { kind in
            let days = life.days.filter { day in day.training.contains { $0.kind == kind } }.map(\.weekday)
            return days.isEmpty ? nil : named(DayWords.sport(kind), days)
        }
        return parts.isEmpty ? String(localized: "life.summary.noTraining", defaultValue: "No training for now") : parts.joined(separator: ". ")
    }

    private static func named(_ name: String, _ days: [Int]) -> String {
        String(localized: "life.summary.named", defaultValue: "\(name): \(DayWords.weekdays(days))")
    }

    static func household(_ life: FoodLife) -> String? {
        guard let home = life.household else { return nil }
        let adults = home.adults == 1
            ? String(localized: "life.summary.adult", defaultValue: "1 adult")
            : String(localized: "life.summary.adults", defaultValue: "\(home.adults) adults")
        guard home.children > 0 else { return adults }
        let children = home.children == 1
            ? String(localized: "life.summary.child", defaultValue: "1 child")
            : String(localized: "life.summary.children", defaultValue: "\(home.children) children")
        return adults + ", " + children
    }

    static func kitchen(_ life: FoodLife) -> String? {
        guard let kitchen = life.kitchen else { return nil }
        var has: [String] = []
        if kitchen.fridge { has.append(String(localized: "lifeWork.fridge", defaultValue: "Fridge")) }
        if kitchen.microwave { has.append(String(localized: "lifeWork.microwave", defaultValue: "Microwave")) }
        if kitchen.canteen { has.append(DayWords.place(.canteen)) }
        if kitchen.restaurants { has.append(String(localized: "lifeWork.restaurants", defaultValue: "Restaurants nearby")) }
        return has.isEmpty ? String(localized: "life.summary.noKitchen", defaultValue: "Nothing there, lunch travels with you") : has.formatted(.list(type: .and))
    }

    static func cooking(_ life: FoodLife) -> String? {
        guard let time = life.cooking else { return nil }
        return String(localized: "life.summary.cooking", defaultValue: "\(time.weekdayMinutes) min in the week, \(time.weekendMinutes) min at the weekend")
    }

    static func prep(_ life: FoodLife) -> String? {
        guard let weekday = life.cooking?.prepWeekday else { return nil }
        guard let minutes = life.cooking?.prepMinutes else { return DayWords.weekday(weekday) }
        return DayWords.weekday(weekday) + ", " + DialWords.duration(minutes)
    }

    static func budget(_ life: FoodLife) -> String? {
        life.budget.map { String(localized: "life.summary.budget", defaultValue: "About \($0.weeklyChf) CHF a week") }
    }

    static func coffee(_ life: FoodLife) -> String? {
        life.lastCoffee.map { String(localized: "life.summary.coffee", defaultValue: "Around \($0)") }
    }

    /// What a day of the week is like: "Office, strength 18:00".
    static func day(_ day: LifeDay) -> String {
        var parts: [String] = []
        if let work = day.work { parts.append(DayWords.work(work.kind)) }
        for session in day.training { parts.append(DayWords.sport(session.kind) + " " + session.at) }
        return parts.isEmpty ? String(localized: "life.summary.free", defaultValue: "A free day") : parts.joined(separator: ", ")
    }
}
