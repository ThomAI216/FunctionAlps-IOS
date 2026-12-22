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
            day.placeSnacks(parts, stored: self.day(weekday: weekday), draft: other)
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

    /// The questions of the rhythm are done: the amounts follow the training. A member who wanted their practitioner to look
    /// first keeps that answer.
    mutating func finishRhythm() {
        guard safety == nil else { return }
        safety = .ok
        followRhythm = true
    }

    /// "My practitioner looks at my changes first": on, the amounts stay where they are; off, they follow the training again.
    mutating func practitionerFirst(_ on: Bool) {
        safety = on ? .practitioner : .ok
        followRhythm = !on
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

    /// The place of the same meal here: the first snack's for the first snack of `meals`, and so on.
    func place(like index: Int, of meals: [LifeMeal]) -> LifeMeal.Place? {
        let slot = meals[index].slot
        let nth = meals[..<index].filter { $0.slot == slot }.count
        let same = self.meals.filter { $0.slot == slot }
        return same.indices.contains(nth) ? same[nth].place : nil
    }

    /// A day may have several snacks, each eaten somewhere else.
    fileprivate mutating func placeSnacks(_ parts: Set<LifePart>, stored: LifeDay, draft: LifeDay) {
        guard parts.contains(.meals) || parts.contains(.places) else { return }
        let list = meals
        meals = list.enumerated().map { i, meal in
            guard meal.slot == .snack else { return meal }
            let chosen = draft.place(like: i, of: list)
            return meal.placed(parts.contains(.places) ? chosen : stored.place(like: i, of: list) ?? chosen)
        }
    }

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

    /// One more session on a day: the evening, else the morning, else after the others.
    static func another(on day: LifeDay) -> LifeDay {
        guard day.training.count < LifeDayEdit.maxTraining else { return day }
        var day = day, one = usual(on: day.weekday).training
        let taken = day.training.compactMap { session in RhythmClock.minutes(session.at).map { ($0 - 60)..<($0 + session.minutes + 60) } }
        let hours = [18 * 60, 7 * 60, 12 * 60, 15 * 60, 20 * 60]
        one.at = RhythmClock.text(hours.first { hour in !taken.contains { $0.contains(hour) } } ?? 18 * 60)
        day.training.append(one)
        return day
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
