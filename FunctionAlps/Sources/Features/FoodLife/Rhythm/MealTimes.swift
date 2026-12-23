import Foundation

/// When the member eats, edited for the whole week at once: a step moves the meal on every day by the same amount, so a
/// day set by hand on the dial keeps its difference. New meals go to the end of a day's list, never sorted in: the last
/// snack of the list is the last one added.
enum MealTimes {
    /// One line of the page: breakfast, lunch or dinner, or the how-manieth snack of the day by the clock.
    enum Row: Hashable, Sendable {
        case meal(LifeMeal.Slot)
        case snack(Int)
    }

    static let mains: [LifeMeal.Slot] = [.breakfast, .lunch, .dinner]
    static let earliest = 4 * 60
    static let latest = 23 * 60 + 45
    /// Two meals never come closer than this.
    static let gap = 45
    static let maxSnacks = LifeDayEdit.maxSnacks

    static func usual(_ slot: LifeMeal.Slot) -> String {
        switch slot {
        case .breakfast: "08:00"
        case .lunch: "12:30"
        case .snack: "16:30"
        case .dinner: "19:30"
        }
    }

    // MARK: What the week holds

    /// Breakfast, lunch and dinner, skipped ones too, and every snack, in the order of the day.
    static func rows(in life: FoodLife) -> [Row] {
        let axis = LifeAxis(snackDay(life))
        let all: [Row] = mains.map(Row.meal) + snackDay(life).meals.filter { $0.slot == .snack }.indices.map(Row.snack)
        let timed: [(row: Row, at: Int, place: Int)] = all.enumerated().map { place, row in
            let at = time(row, in: life) ?? usual(slot(row))
            return (row, axis.minute(at) ?? 0, place)
        }
        return timed.sorted { $0.at == $1.at ? $0.place < $1.place : $0.at < $1.at }.map(\.row)
    }

    static func slot(_ row: Row) -> LifeMeal.Slot {
        if case .meal(let slot) = row { return slot }
        return .snack
    }

    /// No day of the week has this meal.
    static func skips(_ slot: LifeMeal.Slot, in life: FoodLife) -> Bool {
        !life.days.contains { day in day.meals.contains { $0.slot == slot } }
    }

    static func snackCount(_ life: FoodLife) -> Int { snackDay(life).meals.filter { $0.slot == .snack }.count }

    /// The time a row shows: Monday's, or the first day's that has it.
    static func time(_ row: Row, in life: FoodLife) -> String? {
        switch row {
        case .meal(let slot):
            for weekday in 1...7 {
                if let meal = life.day(weekday: weekday).meals.first(where: { $0.slot == slot }) { return meal.at }
            }
            return nil
        case .snack:
            let day = snackDay(life)
            return index(of: row, on: day, in: life).map { day.meals[$0].at }
        }
    }

    /// The first day with the most snacks: the one the snack rows are read from.
    private static func snackDay(_ life: FoodLife) -> LifeDay {
        let days = (1...7).map(life.day(weekday:))
        let counts = days.map { day in day.meals.filter { $0.slot == .snack }.count }
        let most = counts.max() ?? 0
        return days[counts.firstIndex(of: most) ?? 0]
    }

    /// Where a row stands in a day's own list. A day with fewer snacks than the row's day has the ones nearest in time.
    static func index(of row: Row, on day: LifeDay, in life: FoodLife) -> Int? {
        switch row {
        case .meal(let slot): return day.meals.firstIndex { $0.slot == slot }
        case .snack(let n):
            let own = snacks(day), all = snacks(snackDay(life))
            guard all.indices.contains(n), !own.isEmpty else { return nil }
            let taken = nearest(own.map(\.at), among: all.map(\.at))
            return taken.firstIndex(of: n).map { own[$0].index }
        }
    }

    private static func snacks(_ day: LifeDay) -> [(index: Int, at: Int)] {
        let axis = LifeAxis(day)
        let list: [(index: Int, at: Int)] = day.meals.indices.filter { day.meals[$0].slot == .snack }.map { ($0, axis.minute(day.meals[$0].at) ?? 0) }
        return list.sorted { $0.at == $1.at ? $0.index < $1.index : $0.at < $1.at }
    }

    /// Which places of `all` the times take, in order, with the least distance in total.
    private static func nearest(_ own: [Int], among all: [Int]) -> [Int] {
        guard own.count < all.count else { return Array(own.indices) }
        var best: [Int] = [], least = Int.max
        for mask in 0..<(1 << all.count) where mask.nonzeroBitCount == own.count {
            let places = all.indices.filter { mask & (1 << $0) != 0 }
            let away = zip(own, places).reduce(0) { $0 + abs($1.0 - all[$1.1]) }
            if away < least { least = away; best = places }
        }
        return best
    }

    // MARK: Moving

    static func canMove(_ row: Row, by delta: Int, in life: FoodLife) -> Bool {
        let days = (1...7).map(life.day(weekday:)).compactMap { day in index(of: row, on: day, in: life).map { (day, $0) } }
        return !days.isEmpty && days.allSatisfy { canMove($0.1, by: delta, on: $0.0) }
    }

    private static func canMove(_ index: Int, by delta: Int, on day: LifeDay) -> Bool {
        guard let now = RhythmClock.minutes(day.meals[index].at) else { return false }
        let next = now + delta
        guard (earliest...latest).contains(next) else { return false }
        for (place, other) in day.meals.enumerated() where place != index {
            guard let at = RhythmClock.minutes(other.at) else { continue }
            let before = abs(at - now), after = abs(at - next)
            // Closer than the gap is refused, unless the step moves them apart; never past each other.
            if after < gap, after <= before { return false }
            if (at - now) * (at - next) < 0 { return false }
        }
        return true
    }

    static func moving(_ row: Row, by delta: Int, in life: FoodLife) -> FoodLife {
        guard canMove(row, by: delta, in: life) else { return life }
        var next = life
        next.editDays(Array(1...7)) { day in
            guard let i = index(of: row, on: day, in: life) else { return }
            day.meals[i].at = RhythmClock.shift(day.meals[i].at, by: delta)
        }
        return next
    }

    // MARK: Leaving out and putting back

    /// One of breakfast, lunch and dinner always stays.
    static func canSkip(_ slot: LifeMeal.Slot, in life: FoodLife) -> Bool {
        mains.contains { $0 != slot && !skips($0, in: life) }
    }

    static func skipping(_ slot: LifeMeal.Slot, in life: FoodLife) -> FoodLife {
        guard mains.contains(slot), canSkip(slot, in: life) else { return life }
        var next = life
        next.editDays(Array(1...7)) { day in
            let left = day.meals.filter { $0.slot != slot }
            if !left.isEmpty { day.meals = left }
        }
        return next
    }

    /// The meal again on every day without it, at its usual hour or as near to it as the other meals leave room.
    static func puttingBack(_ slot: LifeMeal.Slot, in life: FoodLife) -> FoodLife {
        let later = laterAtWeekend(life)
        var next = life
        next.editDays(Array(1...7)) { day in
            guard !day.meals.contains(where: { $0.slot == slot }) else { return }
            let hour = later && day.weekday > 5 ? RhythmClock.shift(usual(slot), by: 60) : usual(slot)
            day.meals.append(LifeMeal(slot: slot, at: free(near: hour, on: day) ?? hour, place: nil))
        }
        return next
    }

    static func removingSnack(_ n: Int, in life: FoodLife) -> FoodLife {
        var next = life
        next.editDays(Array(1...7)) { day in
            guard let i = index(of: .snack(n), on: day, in: life), day.meals.count > 1 else { return }
            day.meals.remove(at: i)
        }
        return next
    }

    /// One more snack on these days, at one hour for all of them where it fits.
    static func addingSnack(to life: FoodLife, on weekdays: [Int] = Array(1...7)) -> FoodLife {
        let days = weekdays.map(life.day(weekday:)).filter(hasRoomForSnack)
        guard var shown = days.first(where: { day in days.allSatisfy { snacks($0).count <= snacks(day).count } }) else { return life }
        // One day's training must not move the snack of the whole week: around a session the server moves it.
        shown.training = []
        guard let hour = snackTime(on: shown) else { return life }
        let later = laterAtWeekend(life) && shown.weekday <= 5
        var next = life
        next.editDays(days.map(\.weekday)) { day in
            let wanted = later && day.weekday > 5 ? RhythmClock.shift(hour, by: 60) : hour
            guard let at = isFree(wanted, on: day) ? wanted : snackTime(on: day) else { return }
            day.meals.append(LifeMeal(slot: .snack, at: at, place: nil))
        }
        return next
    }

    private static func hasRoomForSnack(_ day: LifeDay) -> Bool { snacks(day).count < maxSnacks && day.meals.count < 8 }

    // MARK: Free hours

    /// A good hour for one more snack: the afternoon, the morning, then the middle of the longest wait. Nil when the day is full.
    static func snackTime(on day: LifeDay) -> String? {
        guard hasRoomForSnack(day) else { return nil }
        let axis = LifeAxis(day)
        for hour in [usual(.snack), "10:30"] where isFree(hour, on: day, gap: 75) { return hour }
        let eaten = day.meals.compactMap { axis.minute($0.at) }
        let first = eaten.min() ?? axis.wake, last = eaten.max() ?? axis.bed
        let hours = Array(stride(from: up15(axis.wake + 30), through: axis.bed - 60, by: 15))
        // Between two meals first, then at the ends of the day.
        for (list, room) in [(hours.filter { $0 > first && $0 < last }, 60), (hours, gap)] {
            let open = list.filter { isFree(RhythmClock.text($0), on: day, gap: room) }
            let waits = open.map { hour in eaten.map { abs($0 - hour) }.min() ?? 0 }
            if let longest = waits.max(), let i = waits.firstIndex(of: longest) { return RhythmClock.text(open[i]) }
        }
        return nil
    }

    private static func up15(_ minute: Int) -> Int { (minute + 14) / 15 * 15 }

    /// The hour nearest to `hour` that keeps its distance from the day's other meals.
    private static func free(near hour: String, on day: LifeDay) -> String? {
        for away in stride(from: 0, through: 180, by: 15) {
            for delta in away == 0 ? [0] : [-away, away] {
                let at = RhythmClock.shift(hour, by: delta)
                if isFree(at, on: day, sessions: false) { return at }
            }
        }
        return nil
    }

    /// Awake, away from every meal, and in no session.
    private static func isFree(_ hour: String, on day: LifeDay, gap: Int = gap, sessions: Bool = true) -> Bool {
        let axis = LifeAxis(day)
        guard let at = axis.minute(hour), at >= axis.wake, at <= axis.bed - 60 else { return false }
        guard day.meals.allSatisfy({ meal in axis.minute(meal.at).map { abs($0 - at) >= gap } ?? true }) else { return false }
        return !sessions || !day.training.contains { session in
            guard let start = axis.minute(session.at) else { return false }
            return at > start - 15 && at < start + session.minutes + 15
        }
    }

    // MARK: The weekend

    /// The first meal of Saturday comes later than Monday's.
    static func laterAtWeekend(_ life: FoodLife) -> Bool {
        guard let week = life.day(weekday: 1).meals.map(\.at).min(), let weekend = life.day(weekday: 6).meals.map(\.at).min() else { return false }
        return weekend > week
    }

    /// Saturday and Sunday take Monday's meals, an hour later or at the same time.
    static func settingWeekend(later: Bool, in life: FoodLife) -> FoodLife {
        var next = life
        let monday = life.day(weekday: 1).meals
        next.editDays([6, 7]) { day in
            let own = day
            day.meals = monday.enumerated().map { i, meal in
                LifeMeal(slot: meal.slot, at: later ? RhythmClock.shift(meal.at, by: 60) : meal.at, place: own.place(like: i, of: monday))
            }
        }
        return next
    }
}

/// A day on one line of minutes: a time before waking that still fits before bed belongs after midnight.
struct LifeAxis: Equatable, Sendable {
    let wake: Int
    let bed: Int

    init(_ day: LifeDay) {
        wake = RhythmClock.minutes(day.wake) ?? 7 * 60
        let sleep = RhythmClock.minutes(day.sleep) ?? 23 * 60
        bed = sleep <= wake ? sleep + RhythmClock.day : sleep
    }

    func minute(_ at: String) -> Int? {
        RhythmClock.minutes(at).map { $0 < wake && $0 + RhythmClock.day <= bed ? $0 + RhythmClock.day : $0 }
    }
}
