import Foundation

/// How many meals and snacks a day has. My targets keeps the two numbers on the profile and the rhythm keeps the meals
/// themselves: this is what makes them one. A week knows breakfast, lunch and dinner, so a fourth meal is a snack.
struct MealCounts: Equatable, Sendable {
    static let maxMeals = MealTimes.mains.count
    static let maxSnacks = MealTimes.maxSnacks

    let meals: Int
    let snacks: Int

    init(meals: Int, snacks: Int) {
        let more = max(0, meals - Self.maxMeals)
        self.meals = min(Self.maxMeals, max(1, meals))
        self.snacks = min(Self.maxSnacks, max(0, snacks) + more)
    }

    init(_ day: LifeDay) {
        let snacks = day.meals.filter { $0.slot == .snack }.count
        self.init(meals: min(Self.maxMeals, day.meals.count - snacks), snacks: snacks)
    }

    /// What most days of the week have; the earlier day when it is a tie.
    static func usual(_ life: FoodLife) -> MealCounts {
        let days = (1...7).map { MealCounts(life.day(weekday: $0)) }
        let often = days.map { one in days.filter { $0 == one }.count }
        return days[often.firstIndex(of: often.max() ?? 0) ?? 0]
    }

    /// The numbers set in My targets; what was never set there is the week's own.
    static func wanted(meals: Int?, snacks: Int?, in life: FoodLife) -> MealCounts {
        let week = usual(life)
        return MealCounts(meals: meals ?? week.meals, snacks: snacks ?? week.snacks)
    }

    /// The week with this many meals and snacks a day. What is there keeps its time; only the number that differs from the
    /// usual day is touched, so a day set by hand stays as it is while the usual day agrees.
    func applied(to life: FoodLife) -> FoodLife {
        let now = Self.usual(life)
        var next = life
        if meals != now.meals { next = settingMeals(in: next) }
        if snacks != now.snacks { next = settingSnacks(in: next) }
        return next
    }

    private func settingMeals(in life: FoodLife) -> FoodLife {
        var next = life
        func count(_ day: LifeDay) -> Int { day.meals.filter { $0.slot != .snack }.count }
        // Breakfast is the first to go and the last to come.
        for slot in [LifeMeal.Slot.breakfast, .lunch] {
            next.editDays(Array(1...7)) { day in if count(day) > meals { day.meals.removeAll { $0.slot == slot } } }
        }
        for slot in [LifeMeal.Slot.lunch, .dinner, .breakfast] {
            let short = (1...7).filter { weekday in
                let day = next.day(weekday: weekday)
                return count(day) < meals && !day.meals.contains { $0.slot == slot }
            }
            let filled = MealTimes.puttingBack(slot, in: next)
            next.editDays(short) { day in day = filled.day(weekday: day.weekday) }
        }
        return next
    }

    private func settingSnacks(in life: FoodLife) -> FoodLife {
        var next = life
        func count(_ day: LifeDay) -> Int { day.meals.filter { $0.slot == .snack }.count }
        next.editDays(Array(1...7)) { day in
            while count(day) > snacks, let last = day.meals.lastIndex(where: { $0.slot == .snack }) { day.meals.remove(at: last) }
        }
        for _ in 0..<Self.maxSnacks {
            let short = (1...7).filter { count(next.day(weekday: $0)) < snacks }
            guard !short.isEmpty else { break }
            next = MealTimes.addingSnack(to: next, on: short)
        }
        return next
    }
}
