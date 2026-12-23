import Foundation

/// Today's food as the drawing shows it: what was logged at its real hour, then the rest of the member's own day. Pure and free of view
/// code, so it can be tested and a widget can draw it. Hours run on after midnight (00:15 of a late day is 24.25), as in `RhythmDayCurve`.
struct FoodDayPicture: Equatable, Sendable {
    enum State: Equatable, Sendable {
        case eaten, coming
        /// Planned, its hour is well over and nothing was logged: only its place on the line stays.
        case passed
    }

    struct Meal: Equatable, Sendable, Identifiable {
        /// The planned meal it stands for, so that logging it lights the same one up.
        var id: String
        var slot: LifeMeal.Slot?
        var state: State
        var hour: Double
        /// Grams; 0 while `known` is 0.
        var protein: Double = 0
        var carbs: Double = 0
        var fat: Double = 0
        /// 1 = the amounts are known. Otherwise only a small mark stands at the hour.
        var known: Double = 0
        /// 1 = eaten, 0 = still to come.
        var light: Double = 0
        /// Hours from the first bite until digestion is over, and how much of it is drawn (0 = none).
        var digestion: Double
        var digests: Double = 1
        /// How it goes down on the way, `Course.count` values from the first bite to the end.
        var course: [Double] = Course.usual
        /// Falls to 0 while a meal leaves the picture.
        var presence: Double = 1

        /// How tall it stands: about 1 for a full plate.
        var size: Double { min(1.35, (protein * 4 + carbs * 4 + fat * 9) / 640) * presence }
    }

    /// The server's estimate for one logged meal (`member_meal_digestion`): how long it is digested, and how much is left on the way.
    struct Course: Equatable, Sendable {
        static let count = 25
        /// Without an estimate: the day's circle's lengths, going down evenly.
        static let usual: [Double] = (0..<count).map { pow(1 - Double($0) / Double(count - 1), 1.25) }

        let hours: Double
        let left: [Double]

        /// `digestion` is the answer's list, one value every `stepMinutes` from the meal's hour. Nil when there is nothing to draw.
        init?(drawnMinutes: Int, stepMinutes: Int, digestion: [Double]) {
            guard drawnMinutes > 0, stepMinutes > 0, digestion.count > 1 else { return nil }
            hours = Double(drawnMinutes) / 60
            left = (0..<Self.count).map { i in
                let way: Double = Double(i) / Double(Self.count - 1)
                let place: Double = way * Double(drawnMinutes) / Double(stepMinutes)
                let from = min(digestion.count - 1, Int(place))
                let to = min(digestion.count - 1, from + 1)
                let value: Double = digestion[from] + (digestion[to] - digestion[from]) * min(1, place - Double(from))
                // About a tenth is left where the estimate stops: the last stretch runs out to nothing.
                return min(1, max(0, value)) * min(1, (1 - way) * 5)
            }
        }
    }

    /// What the page knows beside the meals and the plan; all of it may be missing.
    struct Extras: Equatable, Sendable {
        /// Supplements taken, coffees, drinks, energy.
        var marks: [Mark] = []
        /// The estimates of today's logged meals, by the log's id.
        var courses: [String: Course] = [:]
    }

    struct Band: Equatable, Sendable {
        let from: Double
        let to: Double
        /// A walk stands lower than a training, as on the day's circle.
        let light: Bool
    }

    /// Something else of the member's day at its hour: it never changes the food.
    struct Mark: Equatable, Sendable, Identifiable {
        enum Kind: String, Sendable, CaseIterable { case supplement, coffee, drink, energy }
        let kind: Kind
        let hour: Double
        /// Said by VoiceOver: "Magnesium", "Coffee", "Low energy".
        let label: String
        var id: String { kind.rawValue + "-" + String(hour) + "-" + label }
    }

    var meals: [Meal]
    var training: [Band]
    var marks: [Mark]
    var now: Double
    /// The hours at the two ends of the line.
    var first: Double
    var last: Double

    /// `minute` = now, in minutes after midnight. Without a `plan` only what was logged stands on the line.
    init(logged: [MealLog], plan: Plan?, extras: Extras = Extras(), minute: Int, calendar: Calendar = .current) {
        let now: Double = Double(minute) / 60
        var ahead: [Meal] = plan?.pictured ?? []
        var eaten: [Meal] = []
        for log in logged.sorted(by: { $0.loggedAt < $1.loggedAt }) {
            var meal = Meal(log, calendar: calendar)
            if let index = Self.stoodFor(meal, in: ahead) {
                let planned = ahead.remove(at: index)
                meal.id = planned.id
                if meal.slot == nil {
                    meal.slot = planned.slot
                    meal.digestion = planned.digestion
                }
            }
            if let course = extras.courses[log.id] {
                meal.digestion = course.hours
                meal.course = course.left
            }
            eaten.append(meal)
        }
        for i in ahead.indices where ahead[i].hour < now - Self.grace { ahead[i].pass() }
        let all: [Meal] = (eaten + ahead).sorted { $0.hour < $1.hour }
        let bands: [Band] = plan?.training ?? []
        let hours: [Double] = all.map(\.hour)
        let marks: [Mark] = extras.marks.sorted { $0.hour < $1.hour }
        let marked: [Double] = marks.map(\.hour)
        let earliest: Double = min((hours.min() ?? 7) - 1, (marked.min() ?? 7) - 0.5)
        let latest: Double = max((hours.max() ?? 0) + 2.5, (marked.max() ?? 0) + 0.5)
        self.now = now
        self.meals = all
        self.training = bands
        self.marks = marks
        self.first = max(0, min(6, earliest, now - 0.5))
        // A heavy dinner is seen to its end, also after midnight.
        let through: Double = eaten.map { $0.hour + $0.digestion * $0.digests }.max() ?? 0
        self.last = max(23, latest, through, bands.map(\.to).max() ?? 0, now + 0.25)
    }

    /// Not logged yet, but it may just be on the table.
    static let grace = 1.5

    /// The planned meal a logged one stands for: the same kind of meal around that time, or for a log without a kind the nearest one.
    private static func stoodFor(_ meal: Meal, in ahead: [Meal]) -> Int? {
        let reach: Double = meal.slot == nil ? 1.5 : (meal.slot == .snack ? 2.5 : 5)
        let near = ahead.indices.filter { i in
            (meal.slot == nil || ahead[i].slot == meal.slot) && abs(ahead[i].hour - meal.hour) <= reach
        }
        return near.min { abs(ahead[$0].hour - meal.hour) < abs(ahead[$1].hour - meal.hour) }
    }

    var hasAmounts: Bool { meals.contains { $0.known > 0 } }

    /// Where an hour stands, 0 to 1.
    func share(_ hour: Double) -> Double { (hour - first) / max(1, last - first) }

    /// How strongly what is still to come is drawn: it fades from now to the end of the day, open rather than told. 1 up to now.
    func fades(_ hour: Double) -> Double {
        guard hour > now, last > now else { return 1 }
        let rest: Double = 1 - min(1, (hour - now) / (last - now))
        return 0.07 + 0.6 * pow(rest, 1.6)
    }

    /// The same length as on the day's circle.
    static func digestion(_ slot: LifeMeal.Slot?) -> Double {
        let minutes: Int = slot == .snack ? DialMath.snackMinutes + DialMath.snackDigestion : DialMath.mealMinutes + DialMath.mealDigestion
        return Double(minutes) / 60
    }
}

extension FoodDayPicture.Meal {
    fileprivate init(_ log: MealLog, calendar: Calendar) {
        let slot: LifeMeal.Slot? = switch log.mealType {
        case .breakfast: .breakfast
        case .lunch: .lunch
        case .snack: .snack
        case .dinner: .dinner
        case .other, nil: nil
        }
        let clock = calendar.dateComponents([.hour, .minute], from: log.loggedAt)
        let hour: Double = Double(clock.hour ?? 0) + Double(clock.minute ?? 0) / 60
        self.init(id: log.id, slot: slot, state: .eaten, hour: hour, light: 1, digestion: FoodDayPicture.digestion(slot))
        // Still being read, or never understood: nothing is guessed.
        if let protein = log.totalProteinG, let carbs = log.totalCarbsG, let fat = log.totalFatG { take(protein, carbs, fat) }
    }

    fileprivate init(slot: LifeMeal.Slot, number: Int, hour: Double, amounts: FoodAmounts?) {
        self.init(id: slot.rawValue + "-" + String(number), slot: slot, state: .coming, hour: hour, digestion: FoodDayPicture.digestion(slot))
        if let amounts { take(Double(amounts.proteinG), Double(amounts.carbsG), Double(amounts.fatG)) }
    }

    private mutating func take(_ protein: Double, _ carbs: Double, _ fat: Double) {
        // A black coffee has nothing to draw: its mark stays, without a digestion.
        guard protein * 4 + carbs * 4 + fat * 9 >= 10 else {
            digests = 0
            return
        }
        self.protein = max(0, protein)
        self.carbs = max(0, carbs)
        self.fat = max(0, fat)
        known = 1
    }

    fileprivate mutating func pass() {
        state = .passed
        protein = 0
        carbs = 0
        fat = 0
        known = 0
        digests = 0
    }
}

// MARK: The member's own day

extension FoodDayPicture {
    /// The hours the member told us, with the day's amounts when the server gives them.
    struct Plan: Equatable, Sendable {
        fileprivate let pictured: [Meal]
        fileprivate let training: [Band]

        init(_ day: FoodDay) {
            self.init(wake: day.wake, meals: day.meals.map { ($0.slot, $0.at, $0.amounts) }, training: day.training)
        }

        init(_ day: LifeDay) {
            self.init(wake: day.wake, meals: day.meals.map { ($0.slot, $0.at, nil) }, training: day.training)
        }

        /// Nil until the meal times are the member's own: a standard day is never shown as theirs.
        init?(read: FoodLifeRead?, day: FoodDay?, weekday: Int) {
            guard let read, read.tellsMeals else { return nil }
            if let day { self.init(day) } else { self.init(read.life.day(weekday: weekday)) }
        }

        private init(wake: String, meals: [(slot: LifeMeal.Slot, at: String, amounts: FoodAmounts?)], training: [LifeTraining]) {
            let up: Double = RhythmClock.hour(wake) ?? 0
            func along(_ at: String) -> Double? { RhythmClock.hour(at).map { $0 < up ? $0 + 24 : $0 } }
            var count: [LifeMeal.Slot: Int] = [:]
            var pictured: [Meal] = []
            for meal in meals {
                guard let hour = along(meal.at) else { continue }
                let number: Int = count[meal.slot, default: 0]
                count[meal.slot] = number + 1
                pictured.append(Meal(slot: meal.slot, number: number, hour: hour, amounts: meal.amounts))
            }
            self.pictured = pictured
            self.training = training.compactMap { session in
                guard let start = along(session.at) else { return nil }
                return Band(from: start, to: start + Double(max(5, session.minutes)) / 60, light: session.kind == .walk)
            }
        }
    }
}

// MARK: From one picture to the next

extension FoodDayPicture {
    /// On the way from `old` to `self`: the same meal glides, a new one rises, one that is gone sinks.
    func from(_ old: FoodDayPicture, share: Double) -> FoodDayPicture {
        guard share < 1 else { return self }
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * share }
        var result = self
        result.now = mix(old.now, now)
        result.first = mix(old.first, first)
        result.last = mix(old.last, last)
        result.meals = meals.map { goal in
            var start = goal
            if let same = old.meals.first(where: { $0.id == goal.id }) { start = same } else { start.presence = 0 }
            var meal = goal
            meal.hour = mix(start.hour, goal.hour)
            meal.protein = mix(start.protein, goal.protein)
            meal.carbs = mix(start.carbs, goal.carbs)
            meal.fat = mix(start.fat, goal.fat)
            meal.known = mix(start.known, goal.known)
            meal.light = mix(start.light, goal.light)
            meal.digestion = mix(start.digestion, goal.digestion)
            meal.digests = mix(start.digests, goal.digests)
            meal.course = zip(start.course, goal.course).map { mix($0, $1) }
            meal.presence = mix(start.presence, goal.presence)
            return meal
        }
        let kept = Set(meals.map(\.id))
        for gone in old.meals where !kept.contains(gone.id) && gone.presence > 0.01 {
            var meal = gone
            meal.presence = mix(gone.presence, 0)
            result.meals.append(meal)
        }
        return result
    }
}

// MARK: The hours under the line

extension FoodDayPicture {
    struct HourLabel: Equatable, Sendable, Identifiable {
        let id: String
        let text: String
        /// Its middle, in points.
        let x: Double
        let state: State
    }

    /// The meals' hours under the line. Where two would touch, one stays: what was eaten first, then the main meals.
    func labels(width: Double, inset: Double, label: Double) -> [HourLabel] {
        guard width > label + 8 else { return [] }
        func rank(_ meal: Meal) -> Int {
            let base: Int = switch meal.state {
            case .eaten: 0
            case .coming: 2
            case .passed: 4
            }
            return base + (meal.slot == .snack ? 1 : 0)
        }
        let order = meals.sorted { rank($0) == rank($1) ? $0.hour < $1.hour : rank($0) < rank($1) }
        var kept: [HourLabel] = []
        for meal in order {
            // Under the middle of the meal's rise rather than its first minute.
            let place: Double = inset + share(meal.hour + 0.3) * (width - inset * 2)
            let x: Double = min(width - label / 2 - 4, max(label / 2 + 4, place))
            guard kept.allSatisfy({ abs($0.x - x) >= label + 6 }) else { continue }
            kept.append(HourLabel(id: meal.id, text: DialClock.text(Int((meal.hour * 60).rounded())), x: x, state: meal.state))
        }
        return kept.sorted { $0.x < $1.x }
    }
}
