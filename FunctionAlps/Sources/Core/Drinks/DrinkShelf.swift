import Foundation

/// The drinks as they stand side by side, one after the other: the group's row at the top jumps along them, a finger slides to the neighbour.
struct DrinkShelf: Equatable, Sendable {
    /// The groups in the order of the row at the top.
    static let order: [DrinkGroup] = [.coffee, .tea, .mate, .water, .milk, .juice, .soft, .energy, .alcohol, .other]

    let kinds: [DrinkKind]

    /// Within a group the list's own order stays.
    init(_ catalogue: [DrinkKind]) {
        kinds = Self.order.flatMap { group in catalogue.filter { $0.group == group } }
    }

    /// Only the ones that hold a drink.
    var groups: [DrinkGroup] { Self.order.filter { group in kinds.contains { $0.group == group } } }

    func index(of key: String?) -> Int? { key.flatMap { key in kinds.firstIndex { $0.key == key } } }

    func contains(_ index: Int) -> Bool { kinds.indices.contains(index) }

    /// The one in the middle and those beside it, whose pictures must be there.
    func near(_ index: Int, reach: Int = 1) -> [DrinkKind] {
        guard !kinds.isEmpty else { return [] }
        let low = max(0, index - reach), high = min(kinds.count - 1, index + reach)
        return low <= high ? Array(kinds[low...high]) : []
    }

    /// Where a slide ends: at the neighbour once it is a third of the way or thrown, never two drinks at once, never past the end.
    func target(from index: Int, moved: Double, thrown: Double) -> Int {
        let step: Int = moved > 0.33 || thrown > 0.7 ? 1 : (moved < -0.33 || thrown < -0.7 ? -1 : 0)
        return min(max(0, kinds.count - 1), max(0, index + step))
    }

    /// Where a group opens: their usual drink in it, else its first.
    func start(of group: DrinkGroup, usual: [DrinkFavourite]) -> Int? {
        let theirs = usual.first { item in kinds.contains { $0.key == item.key && $0.group == group } }
        return index(of: theirs?.key) ?? kinds.firstIndex { $0.group == group }
    }
}

/// Their usual drink of this part of the day.
enum DrinkUsual {
    /// 0 the morning, 1 midday, 2 the afternoon, 3 the evening and the night.
    static func part(_ minute: Int) -> Int {
        switch minute {
        case 240..<660: 0
        case 660..<900: 1
        case 900..<1080: 2
        default: 3
        }
    }

    /// What they had most often at this time of day, as far as the last days are known, in the size they took last; else what they drink most;
    /// else a coffee in the morning and water for the rest of the day.
    static func start(minute: Int, days: [DrinkDay], favourites: [DrinkFavourite], catalogue: [DrinkKind], calendar: Calendar = .current) -> DrinkFavourite? {
        let here = part(minute)
        let had = days.flatMap(\.drinks).filter { drink in
            drink.key != nil && part(DrinkLogic.minute(of: drink.takenAt, calendar: calendar)) == here && catalogue.contains { $0.key == drink.key }
        }
        var count: [String: Int] = [:]
        for drink in had { if let key = drink.key { count[key, default: 0] += 1 } }
        func rank(_ key: String) -> Int { favourites.firstIndex { $0.key == key } ?? Int.max }
        // Once is not a habit, unless nothing else is known.
        let best = count.max { a, b in a.value == b.value ? (rank(a.key), a.key) > (rank(b.key), b.key) : a.value < b.value }
        let known = favourites.first { item in catalogue.contains { $0.key == item.key } }
        if let best, best.value > 1 || known == nil, let last = had.filter({ $0.key == best.key }).max(by: { $0.takenAt < $1.takenAt }) {
            return DrinkFavourite(key: best.key, ml: last.ml, servings: last.servings)
        }
        if let known { return known }
        let plain = here == 0 ? ["espresso", "water"] : ["water", "espresso"]
        guard let kind = plain.lazy.compactMap({ key in catalogue.first { $0.key == key } }).first ?? catalogue.first else { return nil }
        return DrinkFavourite(key: kind.key, ml: kind.usualMl)
    }
}

/// The level in a drink's vessel, 0 at the lowest it can be pulled to and 1 at the highest, and the ml it stands for. The natural sizes stand
/// at even distances, whatever lies between them, so a glass and a litre are both easy to reach.
struct DrinkLevel: Equatable, Sendable {
    /// Smallest first, two at least.
    let stops: [Int]
    /// The natural sizes among them.
    let sizes: [Int]

    /// `ml` also has its place when it is no size of the list (their usual 330).
    init(sizes list: [DrinkSize], ml: Int? = nil) {
        let natural = Array(Set(list.map(\.ml))).sorted()
        sizes = natural.isEmpty ? [250] : natural
        let small = sizes[0], large = sizes[sizes.count - 1]
        // Below the smallest and above the largest there is room for a sip less or more.
        var ends = [max(5, Self.round(Double(small) * 0.5))] + sizes
        if sizes.count < 3 || (ml ?? 0) > large { ends.append(max(ml ?? 0, Self.round(Double(large) * 1.5))) }
        stops = Array(Set(ends)).sorted()
    }

    static func round(_ ml: Double) -> Int {
        let step: Double = ml < 100 ? 5 : (ml < 500 ? 10 : 50)
        return Int((ml / step).rounded() * step)
    }

    func ml(at place: Double) -> Int {
        let way: Double = min(1, max(0, place)) * Double(stops.count - 1)
        let from = min(stops.count - 2, Int(way))
        let low = Double(stops[from]), high = Double(stops[from + 1])
        let exact: Double = low + (high - low) * (way - Double(from))
        return min(stops[stops.count - 1], max(stops[0], Self.round(exact)))
    }

    func place(of ml: Int) -> Double {
        guard ml > stops[0] else { return 0 }
        guard ml < stops[stops.count - 1], let above = stops.firstIndex(where: { $0 >= ml }) else { return 1 }
        let low = Double(stops[above - 1]), high = Double(stops[above])
        return (Double(above - 1) + (Double(ml) - low) / (high - low)) / Double(stops.count - 1)
    }

    /// A finger near a natural size falls into it. `click` names the size it stands on, for the tick under the finger.
    func pulled(to place: Double, reach: Double = 0.035) -> (place: Double, click: Int?) {
        let near = sizes.min { abs(self.place(of: $0) - place) < abs(self.place(of: $1) - place) }
        guard let near, abs(self.place(of: near) - place) <= reach else { return (min(1, max(0, place)), nil) }
        return (self.place(of: near), near)
    }

    /// One step for VoiceOver: from size to size, with the round amounts of `DrinkLogic.step` between them.
    func step(_ ml: Int, up: Bool) -> Int {
        let next = DrinkLogic.step(ml, up: up)
        let between = sizes.filter { up ? $0 > ml && $0 < next : $0 < ml && $0 > next }
        let to = (up ? between.min() : between.max()) ?? next
        return min(stops[stops.count - 1], max(stops[0], to))
    }
}

/// A time on the slim slider: the whole day up to now, in steps of five minutes.
enum DrinkHour {
    static func last(today: Bool, now: Int) -> Int { today ? max(5, now) : 1435 }
    /// Four in the morning, or midnight for who is up earlier than that.
    static func first(today: Bool, now: Int) -> Int { today && now < 300 ? 0 : 240 }

    static func minute(at place: Double, first: Int, last: Int) -> Int {
        guard place < 1 else { return last }
        let exact: Double = Double(first) + min(1, max(0, place)) * Double(last - first)
        return min(last, max(first, Int((exact / 5).rounded()) * 5))
    }

    static func place(_ minute: Int, first: Int, last: Int) -> Double {
        guard last > first else { return 1 }
        return min(1, max(0, Double(minute - first) / Double(last - first)))
    }
}

/// Drinks of the list whose name may be written: "Shot" → "Tequila". The key stays, so its figures do.
enum DrinkNaming {
    static let open: Set<String> = ["shot", "spirits", "cocktail"]
    private static let dark = ["whisky", "whiskey", "bourbon", "scotch", "rum", "rhum", "ron", "cognac", "armagnac", "brandy", "calvados", "amaro", "jager", "amber", "brun", "dark"]

    /// Trimmed, 60 letters at most as the server takes them; nil when nothing is left.
    static func clean(_ text: String) -> String? {
        let name = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        return name.isEmpty ? nil : name
    }

    /// A dark one stands amber in its glass.
    static func isDark(_ name: String?) -> Bool {
        guard let name else { return false }
        let words = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en")).lowercased().split { !$0.isLetter }
        return words.contains { word in dark.contains { word == $0 || ($0.count > 4 && word.hasPrefix($0)) } }
    }

    /// The key its picture goes by.
    static func lookKey(_ key: String, name: String?) -> String { key == "shot" && isDark(name) ? "shot_dark" : key }
}
