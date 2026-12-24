import Foundation

/// A drink on the day's drawing.
struct DrinkPoint: Equatable, Sendable {
    /// Minutes from midnight.
    let minute: Int
    let ml: Int
    let caffeineMg: Double
}

/// Caffeine on a 24 hour dial: where the bar stands and how strong it is drawn. It says when and how much, never for how long.
struct CaffeineMark: Equatable, Sendable {
    /// On the dial's grid, 0 to 1439.
    let minute: Int
    let mg: Double
    /// 0 to 1, against the largest of the day.
    let weight: Double
}

/// The sums and places behind the drinks pages. Amounts of caffeine, sugar and alcohol come from the server; nothing here judges them.
enum DrinkLogic {
    /// The drawing runs from 5 in the morning to midnight; earlier drinks stand at its left edge.
    static let firstMinute = 300
    static let lastMinute = 1440
    /// The drink that fills the height when little was drunk yet. A scale for the drawing, not a goal: it is never shown.
    static let scaleMl = 1500.0

    static func minute(of date: Date, calendar: Calendar = .current) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    static func points(_ drinks: [Drink], calendar: Calendar = .current) -> [DrinkPoint] {
        drinks.map { DrinkPoint(minute: minute(of: $0.takenAt, calendar: calendar), ml: $0.ml, caffeineMg: $0.caffeineMg ?? 0) }
    }

    /// 0 to 1 across the drawing.
    static func place(_ minute: Int) -> Double {
        let span = Double(lastMinute - firstMinute)
        return min(1, max(0, Double(minute - firstMinute) / span))
    }

    /// How high the level stands at a place of the day, 0 to 1: it climbs over the half hour before each drink and is whole at its minute,
    /// so one noted now is seen now.
    static func level(_ points: [DrinkPoint], at place: Double) -> Double {
        let total = Double(points.reduce(0) { $0 + $1.ml })
        guard total > 0 else { return 0 }
        let rise = 0.028
        var sum = 0.0
        for point in points {
            let start = self.place(point.minute)
            let part = min(1, max(0, (place - start) / rise + 1))
            sum += Double(point.ml) * part * part * (3 - 2 * part)
        }
        return sum / max(scaleMl, total * 1.12)
    }

    // MARK: The day in a few figures

    struct Sums: Equatable, Sendable {
        /// Without the decafs, as in the head of the day's card.
        let coffees: Int
        let teas: Int
        let waterMl: Int
        let caffeineMg: Double
    }

    static func sums(_ day: DrinkDay) -> Sums {
        Sums(coffees: CaffeineCourse.coffees(day.drinks), teas: day.drinks.filter { $0.kind == .tea }.count, waterMl: day.waterMl, caffeineMg: day.caffeineMg)
    }

    // MARK: Caffeine by time

    static func caffeineTimes(_ drinks: [Drink], calendar: Calendar = .current) -> [(minute: Int, mg: Double)] {
        drinks.compactMap { drink in
            guard let mg = drink.caffeineMg, mg > 0 else { return nil }
            return (minute: minute(of: drink.takenAt, calendar: calendar), mg: mg)
        }
    }

    /// The same as marks for a dial of `step` minutes a bar: two coffees within one bar are one stronger mark.
    static func caffeineMarks(_ times: [(minute: Int, mg: Double)], step: Int = 15) -> [CaffeineMark] {
        guard step > 0 else { return [] }
        var bars: [Int: Double] = [:]
        for time in times where time.mg > 0 {
            let day = ((time.minute % 1440) + 1440) % 1440
            bars[day / step * step, default: 0] += time.mg
        }
        let most = bars.values.max() ?? 0
        guard most > 0 else { return [] }
        return bars.keys.sorted().map { CaffeineMark(minute: $0, mg: bars[$0] ?? 0, weight: (bars[$0] ?? 0) / most) }
    }

    // MARK: The list

    /// What one tap offers: their usual ones, then the everyday ones until there are three.
    static func quick(_ favourites: [DrinkFavourite], catalogue: [DrinkKind], count: Int = 3) -> [DrinkFavourite] {
        var out = Array(favourites.filter { item in item.key == nil || catalogue.contains { $0.key == item.key } }.prefix(count))
        for key in ["water", "espresso", "black_tea", "cappuccino"] where out.count < count {
            guard let kind = catalogue.first(where: { $0.key == key }), !out.contains(where: { $0.key == key }) else { continue }
            out.append(DrinkFavourite(key: key, ml: kind.usualMl))
        }
        return out
    }

    private static func plain(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en")).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Both languages, the other words for it and the group's word are searched; `group` nil = all of them.
    static func search(_ catalogue: [DrinkKind], text: String, group: DrinkGroup?, groupName: (DrinkGroup) -> String) -> [DrinkKind] {
        let words = plain(text).split(separator: " ").map(String.init)
        return catalogue.filter { kind in
            // Words look through the whole list, whichever group is open.
            guard !words.isEmpty else { return group == nil || kind.group == group }
            let hay = plain(([kind.nameEn, kind.nameFr, groupName(kind.group)] + (kind.aliases ?? [])).joined(separator: " "))
            return words.allSatisfy { hay.contains($0) }
        }
    }

    /// The sizes offered for a drink the list does not know.
    static let ownSizes = [DrinkSize(key: "glass", ml: 250), DrinkSize(key: "cup", ml: 200), DrinkSize(key: "bottle", ml: 500)]

    /// Plus and minus: 20 ml up to a cup of 200, 50 for the rest; on the round numbers.
    static func step(_ ml: Int, up: Bool) -> Int {
        let by = ml < 200 || (ml == 200 && !up) ? 20 : 50
        let next = up ? (ml / by + 1) * by : ((ml + by - 1) / by - 1) * by
        return min(3000, max(10, next))
    }

    /// What the wheel turns through: finer for a cup, coarser for a bottle, and always the amount it opens on.
    static func wheel(with ml: Int) -> [Int] {
        var steps = Set(stride(from: 10, through: 500, by: 5))
        steps.formUnion(stride(from: 510, through: 1000, by: 10))
        steps.formUnion(stride(from: 1050, through: 3000, by: 50))
        steps.insert(ml)
        return steps.sorted()
    }

    // MARK: Several at once

    /// The most the server takes in one go.
    static let most = 12

    /// One more of the same: two and a half hours before the first of them, not before six in the morning. A guess to be corrected.
    static func oneMore(_ times: [Date], calendar: Calendar = .current) -> [Date] {
        guard let first = times.first, times.count < most else { return times }
        let six = calendar.date(bySettingHour: 6, minute: 0, second: 0, of: first) ?? first
        return [min(first, max(six, first.addingTimeInterval(-9000)))] + times
    }

    /// A clock time on a day, never later than now.
    static func date(day: String, time: Date, now: Date, calendar: Calendar = .current) -> Date {
        guard let noon = PlanLogic.date(from: day, calendar: calendar) else { return min(time, now) }
        let c = calendar.dateComponents([.hour, .minute], from: time)
        let set = calendar.date(bySettingHour: c.hour ?? 12, minute: c.minute ?? 0, second: 0, of: noon) ?? noon
        return min(set, now)
    }
}
