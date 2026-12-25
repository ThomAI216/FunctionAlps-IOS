import Foundation

/// A day of drinks on one line of hours: who stands where, and the two courses that lie over each other. Pure; the view only draws it.
struct DrinkTimeline: Equatable, Sendable {
    /// The same drink several times within a few minutes is one glass with a number.
    struct Group: Equatable, Identifiable, Sendable {
        let drinks: [Drink]
        /// Hours after the day's midnight, of the first one.
        let hour: Double
        var id: String { drinks[0].id }
        var last: Drink { drinks[drinks.count - 1] }
        var count: Int { drinks.count }
        var kind: Kind { DrinkTimeline.kind(of: last) }
    }

    enum Kind: Equatable, Sendable { case plain, caffeine, alcohol }

    /// One drink's share of a course, at every step of `hours`.
    struct Layer: Equatable, Sendable {
        let id: String
        let values: [Double]
        /// Of the evening before: it has no glass here.
        let earlier: Bool
    }

    /// Glasses closer than this in time are one, when they are the same drink.
    static let together = 20.0 / 60
    static let step = 0.05

    let day: String
    let groups: [Group]
    let start: Double
    let end: Double
    /// Nil once the day is over, or before it began.
    let now: Double?
    /// The usual night, when the member told us theirs.
    let bed: Double?
    let wake: Double?
    let caffeine: [Layer]
    let alcohol: [Layer]
    private let hourOf: [String: Double]
    private let hydrating: [(hour: Double, ml: Int)]
    private let until: [String: Double]

    static func == (a: DrinkTimeline, b: DrinkTimeline) -> Bool {
        a.day == b.day && a.groups == b.groups && a.start == b.start && a.end == b.end && a.now == b.now && a.bed == b.bed && a.wake == b.wake && a.caffeine == b.caffeine && a.alcohol == b.alcohol
    }

    /// `before`: the evening before, whose alcohol may last into this morning. `now` by the clock; `kilos` when the app knows them.
    init(day: String, drinks: [Drink], before: [Drink] = [], now: Date, bed: String? = nil, wake: String? = nil, kilos: Double? = nil, calendar: Calendar = .current) {
        self.day = day
        func hour(_ drink: Drink) -> Double { DrinkNight.hours(drink.takenAt, on: day, calendar: calendar) }
        let sorted = drinks.sorted { $0.takenAt < $1.takenAt }
        groups = Self.grouped(sorted.map { ($0, hour($0)) })
        hourOf = Dictionary(sorted.map { ($0.id, hour($0)) }) { a, _ in a }
        hydrating = sorted.filter { (DrinkHydration.percent($0) ?? 0) < DrinkHydration.lessFrom }.map { (hour($0), $0.ml) }

        let first = min(6, (sorted.first.map(hour) ?? 6).rounded(.down))
        // Never twice: a glass of today that is also in yesterday's list (a day changed meanwhile) counts once.
        let known = Set(drinks.map(\.id))
        let old = before.filter { AlcoholCourse.has($0) && !known.contains($0.id) }.sorted { $0.takenAt < $1.takenAt }
        let glasses = (old + sorted.filter(AlcoholCourse.has)).map { drink in (drink: drink, glass: AlcoholCourse.Glass(hour: hour(drink), grams: drink.alcoholG ?? 0)) }
        // From before the first of them, for as long as the last one needs at the slowest.
        let from = min(first, (glasses.first?.glass.hour ?? first).rounded(.down))
        let grams = glasses.reduce(0) { $0 + $1.glass.grams }
        let reach = (glasses.last?.glass.hour ?? 0) + AlcoholCourse.uptake + grams / AlcoholCourse.perHour(kilos: kilos) + 1
        let steps = Int((max(30, reach) - from) / Self.step) + 2
        let course = zip(glasses, AlcoholCourse.left(glasses.map(\.glass), from: from, step: Self.step, count: steps, kilos: kilos)).map { item, values in
            Self.soft(values, from: Int((item.glass.hour - from) / Self.step))
        }
        let total = (0..<steps).map { i in course.reduce(0) { $0 + $1[i] } }
        // Where the alcohol a drink stands in comes to its end: two evenings, or a lunch and an evening, end each on their own.
        var ends: [String: Double] = [:]
        for item in glasses {
            let index = min(steps - 1, max(0, Int((item.glass.hour + AlcoholCourse.uptake - from) / Self.step)))
            let gone = (index..<steps).first { total[$0] < AlcoholCourse.least } ?? steps - 1
            ends[item.drink.id] = from + Double(gone) * Self.step
        }
        until = ends
        let latest = sorted.compactMap { ends[$0.id] }.max() ?? 30
        start = first
        // Six to six; longer in threes of hours when the alcohol is.
        let last = latest <= 30 ? 30 : min(78, (latest / 3).rounded(.up) * 3)
        end = last
        let count = Int(((last - first) / Self.step).rounded()) + 1
        let skip = Int(((first - from) / Self.step).rounded())
        let earlier = Set(old.map(\.id))
        alcohol = zip(glasses, course).compactMap { item, values in
            let shown = (0..<count).map { i in i + skip < values.count ? values[i + skip] : 0 }
            guard shown.contains(where: { $0 >= AlcoholCourse.least }) else { return nil }
            return Layer(id: item.drink.id, values: shown, earlier: earlier.contains(item.drink.id))
        }
        caffeine = sorted.filter { CaffeineCourse.hasCaffeine($0) == true }.map { drink in
            let cup = CaffeineCourse.Cup(hour: hour(drink), mg: drink.caffeineMg ?? 0)
            return Layer(id: drink.id, values: (0..<count).map { i in CaffeineCourse.drawn(cup, at: first + Double(i) * Self.step) }, earlier: false)
        }

        let clock = DrinkNight.hours(now, on: day, calendar: calendar)
        self.now = clock >= first && clock <= last ? clock : nil
        let night = bed.flatMap(DialClock.minutes).map { minutes -> Double in minutes < 720 ? Double(minutes) / 60 + 24 : Double(minutes) / 60 }
        self.bed = night
        self.wake = night == nil ? nil : wake.flatMap(DialClock.minutes).map { Double($0) / 60 + 24 }
    }

    /// Without corners: each value with its neighbours of a third of an hour, twice, and nothing before the drink itself.
    private static func soft(_ values: [Double], from first: Int, reach: Int = 7) -> [Double] {
        func once(_ of: [Double]) -> [Double] {
            var sums = [0.0]
            for value in of { sums.append(sums[sums.count - 1] + value) }
            return of.indices.map { i in
                let low = max(0, i - reach), high = min(of.count, i + reach + 1)
                return (sums[high] - sums[low]) / Double(high - low)
            }
        }
        return once(once(values)).enumerated().map { $0.offset < first ? 0 : max(0, $0.element) }
    }

    static func kind(of drink: Drink) -> Kind { AlcoholCourse.has(drink) ? .alcohol : (CaffeineCourse.hasCaffeine(drink) == true ? .caffeine : .plain) }

    static func grouped(_ drinks: [(drink: Drink, hour: Double)]) -> [Group] {
        var out: [Group] = []
        for (drink, hour) in drinks {
            // Another drink in between does not part them.
            if let at = out.lastIndex(where: { $0.last.key == drink.key && $0.last.label == drink.label }), hour - out[at].hour <= together + 0.0001 {
                out[at] = Group(drinks: out[at].drinks + [drink], hour: out[at].hour)
            } else {
                out.append(Group(drinks: [drink], hour: hour))
            }
        }
        return out
    }

    // MARK: What the drawing asks

    func hour(at index: Int) -> Double { start + Double(index) * Self.step }
    func place(_ hour: Double) -> Double { (hour - start) / (end - start) }

    static func total(_ layers: [Layer]) -> [Double] {
        guard let count = layers.first?.values.count else { return [] }
        return (0..<count).map { i in layers.reduce(0) { $0 + $1.values[i] } }
    }

    /// The hydration total at an hour, wine and anything stronger left out.
    func hydration(at hour: Double) -> Int { hydrating.reduce(0) { $1.hour <= hour ? $0 + $1.ml : $0 } }

    /// Every three hours, or every six when the line is long.
    var labels: [Int] {
        let every = end - start > 33 ? 6 : 3
        return stride(from: Int((start / Double(every)).rounded(.up)) * every, through: Int(end), by: every).map { $0 }
    }

    // MARK: One drink's effect

    enum Effect: Equatable, Sendable { case until(String), half(String), water(DrinkHydration) }

    /// The alcohol's end to the next quarter of an hour: never earlier than drawn.
    func until(_ drink: Drink) -> String? { until[drink.id].map { DialClock.text(Int(($0 * 4 - 0.001).rounded(.up)) * 15) } }

    func half(_ drink: Drink) -> String? {
        guard CaffeineCourse.hasCaffeine(drink) == true, let hour = hourOf[drink.id] else { return nil }
        return DialClock.text(Int(((hour + CaffeineCourse.halfLife) * 12).rounded()) * 5)
    }

    /// The one line under its glass. Nil for a drink nobody knows.
    func effect(_ drink: Drink) -> Effect? {
        if let time = until(drink) { return .until(time) }
        if let time = half(drink) { return .half(time) }
        return Self.water(drink).map(Effect.water)
    }

    static func water(_ drink: Drink) -> DrinkHydration? {
        guard let key = drink.key else { return nil }
        return DrinkHydration.of(key: key, percent: DrinkHydration.percent(drink) ?? (drink.kind == .alcohol ? nil : 0))
    }

    /// The marks of alcohol from the evening before.
    var lastsFromBefore: Bool { alcohol.contains(where: \.earlier) }
}

/// The three counters at the top right: how many, and how much was in them.
struct DrinkCounts: Equatable, Sendable {
    struct Count: Equatable, Sendable {
        let number: Int
        let dose: Double
        /// The glass that stands for it: the one had most.
        let key: String?
    }
    /// Ml, without wine and anything stronger. Always there.
    let water: Count
    /// Milligrams.
    let caffeine: Count?
    /// Grams.
    let alcohol: Count?

    init(_ drinks: [Drink]) {
        func most(_ of: [Drink]) -> String? {
            let keys = Dictionary(grouping: of.compactMap(\.key)) { $0 }.mapValues(\.count)
            return keys.max { $0.value == $1.value ? $0.key > $1.key : $0.value < $1.value }?.key
        }
        let hydrating = drinks.filter { (DrinkHydration.percent($0) ?? 0) < DrinkHydration.lessFrom }
        water = Count(number: hydrating.count, dose: Double(DrinkHydration.total(drinks)), key: "water")
        let cups = drinks.filter { CaffeineCourse.hasCaffeine($0) == true }
        caffeine = cups.isEmpty ? nil : Count(number: cups.count, dose: cups.reduce(0) { $0 + ($1.caffeineMg ?? 0) }, key: most(cups))
        let glasses = drinks.filter(AlcoholCourse.has)
        alcohol = glasses.isEmpty ? nil : Count(number: glasses.count, dose: glasses.reduce(0) { $0 + ($1.alcoholG ?? 0) }, key: most(glasses))
    }
}

/// Glasses on a shelf of two rows: each as near to its hour as the others let it, none over another.
enum DrinkShelfPlan {
    struct Spot: Equatable, Sendable {
        let x: Double
        /// 0 = the lower row.
        let row: Int
    }

    /// `at`: the middles they would like, left to right; `widths` with the air around them. `scale` under one = all of them smaller, for a full day.
    static func place(at wishes: [Double], widths: [Double], width: Double, rows: Int = 2) -> (spots: [Spot], scale: Double) {
        guard !wishes.isEmpty, width > 0 else { return ([], 1) }
        var best: (spots: [Spot], scale: Double) = ([], 1)
        for scale in [1, 0.85, 0.7, 0.58] {
            best = (rowed(wishes, widths.map { $0 * scale }, width, rows), scale)
            let moved = zip(best.spots, wishes).map { abs($0.x - $1) }.max() ?? 0
            if moved <= 26, fits(best.spots, widths.map { $0 * scale }, width) { return best }
        }
        // Even the smallest do not fit: then they share what there is.
        if !fits(best.spots, widths.map { $0 * best.scale }, width) {
            let needed = widths.reduce(0, +) / Double(rows) * 1.15
            let scale = min(best.scale, width / needed)
            best = (rowed(wishes, widths.map { $0 * scale }, width, rows), scale)
        }
        return best
    }

    static func fits(_ spots: [Spot], _ widths: [Double], _ width: Double) -> Bool {
        var ends: [Int: Double] = [:]
        for (spot, wide) in zip(spots, widths) {
            if spot.x - wide / 2 < (ends[spot.row] ?? 0) - 0.01 || spot.x + wide / 2 > width + 0.01 { return false }
            ends[spot.row] = spot.x + wide / 2
        }
        return true
    }

    private static func rowed(_ wishes: [Double], _ widths: [Double], _ width: Double, _ rows: Int) -> [Spot] {
        var ends = Array(repeating: -Double.infinity, count: max(1, rows))
        var row: [Int] = []
        for (wish, wide) in zip(wishes, widths) {
            // The first row with room; else the one that asks for the smallest step aside.
            let left = wish - wide / 2
            let at = ends.firstIndex { $0 <= left } ?? ends.indices.min { ends[$0] < ends[$1] } ?? 0
            row.append(at)
            ends[at] = max(ends[at], left) + wide
        }
        var out = wishes.map { Spot(x: $0, row: 0) }
        for at in ends.indices {
            let mine = row.indices.filter { row[$0] == at }
            for (index, x) in zip(mine, spread(mine.map { wishes[$0] }, mine.map { widths[$0] }, width)) { out[index] = Spot(x: x, row: at) }
        }
        return out
    }

    /// In one row, in their order: neighbours that would touch stand side by side around the middle of their wishes.
    static func spread(_ wishes: [Double], _ widths: [Double], _ width: Double) -> [Double] {
        guard !wishes.isEmpty else { return [] }
        var before: [Double] = []
        var sum = 0.0
        for wide in widths { before.append(sum + wide / 2); sum += wide }
        // Blocks that stick together, each at the mean of what its members would like.
        var blocks: [(total: Double, count: Int)] = []
        for (wish, offset) in zip(wishes, before) {
            blocks.append((wish - offset, 1))
            while blocks.count > 1, blocks[blocks.count - 2].total / Double(blocks[blocks.count - 2].count) >= blocks[blocks.count - 1].total / Double(blocks[blocks.count - 1].count) {
                let last = blocks.removeLast()
                blocks[blocks.count - 1].total += last.total
                blocks[blocks.count - 1].count += last.count
            }
        }
        let room = max(0, width - sum)
        let bases = blocks.flatMap { block in Array(repeating: min(room, max(0, block.total / Double(block.count))), count: block.count) }
        return zip(bases, before).map { $0 + $1 }
    }
}
