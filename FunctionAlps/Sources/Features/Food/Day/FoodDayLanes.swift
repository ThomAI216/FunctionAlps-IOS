import Foundation

/// What runs under the day's curve, on its hours: the caffeine as it leaves the body, and today's supplements at the time each was taken.
/// Pure, so it can be tested. A supplement acts for as long as an approved timing says (`SupplementEffect.Course`), else it is only a mark.
struct FoodDayLanes: Equatable, Sendable {
    struct Cup: Equatable, Sendable, Identifiable {
        let id: String
        let name: String
        let hour: Double
        /// Nil = no figure: a mark without a band.
        let mg: Double?
        let isCoffee: Bool
    }

    struct Pill: Equatable, Sendable, Identifiable {
        let id: String
        let hour: Double
        /// Nil = nobody approved how long it acts, or it builds up over weeks: a mark without a band.
        let course: SupplementEffect.Course?
        /// "Magnesium. Taken at 08:10. …"
        let spoken: String
    }

    /// Several within a few points of each other share one mark.
    struct Mark: Equatable, Sendable, Identifiable {
        let hour: Double
        let count: Int
        let isCoffee: Bool
        var id: Double { hour }
    }

    let cups: [Cup]
    let pills: [Pill]

    init(drinks: [Drink], supplements: SupplementDay?, calendar: Calendar = .current, french: Bool = false) {
        cups = drinks.compactMap { drink in
            // Without a figure only the drinks that usually have some are marked.
            let known = CaffeineCourse.hasCaffeine(drink)
            guard known ?? [.coffee, .tea, .mate, .energy].contains(drink.kind) else { return nil }
            return Cup(id: drink.id, name: drink.name(french: french), hour: Double(DrinkLogic.minute(of: drink.takenAt, calendar: calendar)) / 60,
                       mg: drink.caffeineMg, isCoffee: drink.kind == .coffee)
        }.sorted { $0.hour < $1.hour }
        pills = (supplements?.taken ?? []).compactMap { item in
            guard item.ticked, let minute = item.minute else { return nil }
            return Pill(id: item.id, hour: Double(minute) / 60, course: item.effect?.course, spoken: SupplementEffectWords.spoken(item))
        }.sorted { $0.hour < $1.hour }
    }

    /// The hours that must stand on the line.
    var hours: [Double] { cups.map(\.hour) + pills.map(\.hour) }
    var hasBands: Bool { pills.contains { $0.course != nil } }

    /// How strongly the band of caffeine is drawn, 0 to 1.
    func caffeine(at hour: Double) -> Double {
        let known: [CaffeineCourse.Cup] = cups.compactMap { cup in cup.mg.map { CaffeineCourse.Cup(hour: cup.hour, mg: $0) } }
        return min(1, CaffeineCourse.left(known, at: hour) / CaffeineCourse.scale)
    }

    /// The strongest light of a supplement at an hour, 0 to 1.
    func supplement(at hour: Double) -> Double {
        pills.reduce(0) { most, pill in
            guard let course = pill.course else { return most }
            return max(most, Self.light(course, after: (hour - pill.hour) * 60))
        }
    }

    /// One supplement's light `minutes` after it was taken: it rises to the strongest moment and fades to the end, as inside the dial's ring.
    static func light(_ course: SupplementEffect.Course, after minutes: Double) -> Double {
        let from = Double(course.from), peak = Double(course.peaks), to = Double(course.to)
        guard minutes >= from, minutes <= to else { return 0 }
        if minutes < peak {
            let way: Double = (minutes - from) / (peak - from)
            return way * way * (3 - 2 * way)
        }
        guard to > peak else { return 1 }
        return pow((to - minutes) / (to - peak), DialLight.fade)
    }

    /// `apart`: hours a mark needs for itself.
    static func marks(_ places: [(hour: Double, isCoffee: Bool)], apart: Double) -> [Mark] {
        var out: [Mark] = []
        for place in places.sorted(by: { $0.hour < $1.hour }) {
            if let last = out.last, place.hour - last.hour < apart {
                out[out.count - 1] = Mark(hour: last.hour, count: last.count + 1, isCoffee: last.isCoffee || place.isCoffee)
            } else {
                out.append(Mark(hour: place.hour, count: 1, isCoffee: place.isCoffee))
            }
        }
        return out
    }

    /// "Caffeine: Espresso 07:30, Black tea 15:10", then each supplement in its own words.
    var spoken: String {
        var lines: [String] = []
        if !cups.isEmpty {
            let list = cups.map { $0.name + " " + DialClock.text(Int(($0.hour * 60).rounded())) }.joined(separator: ", ")
            lines.append(String(localized: "drinks.caffeine", defaultValue: "Caffeine") + ": " + list)
        }
        if !pills.isEmpty {
            lines.append(String(localized: "supp.plan.title", defaultValue: "Supplements") + ": " + pills.map(\.spoken).joined(separator: ". "))
        }
        return lines.joined(separator: ". ")
    }
}

/// The round hours written under the lanes, on the curve's own line.
enum FoodDayHourMarks {
    /// As many as stand apart from each other: every 2, 3, 4 or 6 hours.
    static func hours(first: Double, last: Double, width: Double, label: Double) -> [Int] {
        guard last > first, width > 0 else { return [] }
        let step: Int = [2, 3, 4, 6].first { Double($0) / (last - first) * width >= label + 12 } ?? 12
        return stride(from: Int((first / Double(step)).rounded(.up)) * step, through: Int(last), by: step).map { $0 }
    }
}
