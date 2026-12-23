import Foundation

// "Food that fits your life" (owner, 2026-12-22): the member's ordinary week (sleep, work, sport, meals, household,
// kitchen, budget) and what the server makes of it. Clock times are "HH:mm" strings in the member's own time zone and
// days are "yyyy-MM-dd", like the meal plan. Wire keys are snake_case (`JSON` converts them); shapes: docs/FOOD_LIFE.md.

/// `member_food_life.data`: every field the member told us, all optional until they do.
struct FoodLife: Codable, Sendable, Equatable {
    var household: FoodHousehold?
    /// Seven rows, Monday (1) to Sunday (7). Always complete: the server fills a missing day with its defaults.
    var days: [LifeDay]
    var kitchen: WorkKitchen?
    var cooking: CookingTime?
    /// Eat before training, after, both; nil = not answered.
    var trainingFood: TrainingFood?
    var budget: FoodBudgetGoal?
    /// The usual last coffee, "HH:mm".
    var lastCoffee: String?
    /// The amounts may move between the meals and days of the week. Never on by itself.
    var followRhythm: Bool
    /// "Does your practitioner need to look first?" `practitioner` = times only, amounts never move. Never says why.
    var safety: FoodSafety?

    func day(weekday: Int) -> LifeDay { days.first { $0.weekday == weekday } ?? .standard(weekday: weekday) }

    static let standard = FoodLife(household: nil, days: (1...7).map(LifeDay.standard(weekday:)), kitchen: nil, cooking: nil, trainingFood: nil, budget: nil, lastCoffee: nil, followRhythm: false, safety: nil)
}

enum FoodSafety: String, Codable, Sendable { case ok, practitioner }
enum TrainingFood: String, Codable, Sendable, CaseIterable { case before, after, both }

struct FoodHousehold: Codable, Sendable, Equatable {
    var adults: Int
    var children: Int
    /// Portions to cook for a shared meal; the member may change it. A child starts at half a portion.
    var portions: Double

    static func usual(adults: Int, children: Int) -> FoodHousehold {
        FoodHousehold(adults: adults, children: children, portions: Double(adults) + Double(children) * 0.5)
    }
}

/// One ordinary day of the week.
struct LifeDay: Codable, Sendable, Equatable, Identifiable {
    /// 1 = Monday … 7 = Sunday.
    var weekday: Int
    var wake: String
    var sleep: String
    var meals: [LifeMeal]
    var work: LifeWork?
    var training: [LifeTraining]
    /// The small things around the rest: movement breaks, breathing, a quiet moment, writing. Nil = never said.
    var moments: [LifeMoment]? = nil

    var id: Int { weekday }

    static func standard(weekday: Int) -> LifeDay {
        LifeDay(weekday: weekday, wake: "07:00", sleep: "23:00", meals: [
            LifeMeal(slot: .breakfast, at: "08:00", place: nil), LifeMeal(slot: .lunch, at: "12:30", place: nil), LifeMeal(slot: .dinner, at: "19:30", place: nil),
        ], work: nil, training: [])
    }
}

struct LifeMeal: Codable, Sendable, Equatable, Identifiable {
    enum Slot: String, Codable, Sendable, CaseIterable { case breakfast, lunch, snack, dinner }
    enum Place: String, Codable, Sendable, CaseIterable { case home, lunchbox, canteen, restaurant }
    var slot: Slot
    var at: String
    var place: Place?
    var id: String { slot.rawValue + at }
}

struct LifeWork: Codable, Sendable, Equatable {
    enum Kind: String, Codable, Sendable, CaseIterable { case office, home, off }
    var kind: Kind
    var start: String?
    var end: String?
}

struct LifeTraining: Codable, Sendable, Equatable, Identifiable {
    enum Kind: String, Codable, Sendable, CaseIterable { case strength, endurance, intervals, match, yoga, walk }
    enum Effort: String, Codable, Sendable, CaseIterable { case easy, medium, hard }
    var kind: Kind
    var at: String
    var minutes: Int
    var effort: Effort
    /// Only inside a worked-out `FoodDay`: a workout the practice put on that date. Read, never sent back.
    var title: String? = nil
    var byPractice: Bool? = nil
    var id: String { kind.rawValue + at }

    var isPractice: Bool { byPractice == true }
    /// The practice's own name for it.
    var practiceTitle: String? {
        guard isPractice, let title = title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { return nil }
        return title
    }
    /// The same session as the member's own: what a day changed by hand keeps.
    var plain: LifeTraining { LifeTraining(kind: kind, at: at, minutes: minutes, effort: effort) }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encode(at, forKey: .at)
        try container.encode(minutes, forKey: .minutes)
        try container.encode(effort, forKey: .effort)
    }
}

/// A small moment of a day, told by the member. It never changes an amount of food. A walk stays a `LifeTraining`.
struct LifeMoment: Codable, Sendable, Equatable, Identifiable {
    enum Kind: String, Codable, Sendable, CaseIterable { case move, breath, mindful, journal }
    var kind: Kind
    var at: String
    var minutes: Int
    var id: String { kind.rawValue + at }
}

struct WorkKitchen: Codable, Sendable, Equatable {
    var fridge: Bool
    var microwave: Bool
    var canteen: Bool
    var restaurants: Bool
}

struct CookingTime: Codable, Sendable, Equatable {
    var weekdayMinutes: Int
    var weekendMinutes: Int
    /// The batch-cooking day (1 … 7), nil = none.
    var prepWeekday: Int?
    var prepMinutes: Int?
}

struct FoodBudgetGoal: Codable, Sendable, Equatable {
    /// CHF for the week, for the whole household.
    var weeklyChf: Int
}

/// `member_food_life()`: what is saved, or the defaults with what the member already answered elsewhere.
struct FoodLifeRead: Codable, Sendable, Equatable {
    var life: FoodLife
    /// False until the member saved something: the pages then say "a usual day, change it".
    var saved: Bool
    /// The parts taken from earlier answers (`sleep`, `meals`, `work`, `training`, `coffee`): shown as "from your answers".
    var fromAnswers: [String]

    /// The meal times are the member's own, not the standard week's.
    var tellsMeals: Bool { saved || fromAnswers.contains("meals") }
}

// MARK: The days the server works out (`food-day`)

struct FoodDays: Codable, Sendable, Equatable {
    let days: [FoodDay]
    /// False = the amounts do not move for this member (`reason`: rhythm_off · practitioner · no_targets · under_18).
    let amountsMove: Bool
    let reason: String?
}

struct FoodDay: Codable, Sendable, Equatable, Identifiable {
    let date: String
    let weekday: Int
    let wake: String
    let sleep: String
    let work: LifeWork?
    let training: [LifeTraining]
    /// The usual day's small moments; nil from a server that does not know them yet.
    var moments: [LifeMoment]? = nil
    let meals: [FoodDayMeal]
    /// The day's own amounts, and the member's saved ones they came from. Nil without targets.
    let target: FoodAmounts?
    let base: FoodAmounts?
    /// Lines for the day: last coffee, dinner finished by, lights low ("HH:mm").
    let limits: FoodDayLimits
    let notes: [FoodDayNote]
    let change: DayChange?

    var id: String { date }
}

struct FoodAmounts: Codable, Sendable, Equatable {
    let kcal: Int
    let proteinG: Int
    let carbsG: Int
    let fatG: Int
}

struct FoodDayMeal: Codable, Sendable, Equatable, Identifiable {
    enum Role: String, Codable, Sendable { case before, after }
    let slot: LifeMeal.Slot
    let at: String
    let place: LifeMeal.Place?
    let role: Role?
    /// The meal was moved to fit the day (its usual time).
    let movedFrom: String?
    let amounts: FoodAmounts?
    var id: String { slot.rawValue + at }
}

struct FoodDayLimits: Codable, Sendable, Equatable {
    let lastCoffee: String
    let dinnerBy: String
    let lightsLow: String
}

/// A closed list of codes; the words live in the app (`FoodDayCopy`). An unknown code is not shown.
struct FoodDayNote: Codable, Sendable, Equatable, Identifiable {
    let code: String
    /// The number the sentence needs (minutes, grams, portions), when it has one.
    let value: Double?
    let at: String?
    var id: String { code + (at ?? "") }
}

/// "Today is different": one date that leaves the usual week.
struct DayChange: Codable, Sendable, Equatable {
    enum Kind: String, Codable, Sendable, CaseIterable { case sleptBadly = "slept_badly", lateMeeting = "late_meeting", eatingOut = "eating_out", noTime = "no_time", travelling, guests, custom }
    var kind: Kind
    /// When it happens or ends, "HH:mm".
    var at: String?
    var people: Int?
    /// `custom`: the whole day as the member moved it on the dial.
    var day: LifeDay?
}

// MARK: Voice

/// `food-life-extract`: the member tells their day, Orbi fills it in and asks what is missing.
struct FoodLifeTalk: Codable, Sendable, Equatable {
    /// The life after what was just said (not saved until the member agrees).
    let life: FoodLife
    /// The parts that changed: sleep · meals · work · training · household · kitchen · cooking · budget · coffee.
    let changed: [String]
    /// The weekdays the words were about (1 … 7).
    let weekdays: [Int]
    /// The next thing to ask, from a closed list; nil = nothing missing. Same names as `changed`.
    let ask: String?
}
