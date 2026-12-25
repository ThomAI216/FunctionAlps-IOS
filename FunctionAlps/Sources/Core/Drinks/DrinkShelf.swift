import Foundation

/// The words in the row over the drinks. They are the list's groups, but the alcohols are too many to slide through (37 of them) and stand in
/// three: what is poured from a bottle of beer or wine, what is mixed, and what is small and strong.
enum DrinkTab: Hashable, CaseIterable, Sendable {
    case coffee, tea, mate, water, milk, juice, soft, energy, beerWine, cocktails, strong, other

    private static let poured: Set<String> = ["beer", "beer_free", "shandy", "cider", "red_wine", "white_wine", "rose_wine", "aperitif_wine", "sparkling_wine", "wine_spritzer"]
    private static let small: Set<String> = ["whisky", "rum", "gin", "vodka", "tequila", "spirits", "shot", "lemon_drop", "kamikaze", "b52", "baby_guinness"]
    /// A cocktail without alcohol is looked for among the cocktails.
    private static let mocktails: Set<String> = ["virgin_mojito"]

    /// `dry`: no drink with alcohol is shown, so there are no cocktails either; the one without stands with the sodas.
    static func of(_ kind: DrinkKind, dry: Bool = false) -> DrinkTab {
        if mocktails.contains(kind.key) { return dry ? .soft : .cocktails }
        switch kind.group {
        case .coffee: return .coffee
        case .tea: return .tea
        case .mate: return .mate
        case .water: return .water
        case .milk: return .milk
        case .juice: return .juice
        case .soft: return .soft
        case .energy: return .energy
        case .other: return .other
        case .alcohol:
            if poured.contains(kind.key) { return .beerWine }
            if small.contains(kind.key) { return .strong }
            // Newer than this app and poured small: with the shots. Anything else is mixed.
            return kind.usualMl <= 40 ? .strong : .cocktails
        }
    }
}

/// The drinks as they stand side by side, one after the other: the row at the top jumps along them, a finger slides to the neighbour.
struct DrinkShelf: Equatable, Sendable {
    let kinds: [DrinkKind]
    /// Only the ones that hold a drink, in the order of the row.
    let tabs: [DrinkTab]
    private let dry: Bool

    /// Within a tab the list's own order stays: the server puts neighbours together that belong together.
    init(_ catalogue: [DrinkKind]) {
        let dry = !catalogue.contains { $0.group == .alcohol }
        self.dry = dry
        let held = Dictionary(grouping: catalogue) { DrinkTab.of($0, dry: dry) }
        tabs = DrinkTab.allCases.filter { held[$0] != nil }
        kinds = tabs.flatMap { held[$0] ?? [] }
    }

    func tab(_ kind: DrinkKind) -> DrinkTab { DrinkTab.of(kind, dry: dry) }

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

    /// Where a tab opens: their usual drink in it, else its first; for who takes no caffeine, its first without.
    func start(of tab: DrinkTab, usual: [DrinkFavourite], free: Bool = false) -> Int? {
        let theirs = usual.first { item in kinds.contains { $0.key == item.key && self.tab($0) == tab } }
        return index(of: theirs?.key) ?? (free ? kinds.firstIndex { self.tab($0) == tab && DrinkHabits.isFree($0) } : nil) ?? kinds.firstIndex { self.tab($0) == tab }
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
    /// else a coffee in the morning (a decaf for who takes no caffeine) and water for the rest of the day.
    static func start(minute: Int, days: [DrinkDay], favourites: [DrinkFavourite], catalogue: [DrinkKind], free: Bool = false, calendar: Calendar = .current) -> DrinkFavourite? {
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
        let coffee = free ? "decaf_coffee" : "espresso"
        let plain = here == 0 ? [coffee, "water"] : ["water", coffee]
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

/// A time on the slim slider: the drink's day from four in the morning up to now, or to four the next morning, in steps of five minutes.
/// The minutes are those of `DrinkNight`: 1464 is 00:24.
enum DrinkHour {
    static let first = DrinkNight.start
    static func last(today: Bool, now: Int) -> Int { today ? max(first + 5, now) : DrinkNight.whole.upperBound - 5 }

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
