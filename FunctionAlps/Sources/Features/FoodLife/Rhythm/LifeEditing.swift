import Foundation

// The edits behind the life pages, as plain values. A page changes its own parts only: what another page or the voice
// saved in the meantime stays. Amounts and limits are never worked out here, only by the server (`food-day`).

/// The parts of the week a page owns.
enum LifePart: Sendable, Hashable, CaseIterable { case sleep, coffee, meals, places, work, kitchen, training, household, cooking, rhythm, moments }

extension FoodLife {
    /// This life with `parts` taken from `draft`.
    func taking(_ parts: Set<LifePart>, from draft: FoodLife) -> FoodLife {
        var next = self
        next.days = (1...7).map { weekday in
            var day = self.day(weekday: weekday)
            let other = draft.day(weekday: weekday)
            if parts.contains(.sleep) { day.wake = other.wake; day.sleep = other.sleep }
            if parts.contains(.work) { day.work = other.work }
            if parts.contains(.training) { day.training = other.training }
            if parts.contains(.moments) { day.moments = other.moments }
            if parts.contains(.meals) { day.meals = other.meals.map { $0.placed(day.place(of: $0.slot) ?? $0.place) } }
            if parts.contains(.places) { day.meals = day.meals.map { $0.placed(other.place(of: $0.slot)) } }
            return day
        }
        if parts.contains(.coffee) { next.lastCoffee = draft.lastCoffee }
        if parts.contains(.kitchen) { next.kitchen = draft.kitchen }
        if parts.contains(.household) { next.household = draft.household }
        if parts.contains(.cooking) { next.cooking = Self.cooking(cooking, minutesFrom: draft.cooking) }
        if parts.contains(.rhythm) {
            next.trainingFood = draft.trainingFood
            next.followRhythm = draft.followRhythm
            next.safety = draft.safety
        }
        return next
    }

    /// The household page sets the minutes; the batch-cooking day belongs to the cooking hour's page.
    private static func cooking(_ own: CookingTime?, minutesFrom draft: CookingTime?) -> CookingTime? {
        guard let draft else { return own }
        guard var own else { return draft }
        own.weekdayMinutes = draft.weekdayMinutes
        own.weekendMinutes = draft.weekendMinutes
        return own
    }

    mutating func editDays(_ weekdays: [Int], _ change: (inout LifeDay) -> Void) {
        days = (1...7).map { weekday in
            var day = self.day(weekday: weekday)
            if weekdays.contains(weekday) { change(&day) }
            return day
        }
    }
}

extension LifeDay {
    func place(of slot: LifeMeal.Slot) -> LifeMeal.Place? { meals.first { $0.slot == slot }?.place }

    var works: Bool { work.map { $0.kind != .off } ?? false }
}

extension LifeMeal {
    func placed(_ place: Place?) -> LifeMeal { LifeMeal(slot: slot, at: at, place: place) }
}

/// Work days and free days sleep differently: the sleep page edits them as two groups.
struct LifeDayGroups: Equatable, Sendable {
    let work: [Int]
    let free: [Int]
    /// False when the member said nothing about work: the groups are then the week and the weekend.
    let known: Bool

    init(_ life: FoodLife) {
        let working = (1...7).filter { life.day(weekday: $0).works }
        known = !working.isEmpty
        work = known ? working : Array(1...5)
        let busy = work
        free = (1...7).filter { !busy.contains($0) }
    }
}

/// Where lunch happens on a day, from where the member works and what is there. A first answer the member can change.
enum LunchPlan {
    static let nothing = WorkKitchen(fridge: false, microwave: false, canteen: false, restaurants: false)

    /// `index`: the how-manieth office day of the week. With a fridge and a canteen the lunchboxes cover the first two days.
    static func place(_ kitchen: WorkKitchen, officeDay index: Int, of officeDays: Int) -> LifeMeal.Place {
        if kitchen.fridge { return kitchen.canteen && officeDays > 2 && index >= 2 ? .canteen : .lunchbox }
        if kitchen.canteen { return .canteen }
        if kitchen.restaurants { return .restaurant }
        return .lunchbox
    }

    static func officeDays(_ life: FoodLife) -> [Int] { (1...7).filter { life.day(weekday: $0).work?.kind == .office } }

    /// Fresh places for `weekdays` (all working days when nil): the days the member just changed, not the ones they chose.
    static func placing(_ life: FoodLife, weekdays: [Int]? = nil) -> FoodLife {
        var next = life
        let office = officeDays(life)
        let kitchen = life.kitchen ?? nothing
        next.editDays(weekdays ?? office) { day in
            let place: LifeMeal.Place
            if let index = office.firstIndex(of: day.weekday) {
                place = self.place(kitchen, officeDay: index, of: office.count)
            } else {
                place = .home
            }
            day.meals = day.meals.map { $0.slot == .lunch ? $0.placed(place) : $0 }
        }
        return next
    }
}

/// One training of the week with a stable identity, so a card stays itself while its day and time move.
struct LifeSession: Identifiable, Sendable, Equatable {
    let id: UUID
    var weekday: Int
    var training: LifeTraining

    static func list(_ life: FoodLife) -> [LifeSession] {
        (1...7).flatMap { weekday in
            life.day(weekday: weekday).training.map { LifeSession(id: UUID(), weekday: weekday, training: $0) }
        }
    }

    static func usual(on weekday: Int) -> LifeSession {
        LifeSession(id: UUID(), weekday: weekday, training: LifeTraining(kind: .strength, at: "18:00", minutes: 45, effort: .medium))
    }

    static func sorted(_ sessions: [LifeSession]) -> [LifeSession] {
        sessions.sorted { ($0.weekday, $0.training.at) < ($1.weekday, $1.training.at) }
    }

    static func placing(_ sessions: [LifeSession], in life: FoodLife) -> FoodLife {
        var next = life
        next.editDays(Array(1...7)) { day in
            day.training = sorted(sessions.filter { $0.weekday == day.weekday }).map(\.training)
        }
        return next
    }
}

/// When the member eats, edited for the whole week at once: a step moves the meal on every day by the same amount, so a
/// day set by hand on the dial keeps its difference.
enum MealTimes {
    static let earliest = 4 * 60
    static let latest = 23 * 60 + 45
    /// Two meals never come closer than this.
    static let gap = 45

    /// The time a weekday shows for this meal; the first day that has it when Monday to Friday do not.
    static func time(_ slot: LifeMeal.Slot, in life: FoodLife) -> String? {
        for weekday in 1...7 {
            if let meal = life.day(weekday: weekday).meals.first(where: { $0.slot == slot }) { return meal.at }
        }
        return nil
    }

    static func canMove(_ slot: LifeMeal.Slot, by delta: Int, in life: FoodLife) -> Bool {
        let days = life.days.filter { day in day.meals.contains { $0.slot == slot } }
        return !days.isEmpty && days.allSatisfy { canMove(slot, by: delta, on: $0) }
    }

    private static func canMove(_ slot: LifeMeal.Slot, by delta: Int, on day: LifeDay) -> Bool {
        guard let meal = day.meals.first(where: { $0.slot == slot }), let now = RhythmClock.minutes(meal.at) else { return false }
        let next = now + delta
        guard (earliest...latest).contains(next) else { return false }
        for other in day.meals where other.slot != slot {
            guard let at = RhythmClock.minutes(other.at) else { continue }
            let before = abs(at - now), after = abs(at - next)
            // Closer than the gap is refused, unless the step moves them apart; never past each other.
            if after < gap, after <= before { return false }
            if (at - now) * (at - next) < 0 { return false }
        }
        return true
    }

    static func moving(_ slot: LifeMeal.Slot, by delta: Int, in life: FoodLife) -> FoodLife {
        guard canMove(slot, by: delta, in: life) else { return life }
        var next = life
        next.editDays(Array(1...7)) { day in
            day.meals = day.meals.map { $0.slot == slot ? LifeMeal(slot: slot, at: RhythmClock.shift($0.at, by: delta), place: $0.place) : $0 }
        }
        return next
    }

    static func slots(in life: FoodLife) -> [LifeMeal.Slot] {
        LifeMeal.Slot.allCases.filter { slot in life.days.contains { day in day.meals.contains { $0.slot == slot } } }
    }

    /// Adds the meal to every day at its usual hour, or takes it off every day. The last meal stays.
    static func toggling(_ slot: LifeMeal.Slot, in life: FoodLife) -> FoodLife {
        var next = life
        if slots(in: life).contains(slot) {
            guard slots(in: life).count > 1 else { return life }
            next.editDays(Array(1...7)) { day in
                let left = day.meals.filter { $0.slot != slot }
                if !left.isEmpty { day.meals = left }
            }
        } else {
            let later = laterAtWeekend(life)
            next.editDays(Array(1...7)) { day in
                let at = later && day.weekday > 5 ? RhythmClock.shift(usual(slot), by: 60) : usual(slot)
                day.meals = (day.meals + [LifeMeal(slot: slot, at: at, place: nil)]).sorted { $0.at < $1.at }
            }
        }
        return next
    }

    static func usual(_ slot: LifeMeal.Slot) -> String {
        switch slot {
        case .breakfast: "08:00"
        case .lunch: "12:30"
        case .snack: "16:30"
        case .dinner: "19:30"
        }
    }

    /// The first meal of Saturday comes later than Monday's.
    static func laterAtWeekend(_ life: FoodLife) -> Bool {
        guard let week = life.day(weekday: 1).meals.map(\.at).min(), let weekend = life.day(weekday: 6).meals.map(\.at).min() else { return false }
        return weekend > week
    }

    /// Saturday and Sunday take Monday's times, an hour later or the same.
    static func settingWeekend(later: Bool, in life: FoodLife) -> FoodLife {
        var next = life
        let monday = life.day(weekday: 1).meals
        next.editDays([6, 7]) { day in
            let places = day
            day.meals = monday.map { meal in
                LifeMeal(slot: meal.slot, at: later ? RhythmClock.shift(meal.at, by: 60) : meal.at, place: places.place(of: meal.slot))
            }
        }
        return next
    }
}

/// What the result page may say about the server's week.
enum RhythmWeekMath {
    /// The days add up to the member's own week again (1 % for rounding). Nil without amounts for every day.
    static func addsUp(_ days: [FoodDay]) -> Bool? {
        let targets = days.compactMap { $0.target?.kcal }, bases = days.compactMap { $0.base?.kcal }
        guard !days.isEmpty, targets.count == days.count, bases.count == days.count else { return nil }
        let own = bases.reduce(0, +)
        guard own > 0 else { return nil }
        return abs(targets.reduce(0, +) - own) * 100 <= own
    }

    /// The day's carbs differ from the member's saved amount.
    static func differs(_ day: FoodDay) -> Bool {
        guard let target = day.target, let base = day.base else { return false }
        return target.carbsG != base.carbsG || target.kcal != base.kcal
    }
}
