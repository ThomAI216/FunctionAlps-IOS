import Foundation

/// The moment Home is laid out for (approved mockup, 2026-12-22). The clock gives three; an open workout adds the fourth.
enum HomeMoment: String, Sendable, CaseIterable {
    case morning, midday, training, evening
}

/// One block of Home's sheet.
enum HomeBlock: String, Sendable, CaseIterable, Identifiable {
    case workout, routine, fuel, tell, signals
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

    static func cards(_ moment: HomeMoment, workout: Bool) -> [HomeCard] {
        let order: [HomeBlock]
        switch moment {
        case .morning: order = [.routine, .fuel, .tell]
        case .midday: order = [.fuel, .routine, .tell]
        case .training: order = [.routine, .fuel, .tell]
        case .evening: order = [.routine, .tell, .fuel]
        }
        return ((workout ? [.workout] : []) + order + [.signals]).map { HomeCard(block: $0) }
    }
}

/// The three small pills on the picture: the actions always first, then the first two that have something to say.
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

    /// The order of the ring's arcs and of the check-in's sliders.
    static let order: [SignalKind] = [.sleep, .mood, .energy, .focus, .digestion]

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
        return out
    }
}

/// "How do you want to take on today?": the quick form of the morning's motivation slider.
enum DayPace: String, Sendable, CaseIterable, Identifiable {
    case gently, steady, full
    var id: String { rawValue }

    var motivation: Int {
        switch self {
        case .gently: 30
        case .steady: 55
        case .full: 85
        }
    }

    static func from(motivation: Int?) -> DayPace? {
        guard let motivation else { return nil }
        return motivation < 40 ? .gently : motivation < 70 ? .steady : .full
    }
}

/// Which part of the day's actions Home shows: the clock's, and once it is done, the next one with something left.
enum HomeRoutine {
    /// `open` = how many actions are left in each part, `total` = how many it has.
    static func slot(now: HabitSlot, open: (HabitSlot) -> Int) -> HabitSlot {
        if open(now) > 0 { return now }
        return HabitSlot.order.first { $0.rank > now.rank && open($0) > 0 } ?? now
    }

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

/// The lines of "Tell us about your day": five waves of different lengths, crossing and never parallel. A drawing, not the member's data.
enum TellWaves {
    struct Wave: Sendable { let pillX: Double; let offset: Double; let parts: [(amplitude: Double, length: Double, speed: Double, phase: Double)] }

    static let width = 350.0, height = 160.0
    static let drawOrder: [SignalKind] = [.digestion, .energy, .sleep, .focus, .mood]
    static let barTops: [Double] = [126, 118, 132, 114, 120, 108, 128, 112, 104, 122, 110, 116, 100, 114, 106, 120, 102, 110, 96, 112, 104, 98, 108, 94, 102, 90]

    static func wave(_ kind: SignalKind) -> Wave {
        switch kind {
        case .digestion: Wave(pillX: 46, offset: 6, parts: [(15, 250, 0.32, 0.4), (7, 118, -0.5, 1.9), (3, 61, 0.8, 0.2)])
        case .energy: Wave(pillX: 121, offset: -7, parts: [(19, 205, -0.38, 2.6), (6, 96, 0.62, 0.7), (3, 52, -0.9, 1.1)])
        case .sleep: Wave(pillX: 187, offset: 3, parts: [(13, 310, 0.27, 4.1), (9, 140, -0.44, 2.2), (2.5, 70, 0.7, 3)])
        case .focus: Wave(pillX: 249, offset: -3, parts: [(17, 178, 0.41, 5.3), (8, 109, -0.33, 0.9), (3, 47, 1, 2)])
        case .mood: Wave(pillX: 313, offset: 1, parts: [(21, 270, -0.3, 1.2), (6, 128, 0.55, 4.4), (3, 58, -0.75, 0.5)])
        }
    }

    static func y(_ kind: SignalKind, x: Double, time: Double) -> Double {
        let w = wave(kind)
        var y = 112 + w.offset - x / width * 66
        for p in w.parts { y += p.amplitude * sin(x / p.length * 2 * Double.pi + p.phase + time * p.speed) }
        return max(14, min(148, y))
    }

    static func lineWidth(_ kind: SignalKind) -> Double {
        switch kind {
        case .sleep: 2
        case .mood: 2.6
        case .energy: 1.7
        case .focus: 2.3
        case .digestion: 1.5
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
