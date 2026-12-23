import Foundation

/// Six ready days to start from (owner, 2026-12-23). A template only sets what the member's week already has: waking and bed, meals,
/// work, sessions and small moments. Nothing is written until they use it.
enum DayTemplate: String, CaseIterable, Identifiable, Sendable {
    case activeMorning, calmMorning, workAtHome, officeDay, softEvening, weekend

    var id: String { rawValue }

    private var times: (wake: String, bed: String) {
        switch self {
        case .activeMorning: ("06:30", "22:30")
        case .calmMorning: ("07:00", "22:45")
        case .workAtHome: ("07:00", "22:45")
        case .officeDay: ("06:45", "22:45")
        case .softEvening: ("07:00", "22:30")
        case .weekend: ("08:30", "23:30")
        }
    }

    private var mealTimes: (breakfast: String, lunch: String, dinner: String) {
        switch self {
        case .activeMorning: ("07:30", "12:30", "19:30")
        case .calmMorning: ("07:45", "12:30", "19:30")
        case .workAtHome: ("07:30", "12:30", "19:30")
        case .officeDay: ("07:15", "12:15", "19:45")
        case .softEvening: ("07:30", "12:30", "18:45")
        case .weekend: ("09:15", "13:00", "19:45")
        }
    }

    /// Where the work is; nil = it keeps what the member's day says, the office when it says nothing.
    private var workKind: LifeWork.Kind? {
        switch self {
        case .workAtHome: .home
        case .officeDay: .office
        case .weekend: .off
        case .activeMorning, .calmMorning, .softEvening: nil
        }
    }

    private var workHours: (start: String, end: String) {
        switch self {
        case .calmMorning: ("09:00", "17:30")
        case .officeDay: ("08:30", "17:30")
        case .activeMorning, .workAtHome, .softEvening, .weekend: ("08:30", "17:00")
        }
    }

    private var training: [LifeTraining] {
        func walk(_ at: String, _ minutes: Int) -> LifeTraining { LifeTraining(kind: .walk, at: at, minutes: minutes, effort: .easy) }
        func strength(_ at: String) -> LifeTraining { LifeTraining(kind: .strength, at: at, minutes: 45, effort: .medium) }
        switch self {
        case .activeMorning: return [walk("06:45", 20), strength("18:00")]
        case .calmMorning: return []
        case .workAtHome: return [walk("13:10", 20)]
        case .officeDay: return [walk("12:50", 20), strength("18:30")]
        case .softEvening: return [walk("19:30", 20)]
        case .weekend: return [walk("10:30", 60)]
        }
    }

    private var moments: [LifeMoment] {
        func moment(_ kind: LifeMoment.Kind, _ at: String, _ minutes: Int) -> LifeMoment { LifeMoment(kind: kind, at: at, minutes: minutes) }
        switch self {
        case .activeMorning: return [moment(.move, "07:10", 5)]
        case .calmMorning: return [moment(.breath, "07:15", 5)]
        case .workAtHome: return [moment(.move, "10:30", 5), moment(.move, "15:00", 5)]
        case .officeDay: return []
        case .softEvening: return [moment(.journal, "21:00", 10), moment(.breath, "21:45", 5)]
        case .weekend: return [moment(.mindful, "16:00", 20)]
        }
    }

    /// The template laid over one day of the member's week. Where they eat stays.
    func day(over old: LifeDay) -> LifeDay {
        var day = old
        day.wake = times.wake
        day.sleep = times.bed
        let at = mealTimes
        let meals: [(slot: LifeMeal.Slot, at: String)] = [(.breakfast, at.breakfast), (.lunch, at.lunch), (.dinner, at.dinner)]
        day.meals = meals.map { meal in LifeMeal(slot: meal.slot, at: meal.at, place: old.meals.first { $0.slot == meal.slot }?.place) }
        let kind: LifeWork.Kind = workKind ?? (LifeDayEdit.isWorkDay(old) ? old.work?.kind ?? .office : .office)
        day.work = kind == .off ? LifeWork(kind: .off, start: nil, end: nil) : LifeWork(kind: kind, start: workHours.start, end: workHours.end)
        day.training = training
        day.moments = moments.isEmpty ? nil : moments
        return day
    }

    func applied(to life: FoodLife, on weekdays: [Int]) -> FoodLife {
        weekdays.reduce(life) { life, weekday in
            LifeDayEdit.change(weekday, in: life) { day in day = self.day(over: day) }
        }
    }

    var name: String {
        switch self {
        case .activeMorning: String(localized: "template.active", defaultValue: "Active morning")
        case .calmMorning: String(localized: "template.calm", defaultValue: "Calm morning")
        case .workAtHome: String(localized: "template.home", defaultValue: "Work at home")
        case .officeDay: String(localized: "template.office", defaultValue: "Office day")
        case .softEvening: String(localized: "template.evening", defaultValue: "Soft evening")
        case .weekend: String(localized: "template.weekend", defaultValue: "Weekend")
        }
    }

    var line: String {
        switch self {
        case .activeMorning: String(localized: "template.active.line", defaultValue: "Up early, a walk outside, a short exercise snack, breakfast, sport in the evening")
        case .calmMorning: String(localized: "template.calm.line", defaultValue: "Five minutes of breathing, breakfast, then work")
        case .workAtHome: String(localized: "template.home.line", defaultValue: "Two exercise snacks and a walk after lunch")
        case .officeDay: String(localized: "template.office.line", defaultValue: "Office, a walk after lunch, sport in the evening")
        case .softEvening: String(localized: "template.evening.line", defaultValue: "Earlier dinner, short walk, journal, breathing, bed")
        case .weekend: String(localized: "template.weekend.line", defaultValue: "A later start, a long walk, a quiet moment")
        }
    }
}
