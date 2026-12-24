import Foundation

/// The dial in words: names, hours, and the whole day as one sentence for VoiceOver.
enum DialWords {
    static func kind(_ kind: DialKind) -> String {
        switch kind {
        case .sleep: return String(localized: "life.dial.sleep", defaultValue: "Sleep")
        case .awake: return String(localized: "life.dial.awake", defaultValue: "Awake")
        case .work: return String(localized: "life.dial.work", defaultValue: "Work")
        case .training: return String(localized: "life.dial.training", defaultValue: "Training")
        case .meal: return String(localized: "life.dial.meals", defaultValue: "Meals")
        case .digesting: return String(localized: "life.dial.digesting", defaultValue: "Digesting")
        case .calm: return String(localized: "life.dial.calm", defaultValue: "Breath and calm")
        case .writing: return String(localized: "life.dial.writing", defaultValue: "Time for you")
        }
    }

    /// The kind as this day has it: a walk or a break is movement, not training.
    static func name(_ kind: DialKind, _ day: DialDay) -> String {
        guard kind == .training, day.moments.contains(where: \.light) else { return Self.kind(kind) }
        return String(localized: "life.dial.movement", defaultValue: "Movement")
    }

    /// "8" and "h", "7 h 30" or "45" and "min": the unit is drawn smaller when there is one.
    static func hours(_ minutes: Int) -> (value: String, unit: String?) {
        if minutes < 60 { return (String(minutes), "min") }
        if minutes % 60 == 0 { return (String(minutes / 60), "h") }
        let rest = minutes % 60
        return (String(minutes / 60) + " h " + (rest < 10 ? "0" : "") + String(rest), nil)
    }

    static func duration(_ minutes: Int) -> String {
        let h = hours(minutes)
        guard let unit = h.unit else { return h.value }
        return h.value + " " + unit
    }

    /// Meals are counted: half an hour is only how a meal is drawn.
    static func amount(_ kind: DialKind, _ day: DialDay) -> String {
        kind == .meal ? String(day.mealCount) : duration(day.minutes(kind))
    }

    static func parts(_ kind: DialKind, _ day: DialDay) -> (value: String, unit: String?) {
        kind == .meal ? (String(day.mealCount), nil) : hours(day.minutes(kind))
    }

    static func legend(_ kind: DialKind, _ day: DialDay) -> String { name(kind, day) + ", " + amount(kind, day) }

    /// What is under a finger.
    static func name(at minute: Int, in day: DialDay) -> String {
        if let moment = day.moment(at: minute) { return name(moment) }
        return Self.kind(day.kind(at: minute))
    }

    static func name(_ moment: DialDay.Moment) -> String {
        if let slot = moment.slot { return DayWords.meal(slot) }
        if let title = moment.title { return moment.own ? title : DayWords.byPractice(title) }
        if let sport = moment.sport { return DayWords.sport(sport) }
        if let small = moment.small { return DayWords.moment(small) }
        return kind(moment.kind)
    }

    static func spoken(time: Int, name: String) -> String { DialClock.text(time) + ", " + name }

    static func summary(_ day: DialDay) -> String {
        var lines: [String] = [String(localized: "life.dial.a11y.title", defaultValue: "The day as a 24 hour circle.")]
        if let from = day.asleepFrom, let wake = day.wake {
            lines.append(String(localized: "life.dial.a11y.sleep", defaultValue: "Asleep from \(DialClock.text(from)) to \(DialClock.text(wake))."))
        }
        if let night = day.night {
            lines.append(String(localized: "life.dial.a11y.tonight", defaultValue: "Bed tonight at \(DialClock.text(night.bed))."))
        }
        if let start = day.workStart, let end = day.workEnd {
            lines.append(String(localized: "life.dial.a11y.work", defaultValue: "Work from \(DialClock.text(start)) to \(DialClock.text(end))."))
        }
        let meals = day.moments.filter { $0.kind == .meal }
        func times(_ list: [DialDay.Moment]) -> String { list.map { DialClock.text($0.start) }.formatted(.list(type: .and)) }
        if day.live {
            let eaten = meals.filter(\.counted), coming = meals.filter { !$0.counted }
            if !eaten.isEmpty { lines.append(String(localized: "food.day.a11y.eaten", defaultValue: "Eaten: \(times(eaten)).")) }
            if !coming.isEmpty { lines.append(String(localized: "food.day.a11y.coming", defaultValue: "Still to come: \(times(coming)).")) }
        } else if !meals.isEmpty {
            lines.append(String(localized: "life.dial.a11y.meals", defaultValue: "Meals at \(times(meals))."))
        }
        let breaks = day.moments.filter { $0.small == .move && !$0.passed }.map { DialClock.text($0.start) }
        if !breaks.isEmpty {
            lines.append(String(localized: "life.dial.a11y.breaks", defaultValue: "Movement breaks at \(breaks.formatted(.list(type: .and)))."))
        }
        for one in day.moments where one.kind != .meal && one.small != .move && !one.passed {
            lines.append(String(localized: "life.dial.a11y.training", defaultValue: "\(name(one)) at \(DialClock.text(one.start)), \(duration(one.minutes ?? one.length))."))
        }
        return lines.joined(separator: " ")
    }
}

/// The words of the member's week.
enum DayWords {
    static func meal(_ slot: LifeMeal.Slot) -> String {
        switch slot {
        case .breakfast: return String(localized: "meal.type.breakfast", defaultValue: "Breakfast")
        case .lunch: return String(localized: "meal.type.lunch", defaultValue: "Lunch")
        case .snack: return String(localized: "meal.type.snack", defaultValue: "Snack")
        case .dinner: return String(localized: "meal.type.dinner", defaultValue: "Dinner")
        }
    }

    static func place(_ place: LifeMeal.Place) -> String {
        switch place {
        case .home: return String(localized: "life.day.place.home", defaultValue: "At home")
        case .lunchbox: return String(localized: "life.day.place.lunchbox", defaultValue: "Lunchbox")
        case .canteen: return String(localized: "life.day.place.canteen", defaultValue: "Canteen")
        case .restaurant: return String(localized: "life.day.place.restaurant", defaultValue: "Restaurant")
        }
    }

    static func sport(_ kind: LifeTraining.Kind) -> String {
        switch kind {
        case .strength: return String(localized: "life.day.sport.strength", defaultValue: "Strength")
        case .endurance: return String(localized: "life.day.sport.endurance", defaultValue: "Endurance")
        case .intervals: return String(localized: "life.day.sport.intervals", defaultValue: "Intervals")
        case .match: return String(localized: "life.day.sport.match", defaultValue: "A match")
        case .yoga: return String(localized: "life.day.sport.yoga", defaultValue: "Yoga")
        case .walk: return String(localized: "life.day.sport.walk", defaultValue: "A walk")
        }
    }

    static func moment(_ kind: LifeMoment.Kind) -> String {
        switch kind {
        case .move: return String(localized: "life.moment.move", defaultValue: "Movement break")
        case .breath: return String(localized: "life.moment.breath", defaultValue: "Breathing")
        case .mindful: return String(localized: "life.moment.mindful", defaultValue: "Mindfulness")
        case .journal: return String(localized: "life.moment.journal", defaultValue: "Journal")
        }
    }

    /// The practice's title for its own workouts, else the sport.
    static func training(_ session: LifeTraining) -> String { session.practiceTitle ?? sport(session.kind) }

    static var fromPractice: String { String(localized: "life.practice", defaultValue: "From your practice") }

    static func byPractice(_ title: String) -> String { String(localized: "life.practice.named", defaultValue: "\(title), from your practice") }

    static func effort(_ effort: LifeTraining.Effort) -> String {
        switch effort {
        case .easy: return String(localized: "life.day.effort.easy", defaultValue: "Easy")
        case .medium: return String(localized: "life.day.effort.medium", defaultValue: "Medium")
        case .hard: return String(localized: "life.day.effort.hard", defaultValue: "Hard")
        }
    }

    static func work(_ kind: LifeWork.Kind) -> String {
        switch kind {
        case .office: return String(localized: "life.day.work.office", defaultValue: "Office")
        case .home: return String(localized: "life.day.work.home", defaultValue: "Home")
        case .off: return String(localized: "life.day.work.off", defaultValue: "Day off")
        }
    }

    static func change(_ kind: DayChange.Kind) -> String {
        switch kind {
        case .sleptBadly: return String(localized: "life.different.sleptBadly", defaultValue: "Slept badly")
        case .lateMeeting: return String(localized: "life.different.lateMeeting", defaultValue: "Late meeting")
        case .eatingOut: return String(localized: "life.different.eatingOut", defaultValue: "Eating out")
        case .noTime: return String(localized: "life.different.noTime", defaultValue: "No time to cook")
        case .travelling: return String(localized: "life.different.travelling", defaultValue: "Travelling")
        case .guests: return String(localized: "life.different.guests", defaultValue: "Guests")
        case .custom: return String(localized: "life.different.custom", defaultValue: "Something else")
        }
    }

    // MARK: Weekdays (1 = Monday)

    private static func mondayFirst(_ names: [String]) -> [String] { Array(names.dropFirst()) + Array(names.prefix(1)) }

    static func weekday(_ day: Int) -> String {
        let names = mondayFirst(Calendar.current.standaloneWeekdaySymbols)
        return names.indices.contains(day - 1) ? capital(names[day - 1]) : ""
    }

    static func shortWeekday(_ day: Int) -> String {
        let names = mondayFirst(Calendar.current.shortStandaloneWeekdaySymbols)
        return names.indices.contains(day - 1) ? capital(names[day - 1].replacingOccurrences(of: ".", with: "")) : ""
    }

    private static func capital(_ text: String) -> String { text.prefix(1).uppercased() + String(text.dropFirst()) }

    /// "Every day", "Monday to Friday", "The weekend", or the names one by one.
    static func weekdays(_ days: [Int]) -> String {
        let list = Set(days).filter { (1...7).contains($0) }.sorted()
        switch list {
        case []: return ""
        case [1, 2, 3, 4, 5, 6, 7]: return String(localized: "life.days.every", defaultValue: "Every day")
        case [1, 2, 3, 4, 5]: return String(localized: "life.days.work", defaultValue: "Monday to Friday")
        case [6, 7]: return String(localized: "life.days.weekend", defaultValue: "Saturday and Sunday")
        case let one where one.count == 1: return weekday(one[0])
        default: return list.map(shortWeekday).formatted(.list(type: .and))
        }
    }
}
