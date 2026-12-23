import Foundation

/// The moment Home is laid out for (approved mockup, 2026-12-22). The clock gives three; an open workout adds the fourth.
enum HomeMoment: String, Sendable, CaseIterable {
    case morning, midday, training, evening
}

/// One block of Home's sheet.
enum HomeBlock: String, Sendable, CaseIterable, Identifiable {
    case day, workout, fuel, signals
    var id: String { rawValue }
}

/// A block in its place. `hint` is a short line above it: nothing writes one today; it is where the member's objectives and care
/// plan will say why a card leads. Order and size are data, so that personalisation changes this list, never the screen.
struct HomeCard: Sendable, Equatable, Identifiable {
    enum Size: String, Sendable { case regular, compact }
    let block: HomeBlock
    var size: Size = .regular
    var hint: String? = nil
    var id: String { block.rawValue }
}

/// Which cards Home shows, in which order. Pure: the clock and today's workout in, a list out.
enum HomeLayout {
    /// A workout with a time comes up this long before it starts.
    static let workoutLeadMinutes = 60
    static let middayHour = DayMoment.middayStart
    static let eveningHour = DayMoment.eveningStart

    static func minutes(of clock: String?) -> Int? {
        guard let clock else { return nil }
        let parts = clock.split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else { return nil }
        return parts[0] * 60 + parts[1]
    }

    /// Today's open workout is on Home from an hour before its time until it is done; without a time, from midday.
    static func showsWorkout(startTime: String?, minuteOfDay: Int) -> Bool {
        guard let start = minutes(of: startTime) else { return minuteOfDay >= middayHour * 60 }
        return minuteOfDay >= start - workoutLeadMinutes
    }

    static func moment(hour: Int, workout: Bool) -> HomeMoment {
        if hour >= eveningHour { return .evening }
        if workout { return .training }
        return hour < middayHour ? .morning : .midday
    }

    /// The large card under Orbi (owner, 2026-12-23): the workout from an hour before it until it should be over, the meal around its
    /// time, otherwise the day. `meal` and `workoutStart` are minutes after midnight, nil when there is nothing to lead with.
    static func lead(meal: Int?, workoutStart: Int?, workoutMinutes: Int?, minuteOfDay: Int) -> HomeBlock {
        if let start = workoutStart {
            let end = start + max(30, workoutMinutes ?? 45) + 30
            if (start - workoutLeadMinutes..<end).contains(minuteOfDay) { return .workout }
        }
        if let meal, (meal - 45...meal + 90).contains(minuteOfDay) { return .fuel }
        return .day
    }

    /// The leading card, then the day, today's workout when it is near, the food and the signals.
    static func cards(lead: HomeBlock = .day, workout: Bool) -> [HomeCard] {
        let order: [HomeBlock] = [.day] + (workout ? [.workout] : []) + [.fuel, .signals]
        let sorted = order.filter { $0 == lead } + order.filter { $0 != lead }
        return sorted.map { HomeCard(block: $0, size: $0 == .workout && $0 != lead ? .compact : .regular) }
    }
}

/// Three small pills: the actions always first, then the first two that have something to say.
enum HomePill: Sendable, Equatable, Identifiable {
    case actions(done: Int, total: Int)
    case messages(Int)
    case supplements(done: Int, total: Int)
    case meals(Int)
    case sleep(minutes: Int)
    case steps(Int)

    var id: String {
        switch self {
        case .actions: "actions"
        case .messages: "messages"
        case .supplements: "supplements"
        case .meals: "meals"
        case .sleep: "sleep"
        case .steps: "steps"
        }
    }

    static func pick(actions: (done: Int, total: Int), unread: Int, supplements: (done: Int, total: Int), meals: Int, sleepMinutes: Int?, steps: Int?) -> [HomePill] {
        var others: [HomePill] = []
        if supplements.total > 0 { others.append(.supplements(done: supplements.done, total: supplements.total)) }
        if unread > 0 { others.append(.messages(unread)) }
        others.append(.meals(meals))
        if let sleepMinutes, sleepMinutes > 0 { others.append(.sleep(minutes: sleepMinutes)) }
        if let steps, steps > 0 { others.append(.steps(steps)) }
        return [.actions(done: actions.done, total: actions.total)] + others.prefix(2)
    }
}

/// How the member said they feel today, 1 to 10 per signal. Their own answers and nothing else: no score of ours, no medical meaning.
struct FeelingValues: Sendable, Equatable {
    var values: [SignalKind: Int] = [:]

    /// The order of the ring's arcs.
    static let order: [SignalKind] = [.sleep, .mood, .energy, .focus, .digestion, .stress]

    subscript(_ kind: SignalKind) -> Int? {
        get { values[kind] }
        set { values[kind] = newValue }
    }

    /// The average of what was answered, one decimal; nil below two answers (one slider is not "how I feel").
    var average: Double? {
        guard values.count > 1 else { return nil }
        let mean = Double(values.values.reduce(0, +)) / Double(values.count)
        return (mean * 10).rounded() / 10
    }

    /// A stored 0–100 answer as the slider's 1–10, and back.
    static func step(_ stored: Int?) -> Int? { stored.map { min(10, max(1, Int((Double($0) / 10).rounded()))) } }
    static func stored(_ step: Int) -> Int { min(10, max(1, step)) * 10 }

    /// Which of the five words a value reads as (0…4).
    static func wordIndex(_ value: Int) -> Int { min(4, max(0, (value - 1) / 2)) }

    /// Today's answers from what Home already read. The evening's own answer wins over the morning's; the morning's mood and energy
    /// live in the day feeling, never in a moment.
    static func today(moments: [CheckinMoment], feeling: DayFeeling?, gut: Int?) -> FeelingValues {
        let evening = CheckinEngine.moment(for: .evening, in: moments)
        let morning = CheckinEngine.moment(for: .morning, in: moments)
        let latest = moments.last
        var out = FeelingValues()
        out[.sleep] = step(morning?.sleepRefreshed ?? evening?.sleepRefreshed)
        out[.mood] = step(evening?.moodScore ?? feeling?.mood ?? latest?.moodScore)
        out[.energy] = step(evening?.energyBody ?? feeling?.energy ?? latest?.energyBody)
        out[.focus] = step(evening?.energyMind ?? morning?.energyMind ?? latest?.energyMind)
        out[.digestion] = step(gut)
        out[.stress] = step(evening?.stressScore ?? morning?.stressScore ?? latest?.stressScore)   // kept as calm
        return out
    }
}

/// An hour for each part of the day.
enum HomeRoutine {
    /// An hour inside a part, to ask `HabitEngine` for a later routine.
    static func hour(of slot: HabitSlot, now: Int) -> Int {
        if HabitSlot.current(hour: now) == slot { return now }
        switch slot {
        case .morning: return 8
        case .midday: return HomeLayout.middayHour
        case .evening: return HomeLayout.eveningHour
        }
    }
}

/// What the food bars show: grams against the member's own targets. No targets, no bars (nothing is invented here).
struct HomeFuel: Sendable, Equatable {
    struct Bar: Sendable, Equatable, Identifiable {
        enum Kind: String, Sendable { case protein, carbs, fats, fibre, micros }
        let kind: Kind
        /// Grams, or the 0–100 coverage for the micronutrients; nil = nothing to read it from yet.
        let value: Int?
        let target: Int
        var id: String { kind.rawValue }
        var fraction: Double { target > 0 ? min(1, Double(value ?? 0) / Double(target)) : 0 }
    }

    static func bars(protein: Double, carbs: Double, fat: Double, fibre: Double, micros: Int?, targetProtein: Int?, targetCarbs: Int?, targetFat: Int?, targetFibre: Int?) -> [Bar] {
        guard let targetProtein, let targetCarbs, let targetFat, targetProtein > 0, targetCarbs > 0, targetFat > 0 else { return [] }
        var out = [
            Bar(kind: .protein, value: Int(protein.rounded()), target: targetProtein),
            Bar(kind: .carbs, value: Int(carbs.rounded()), target: targetCarbs),
            Bar(kind: .fats, value: Int(fat.rounded()), target: targetFat),
        ]
        if let targetFibre { out.append(Bar(kind: .fibre, value: Int(fibre.rounded()), target: targetFibre)) }
        out.append(Bar(kind: .micros, value: micros, target: 100))
        return out
    }
}
