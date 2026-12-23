import Foundation

/// Movement the phone, a watch or a ring recorded by itself: a walk found in the steps, or a workout any of them kept. Nobody has to
/// log it (owner, 2026-12-23: a long walk, a hike, and on any wearable).
struct FoundWalk: Sendable, Equatable, Identifiable {
    enum Meal: String, Sendable, CaseIterable { case breakfast, lunch, dinner }
    enum Kind: String, Sendable { case walk, hike, run, ride, swim, strength, yoga, other }

    /// Minutes after midnight.
    let start: Int
    let minutes: Int
    /// 0 = not known: a ring records the time, not always the steps.
    var steps: Int
    var kind: Kind = .walk
    /// The main meal it came after; nil for any other walk.
    var after: Meal? = nil

    var id: Int { start }
    var end: Int { start + minutes }
    var onFoot: Bool { kind == .walk || kind == .hike }
    var isLong: Bool { onFoot && minutes >= WalkFinder.long }

    func overlaps(_ other: FoundWalk) -> Bool { start < other.end && other.start < end }
}

/// Five-minute step counts of one day -> its walks. Pure and tested: `HealthKitReader` counts, `WalkService` keeps.
enum WalkFinder {
    struct Bucket: Sendable, Equatable {
        let minute: Int
        let steps: Int
    }

    struct MealTime: Codable, Sendable, Equatable {
        let meal: String
        let minute: Int
    }

    static let step = 5
    /// Fewer steps than this in five minutes is moving about, not walking.
    static let walking = 250
    /// More than this a minute is a run.
    static let running = 150
    /// A walk of its own, and a walk right after a meal, which counts sooner.
    static let shortest = 10
    static let shortestAfterMeal = 5
    /// A walk belongs to a meal when it starts within this time of it.
    static let afterMeal = 90
    /// From here on it is a long walk; a rest on the way, up to this many minutes, does not cut it in two.
    static let long = 60
    static let rest = 20

    static func walks(_ buckets: [Bucket], meals: [MealTime]) -> [FoundWalk] {
        let moving = buckets.filter { $0.steps >= walking }.sorted { $0.minute < $1.minute }
        var groups: [[Bucket]] = []
        for bucket in moving {
            // One quiet stretch, a red light or a shop, does not end a walk.
            if let last = groups.last?.last, bucket.minute - last.minute <= step * 2 {
                groups[groups.count - 1].append(bucket)
            } else {
                groups.append([bucket])
            }
        }
        return joined(groups).compactMap { group in
            guard let first = group.first, let last = group.last else { return nil }
            let minutes = last.minute - first.minute + step
            let steps = group.reduce(0) { $0 + $1.steps }
            let meal = self.meal(before: first.minute, meals: meals)
            guard minutes >= (meal == nil ? shortest : shortestAfterMeal) else { return nil }
            let run = steps / minutes > running
            return FoundWalk(start: first.minute, minutes: minutes, steps: steps, kind: run ? .run : .walk, after: run ? nil : meal)
        }
    }

    /// Two real stretches with a rest between them are one outing.
    private static func joined(_ groups: [[Bucket]]) -> [[Bucket]] {
        var out: [[Bucket]] = []
        for group in groups {
            if let before = out.last, let a = before.last, let b = group.first, b.minute - a.minute - step <= rest, before.count >= 3, group.count >= 3 {
                out[out.count - 1] = before + group
            } else {
                out.append(group)
            }
        }
        return out
    }

    /// What was recorded wins over what the steps say of the same time; it borrows their count. `recorded` in the order to trust them: the
    /// same outing kept by a watch and by a ring stands once.
    static func day(_ buckets: [Bucket], recorded: [FoundWalk], meals: [MealTime]) -> [FoundWalk] {
        var kept: [FoundWalk] = []
        for var one in recorded where one.minutes >= shortestAfterMeal && !kept.contains(where: { $0.overlaps(one) }) {
            if one.onFoot || one.kind == .run {
                one.steps = buckets.filter { $0.minute >= one.start - step && $0.minute < one.end }.reduce(0) { $0 + $1.steps }
            }
            if one.onFoot { one.after = meal(before: one.start, meals: meals) }
            kept.append(one)
        }
        let counted = walks(buckets, meals: meals).filter { walk in !kept.contains { $0.overlaps(walk) } }
        return (kept + counted).sorted { $0.start < $1.start }
    }

    /// The word a source writes for a workout: Apple Health's own names, WHOOP's and Oura's sport names. A number says nothing.
    static func kind(_ word: String?) -> FoundWalk.Kind {
        let word = (word ?? "").lowercased()
        func has(_ parts: String...) -> Bool { parts.contains { word.contains($0) } }
        if has("hik", "trek") { return .hike }
        if has("walk") { return .walk }
        if has("run", "jog") { return .run }
        if has("cycl", "bik", "spin") { return .ride }
        if has("swim") { return .swim }
        if has("yoga", "pilates", "stretch") { return .yoga }
        if has("strength", "weight", "functional", "hiit") { return .strength }
        return .other
    }

    /// The latest main meal it follows.
    static func meal(before start: Int, meals: [MealTime]) -> FoundWalk.Meal? {
        meals.filter { start - $0.minute >= 0 && start - $0.minute <= afterMeal }
            .max { $0.minute < $1.minute }
            .flatMap { FoundWalk.Meal(rawValue: $0.meal) }
    }

    /// The bank's own walking actions this walk answers (`habit_bank`). "After every meal" and "in nature" are not here: steps cannot tell.
    static func answers(_ walk: FoundWalk) -> Set<String> {
        guard walk.onFoot else { return [] }
        var out: Set<String> = []
        if walk.after != nil { out.insert("3a3e9dbd-d0ea-46cf-8046-bfaa546740fc") }                                // a 5-minute walk after eating
        if walk.after == .lunch, walk.minutes >= 10 { out.insert("7e6ee768-30fe-4781-ba62-52669aeab7c3") }        // a 10-minute walk after lunch
        if walk.start >= 17 * 60, walk.minutes >= 10 { out.insert("b6857c49-a2ee-4c00-b7f9-7ed573cf33bb") }       // evening walk
        return out
    }
}

/// How a found walk is said.
enum WalkWords {
    static func name(_ walk: FoundWalk) -> String {
        switch walk.kind {
        case .hike: return String(localized: "walk.hike", defaultValue: "Hike")
        case .run: return String(localized: "walk.run", defaultValue: "Run")
        case .ride: return String(localized: "walk.ride", defaultValue: "Bike ride")
        case .swim: return String(localized: "walk.swim", defaultValue: "Swim")
        case .strength: return String(localized: "walk.strength", defaultValue: "Strength")
        case .yoga: return String(localized: "walk.yoga", defaultValue: "Yoga, stretching")
        case .other: return String(localized: "walk.other", defaultValue: "Activity")
        case .walk: break
        }
        if walk.isLong { return String(localized: "walk.long", defaultValue: "Long walk") }
        return switch walk.after {
        case .breakfast: String(localized: "walk.after.breakfast", defaultValue: "Walk after breakfast")
        case .lunch: String(localized: "walk.after.lunch", defaultValue: "Walk after lunch")
        case .dinner: String(localized: "walk.after.dinner", defaultValue: "Walk after dinner")
        case nil: String(localized: "walk.name", defaultValue: "Walk")
        }
    }

    static func figures(_ walk: FoundWalk) -> String {
        let time = walk.minutes < 60 ? "\(walk.minutes) min" : "\(walk.minutes / 60) h " + String(format: "%02d", walk.minutes % 60)
        guard walk.steps > 0 else { return time }
        let steps = walk.steps.formatted()
        return String(localized: "walk.figures", defaultValue: "\(steps) steps in \(time)")
    }

    static func praise(_ meal: FoundWalk.Meal) -> String {
        switch meal {
        case .breakfast: String(localized: "walk.notif.breakfast", defaultValue: "You walked after breakfast. Well done")
        case .lunch: String(localized: "walk.notif.lunch", defaultValue: "You walked after lunch. Well done")
        case .dinner: String(localized: "walk.notif.dinner", defaultValue: "You walked after dinner. Well done")
        }
    }

    static func praise(_ walk: FoundWalk) -> String {
        if walk.kind == .hike { return String(localized: "walk.notif.hike", defaultValue: "A hike today. Well done") }
        if !walk.isLong, let meal = walk.after { return praise(meal) }
        return String(localized: "walk.notif.long", defaultValue: "A long walk today. Well done")
    }

    /// The drawing beside it.
    static func symbol(_ kind: FoundWalk.Kind) -> String {
        switch kind {
        case .walk: "figure.walk"
        case .hike: "figure.hiking"
        case .run: "figure.run"
        case .ride: "figure.outdoor.cycle"
        case .swim: "figure.pool.swim"
        case .strength: "dumbbell"
        case .yoga: "figure.yoga"
        case .other: "figure.mixed.cardio"
        }
    }

    static func question(_ walk: FoundWalk) -> String {
        let figures = self.figures(walk)
        return String(localized: "walk.notif.body", defaultValue: "\(figures). How do you feel now?")
    }
}
