import Foundation

/// How each drink of the list is drawn: which vessel with which drink in it, its pictures from the lowest level to the highest, and the ground
/// it stands on. Read from `drink-looks.json`, written by `Scripts/drink_looks.py` with the pictures (docs/FOOD_LIFE.md, "The drinks screen").
struct DrinkLooks: Decodable, Sendable {
    /// Heights are parts of the picture's height, 0 at its top.
    struct Picture: Decodable, Equatable, Sendable {
        let file: String
        /// The level it shows, 0 the lowest one can pull to and 1 the highest.
        let place: Double
        /// Where the drink's surface stands.
        let surface: Double
    }

    struct Look: Decodable, Equatable, Sendable {
        /// Width by height.
        let aspect: Double
        /// The vessel's rim and foot.
        let top: Double
        let base: Double
        /// Half its width, as part of the picture's height: the handle under the finger stands beside it.
        let half: Double
        /// The vessel's height on a phone of 390 points.
        let height: Double
        /// It has a handle on the right: the finger's handle goes to the left.
        let handled: Bool
        /// Deep, middle and light, "#123A5C".
        let ground: [String]
        /// Lowest level first.
        let pictures: [Picture]
        /// A gourd, a metal mug: nobody sees how full it is. Nothing points at a surface then, only the figure says the amount.
        var opaque: Bool? = nil
        /// The highest thing one sees where it stands over the rim: a straw, a slice of orange.
        var crown: Double? = nil

        var seesLevel: Bool { opaque != true }

        /// How tall it is on the stage, straw and all, for one point of vessel.
        var reach: Double { max(1, (base - min(top, crown ?? top)) / max(0.05, base - top)) }

        /// The two pictures around a level and how much of the upper one is seen.
        func around(_ place: Double) -> (low: Picture, high: Picture?, share: Double)? {
            guard let first = pictures.first, let last = pictures.last else { return nil }
            guard place > first.place else { return (first, nil, 0) }
            guard let index = pictures.firstIndex(where: { $0.place >= place }) else { return (last, nil, 0) }
            let high = pictures[index]
            guard index > 0, high.place > place else { return (high, nil, 0) }
            let low = pictures[index - 1]
            return (low, high, (place - low.place) / (high.place - low.place))
        }

        /// The one picture that is drawn at a level: the nearest, of those that are `there`. Two over each other show two surfaces.
        func nearest(_ place: Double, there: (Picture) -> Bool = { _ in true }) -> Picture? {
            pictures.filter(there).min { abs($0.place - place) < abs($1.place - place) }
        }

        /// The level the drawn surface stands at. The handle rests there; under the finger it goes on without steps.
        func rest(_ place: Double) -> Double { pictures.count > 1 ? nearest(place)?.place ?? place : place }

        /// The surface's height at a level.
        func surface(_ place: Double) -> Double {
            guard seesLevel, let around = around(place) else { return (top + base) / 2 }
            guard let high = around.high else {
                // One picture alone cannot follow the finger; the handle still does, along the vessel.
                guard pictures.count == 1 else { return around.low.surface }
                return base - (base - top) * (0.16 + 0.72 * min(1, max(0, place)))
            }
            return around.low.surface + (high.surface - around.low.surface) * around.share
        }
    }

    let looks: [String: Look]
    /// The catalogue's key → a look.
    let keys: [String: String]
    /// For a drink newer than this app, by its group; "own" for one of the member's own.
    let groups: [String: String]

    static let empty = DrinkLooks(looks: [:], keys: [:], groups: [:])

    init(looks: [String: Look], keys: [String: String], groups: [String: String]) {
        self.looks = looks
        self.keys = keys
        self.groups = groups
    }

    func name(key: String?, group: DrinkGroup?) -> String? {
        if let name = key.flatMap({ keys[$0] }), looks[name] != nil { return name }
        let name = groups[key == nil ? "own" : group?.rawValue ?? "own"] ?? groups["own"]
        return name.flatMap { looks[$0] == nil ? nil : $0 }
    }

    func look(key: String?, group: DrinkGroup?) -> Look? { name(key: key, group: group).flatMap { looks[$0] } }

    static let bundled: DrinkLooks = {
        guard let url = Bundle.main.url(forResource: "drink-looks", withExtension: "json"), let data = try? Data(contentsOf: url),
              let read = try? JSONDecoder().decode(DrinkLooks.self, from: data) else { return .empty }
        return read
    }()
}
