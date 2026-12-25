import Foundation
import Testing
@testable import FunctionAlps

@Suite("The drinks screen: which one, how much, when")
struct DrinkPourTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    private func kind(_ key: String, _ grp: String, _ sizes: [Int] = [200]) -> DrinkKind {
        DrinkKind(key: key, grp: grp, nameEn: key, nameFr: key, sizes: sizes.map { DrinkSize(key: "cup", ml: $0) })
    }

    private func drink(_ key: String, _ hour: Int, ml: Int = 200, day: Int = 23, alcohol: Double? = nil) -> Drink {
        let at = Self.calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour)) ?? .distantPast
        return Drink(id: "\(key)-\(day)-\(hour)", key: key, label: nil, nameEn: key, nameFr: key, group: "coffee", ml: ml, takenAt: at, caffeineMg: nil, sugarG: nil, alcoholG: alcohol)
    }

    private func day(_ drinks: [Drink]) -> DrinkDay {
        DrinkDay(day: "2026-12-23", drinks: drinks, totalMl: 0, waterMl: 0, caffeineMg: 0, sugarG: 0, alcoholG: 0, caffeineUnknown: 0)
    }

    private var list: [DrinkKind] {
        [kind("water", "water", [250, 150, 500, 1000]), kind("espresso", "coffee", [40, 25, 80]), kind("latte", "coffee"), kind("tea", "tea"), kind("wine", "alcohol")]
    }

    // MARK: The shelf

    @Test("The groups stand in one order, only those that hold a drink, and a group keeps the list's own order")
    func shelf() {
        let shelf = DrinkShelf(list)
        #expect(shelf.kinds.map(\.key) == ["espresso", "latte", "tea", "water", "wine"])
        #expect(shelf.tabs == [.coffee, .tea, .water, .cocktails])
        #expect(DrinkShelf([]).tabs.isEmpty && DrinkShelf([]).near(0).isEmpty)
    }

    @Test("Neighbours at the ends, and a slide of one drink at most")
    func neighbours() {
        let shelf = DrinkShelf(list)
        #expect(shelf.near(0).map(\.key) == ["espresso", "latte"] && shelf.near(2).map(\.key) == ["latte", "tea", "water"])
        #expect(shelf.near(4, reach: 2).map(\.key) == ["tea", "water", "wine"])
        #expect(shelf.target(from: 1, moved: 0.2, thrown: 0.2) == 1 && shelf.target(from: 1, moved: 0.4, thrown: 0) == 2)
        #expect(shelf.target(from: 1, moved: 0.1, thrown: 3) == 2 && shelf.target(from: 1, moved: -0.5, thrown: 0) == 0)
        #expect(shelf.target(from: 0, moved: -0.9, thrown: -2) == 0 && shelf.target(from: 4, moved: 0.9, thrown: 2) == 4)
    }

    @Test("The alcohols stand in three tabs of which none is long to slide through, and none of the list is lost")
    func alcohols() {
        let plain = DrinkListFixture.plain.map { kind($0, $0 == "virgin_mojito" ? "soft" : "water") }
        let strong = DrinkListFixture.alcohol.keys.sorted().map { kind($0, "alcohol") }
        let shelf = DrinkShelf(plain + strong)
        #expect(Set(shelf.kinds.map(\.key)) == Set(DrinkListFixture.plain + Array(DrinkListFixture.alcohol.keys)) && shelf.kinds.count == plain.count + strong.count)
        func held(_ tab: DrinkTab) -> Set<String> { Set(shelf.kinds.filter { DrinkTab.of($0) == tab }.map(\.key)) }
        #expect(held(.beerWine) == ["beer", "beer_free", "shandy", "cider", "red_wine", "white_wine", "rose_wine", "aperitif_wine", "sparkling_wine", "wine_spritzer"])
        #expect(held(.strong) == ["whisky", "rum", "gin", "vodka", "tequila", "spirits", "shot", "lemon_drop", "kamikaze", "b52", "baby_guinness"])
        #expect(held(.cocktails).count == 17 && held(.cocktails).isSuperset(of: ["virgin_mojito", "hugo", "old_fashioned", "cocktail"]))
        // Newer than the app: a small glass stands with the shots, the rest with the cocktails.
        #expect(DrinkTab.of(kind("new_shot", "alcohol", [40])) == .strong && DrinkTab.of(kind("new_mix", "alcohol", [180])) == .cocktails)
    }

    @Test("A group opens at their usual drink in it, else at its first")
    func group() {
        let shelf = DrinkShelf(list)
        #expect(shelf.start(of: .coffee, usual: [DrinkFavourite(key: "water", ml: 250), DrinkFavourite(key: "latte", ml: 250)]) == 1)
        #expect(shelf.start(of: .coffee, usual: []) == 0 && shelf.start(of: .strong, usual: []) == nil)
    }

    // MARK: The usual start

    @Test("It opens at what they have at this time of day, in the size they took last")
    func usual() {
        let days = [day([drink("espresso", 8, day: 21), drink("espresso", 9, ml: 80, day: 22), drink("tea", 16, day: 21), drink("tea", 17, day: 22), drink("wine", 20, day: 22)])]
        func start(_ hour: Int, _ favourites: [DrinkFavourite] = [DrinkFavourite(key: "water", ml: 250)]) -> DrinkFavourite? {
            DrinkUsual.start(minute: hour * 60, days: days, favourites: favourites, catalogue: list, calendar: Self.calendar)
        }
        #expect(start(8) == DrinkFavourite(key: "espresso", ml: 80))
        #expect(start(16)?.key == "tea")
        // Once in the evening is no habit: what they drink most.
        #expect(start(21)?.key == "water" && start(21, [])?.key == "wine")
        #expect(start(12)?.key == "water")
    }

    @Test("Nothing known: a coffee in the morning, water later, and never a drink the list does not have")
    func plain() {
        #expect(DrinkUsual.start(minute: 480, days: [], favourites: [], catalogue: list)?.key == "espresso")
        #expect(DrinkUsual.start(minute: 1200, days: [], favourites: [], catalogue: list) == DrinkFavourite(key: "water", ml: 250))
        #expect(DrinkUsual.start(minute: 480, days: [], favourites: [DrinkFavourite(key: "gone", ml: 1)], catalogue: [kind("tea", "tea")])?.key == "tea")
        #expect(DrinkUsual.start(minute: 480, days: [], favourites: [], catalogue: []) == nil)
        #expect([0, 300, 700, 1000, 1200].map(DrinkUsual.part) == [3, 0, 1, 2, 3])
    }

    // MARK: The level

    @Test("Every natural size has its place, and comes back from it")
    func sizes() {
        for sizes in [[250, 150, 500, 1000], [40, 25, 80], [90], [85, 130], [330, 200, 500]] {
            let level = DrinkLevel(sizes: sizes.map { DrinkSize(key: "cup", ml: $0) })
            #expect(level.sizes == sizes.sorted() && level.stops == level.stops.sorted() && level.stops.count >= 3)
            for ml in sizes {
                let place = level.place(of: ml)
                #expect(place > 0 && place <= 1 && level.ml(at: place) == ml)
                #expect(level.pulled(to: place + 0.02).click == ml)
            }
        }
    }

    @Test("Pulling up is never less, the ends hold, and between two sizes the amounts are round")
    func pulling() {
        let level = DrinkLevel(sizes: [DrinkSize(key: "glass", ml: 250), DrinkSize(key: "small", ml: 150), DrinkSize(key: "large", ml: 1000)])
        let all = stride(from: -0.2, through: 1.2, by: 0.01).map { level.ml(at: $0) }
        #expect(zip(all, all.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(all.first == level.stops.first && all.last == level.stops.last)
        #expect(all.allSatisfy { $0 % 5 == 0 })
        #expect(level.place(of: 1) == 0 && level.place(of: 9000) == 1)
        #expect(level.pulled(to: 0.5 * (level.place(of: 250) + level.place(of: 1000))).click == nil)
    }

    @Test("Their own 330 has its place too, also above the largest size")
    func unusual() {
        let level = DrinkLevel(sizes: [DrinkSize(key: "glass", ml: 250), DrinkSize(key: "small", ml: 150), DrinkSize(key: "bottle", ml: 500)], ml: 750)
        #expect(level.ml(at: level.place(of: 750)) == 750 && level.ml(at: level.place(of: 330)) == 330)
    }

    @Test("VoiceOver's steps pass every size and stop at the ends")
    func steps() {
        let level = DrinkLevel(sizes: [DrinkSize(key: "shot", ml: 40), DrinkSize(key: "ristretto", ml: 25), DrinkSize(key: "double", ml: 80)])
        var ml = level.stops[0], seen: Set<Int> = [ml]
        for _ in 0..<20 { ml = level.step(ml, up: true); seen.insert(ml) }
        #expect(ml == level.stops.last && seen.isSuperset(of: [25, 40, 80]))
        for _ in 0..<20 { ml = level.step(ml, up: false) }
        #expect(ml == level.stops.first)
    }

    @Test("The slider covers the drink's day, from four up to now or to four the next morning, in steps of five minutes")
    func hours() {
        let first = DrinkHour.first, last = DrinkHour.last(today: true, now: 1042)
        #expect(DrinkHour.minute(at: 1.3, first: first, last: last) == 1042 && DrinkHour.minute(at: -1, first: first, last: last) == 240)
        #expect(DrinkHour.minute(at: 0.5, first: first, last: last) % 5 == 0)
        #expect(abs(DrinkHour.place(DrinkHour.minute(at: 0.4, first: first, last: last), first: first, last: last) - 0.4) < 0.01)
        #expect(DrinkHour.last(today: true, now: 1464) == 1464 && DrinkHour.last(today: false, now: 600) == 1675 && DrinkHour.place(5, first: 5, last: 5) == 1)
    }

    // MARK: The pictures

    @Test("Between two pictures the upper one comes in, and the surface follows")
    func pictures() throws {
        let look = DrinkLooks.Look(aspect: 0.8, top: 0.1, base: 0.8, half: 0.2, height: 230, handled: false, ground: [],
                                   pictures: [.init(file: "a", place: 0, surface: 0.7), .init(file: "b", place: 0.5, surface: 0.5), .init(file: "c", place: 1, surface: 0.2)])
        let quarter = try #require(look.around(0.25))
        #expect(quarter.low.file == "a" && quarter.high?.file == "b" && quarter.share == 0.5)
        #expect(look.around(0)?.high == nil && look.around(0.5)?.low.file == "b" && look.around(0.5)?.high == nil && look.around(2)?.low.file == "c")
        #expect(abs(look.surface(0.25) - 0.6) < 0.0001 && look.surface(1) == 0.2)
        let one = DrinkLooks.Look(aspect: 0.8, top: 0.1, base: 0.8, half: 0.2, height: 230, handled: false, ground: [], pictures: [.init(file: "a", place: 0.6, surface: 0.4)])
        #expect(one.surface(0.1) > one.surface(0.9) && one.surface(1) > one.top)
    }

    @Test("One picture at a time, whatever the level: the nearest, and the handle rests at the surface that is seen")
    func onePicture() {
        let steps = 8
        let look = DrinkLooks.Look(aspect: 0.8, top: 0.1, base: 0.8, half: 0.2, height: 230, handled: false, ground: [],
                                   pictures: (0..<steps).map { .init(file: "\($0)", place: Double($0) / Double(steps - 1), surface: 0.7 - 0.06 * Double($0)) })
        for place in stride(from: -0.1, through: 1.1, by: 0.01) {
            let one = look.nearest(place)
            #expect(one != nil && abs((one?.place ?? 9) - min(1, max(0, place))) <= 0.5 / Double(steps - 1) + 0.0001, "\(place)")
            #expect(look.surface(look.rest(place)) == one?.surface, "\(place)")
        }
        // Not all are read yet: the nearest of those that are.
        #expect(look.nearest(0.9) { $0.file == "1" || $0.file == "4" }?.file == "4" && look.nearest(0.5) { _ in false } == nil)
        let gourd = DrinkLooks.Look(aspect: 1, top: 0.2, base: 0.8, half: 0.2, height: 200, handled: false, ground: [], pictures: [.init(file: "a", place: 0.6, surface: 0.3)])
        #expect(gourd.nearest(0.1)?.file == "a" && gourd.rest(0.1) == 0.1)
    }

    @Test("A gourd shows no level: nothing points at a surface, whatever the amount")
    func opaque() {
        let gourd = DrinkLooks.Look(aspect: 1, top: 0.2, base: 0.8, half: 0.2, height: 200, handled: false, ground: [], pictures: [.init(file: "a", place: 0.6, surface: 0.3)], opaque: true)
        #expect(!gourd.seesLevel && gourd.surface(0) == 0.5 && gourd.surface(1) == 0.5 && gourd.around(0.2)?.low.file == "a")
    }

    @Test("A shot takes the name one writes; a dark one stands amber, and only a shot")
    func naming() {
        #expect(DrinkNaming.clean("  Tequila \n") == "Tequila" && DrinkNaming.clean("  ") == nil && DrinkNaming.clean(String(repeating: "a", count: 90))?.count == 60)
        for name in ["Rhum brun", "WHISKY", "Jägermeister", "Cognac XO", "ron"] { #expect(DrinkNaming.isDark(name), "\(name)") }
        for name in ["Tequila", "Vodka", "Grappa", "Baron vert", nil] { #expect(!DrinkNaming.isDark(name), "\(name ?? "")") }
        #expect(DrinkNaming.lookKey("shot", name: "Rhum") == "shot_dark" && DrinkNaming.lookKey("shot", name: nil) == "shot" && DrinkNaming.lookKey("cocktail", name: "Rhum") == "cocktail")
    }

    @Test("Words: one is named, more are counted")
    func words() {
        #expect(DrinkWords.added("Espresso", 1).contains("Espresso") && DrinkWords.added("Espresso", 2).contains("2") && !DrinkWords.added("Espresso", 2).contains("Espresso"))
        #expect(DrinkWords.protein(6.4).contains("6"))
    }

    @Test("A drink newer than the app takes its group's look, their own the plain one")
    func fallback() {
        let look = DrinkLooks.Look(aspect: 1, top: 0, base: 1, half: 0, height: 1, handled: false, ground: [], pictures: [])
        let looks = DrinkLooks(looks: ["glass": look, "cup": look], keys: ["espresso": "cup", "lost": "nowhere"], groups: ["coffee": "cup", "own": "glass"])
        #expect(looks.name(key: "espresso", group: .coffee) == "cup" && looks.name(key: "new", group: .coffee) == "cup")
        #expect(looks.name(key: "lost", group: .water) == "glass" && looks.name(key: nil, group: nil) == "glass")
    }
}

/// The whole list as the database has it (20261223122000, 20261223160000, 20261224180000, 20261224190000, 20261224200000): key, percent of alcohol.
enum DrinkListFixture {
    static let plain = ["water", "sparkling_water", "espresso", "cafe_creme", "americano", "cappuccino", "flat_white", "latte", "macchiato", "cortado", "latte_macchiato", "mocha",
                        "filter_coffee", "instant_coffee", "decaf_coffee", "iced_latte", "iced_americano", "cold_brew", "iced_coffee", "mate", "black_tea", "green_tea", "matcha",
                        "matcha_latte", "herbal_tea", "iced_tea", "energy_drink", "energy_drink_zero", "cola", "cola_zero", "soft_drink", "orange_soda", "syrup", "tonic", "virgin_mojito", "orange_juice",
                        "apple_juice", "fruit_juice", "juice_spritzer", "vegetable_juice", "smoothie", "milk", "oat_drink", "soy_drink", "almond_drink", "hot_chocolate", "sports_drink",
                        "coconut_water", "kombucha"]
    static let alcohol: [String: Double] = ["beer": 5, "beer_free": 0.4, "shandy": 1.6, "red_wine": 13.5, "white_wine": 12.5, "rose_wine": 11.8, "sparkling_wine": 11.5, "wine_spritzer": 6.5,
                                            "cider": 4, "spritz": 9.4, "gin_tonic": 10, "mojito": 9, "moscow_mule": 10.3, "margarita": 32.9, "negroni": 26.7, "espresso_martini": 19.1,
                                            "cocktail": 12.5, "aperitif_wine": 15, "whisky": 40, "vodka": 40, "spirits": 40,
                                            "whisky_sour": 15, "pisco_sour": 17.1, "shot": 40, "tequila": 40, "rum": 40, "gin": 40,
                                            "old_fashioned": 36, "pina_colada": 15.4, "cosmopolitan": 22, "caipirinha": 24, "hugo": 9.3, "bloody_mary": 12, "b52": 24.3,
                                            "baby_guinness": 16.3, "kamikaze": 26.7, "lemon_drop": 30.8]
}

@Suite("What a drink does for the body's water")
struct DrinkHydrationTests {
    @Test("Every drink of the list has its state")
    func whole() {
        for key in DrinkListFixture.plain { #expect(DrinkHydration.of(key: key, percent: 0) == (key == "milk" ? .longer : .like), "\(key)") }
        let expected: [DrinkHydration: Set<String>] = [
            .like: ["beer", "beer_free", "shandy", "cider", "wine_spritzer"],
            .less: ["red_wine", "white_wine", "rose_wine", "sparkling_wine", "spritz", "gin_tonic", "mojito", "moscow_mule", "margarita", "negroni", "espresso_martini", "cocktail", "aperitif_wine",
                    "whisky_sour", "pisco_sour", "pina_colada", "cosmopolitan", "caipirinha", "hugo", "bloody_mary", "b52", "baby_guinness", "kamikaze", "lemon_drop"],
            .dehydrates: ["whisky", "vodka", "spirits", "shot", "tequila", "rum", "gin", "old_fashioned"],
        ]
        for (state, keys) in expected {
            #expect(Set(DrinkListFixture.alcohol.filter { DrinkHydration.of(key: $0.key, percent: $0.value) == state }.keys) == keys)
        }
    }

    @Test("“Dehydrates” is said only where more goes than the drink brings")
    func balance() {
        for (key, percent) in DrinkListFixture.alcohol {
            let state = DrinkHydration.of(key: key, percent: percent), left = DrinkHydration.balance(ml: 100, percent: percent)
            if state == .dehydrates { #expect(left < 0, "\(key)") }
            if state == .like || state == .less { #expect(left > -5, "\(key)") }
        }
        // The trial's own glass: 108 ml at 35 percent brought 70 ml and took 81 out in the first hour.
        #expect(abs(DrinkHydration.balance(ml: 108.6, percent: 35) + 10.4) < 0.5)
        #expect(DrinkHydration.balance(ml: 200, percent: 0) == 200)
    }

    @Test("Nothing is claimed about a drink nobody knows")
    func unknown() {
        #expect(DrinkHydration.of(key: nil, percent: nil) == nil && DrinkHydration.of(key: "new_one", percent: nil) == nil)
        #expect(DrinkHydration.of(key: "oral_rehydration", percent: nil) == .longer)
    }

    @Test("The day's total leaves out wine and anything stronger, whatever its name")
    func total() {
        func drink(_ ml: Int, _ percent: Double?) -> Drink {
            Drink(id: "\(ml)", key: nil, label: "x", nameEn: nil, nameFr: nil, group: nil, ml: ml, takenAt: .distantPast, caffeineMg: nil, sugarG: nil, alcoholG: percent.map { $0 * Double(ml) / 100 * 0.789 })
        }
        #expect(DrinkHydration.total([drink(250, 0), drink(330, 5), drink(125, 13.5), drink(40, 40), drink(200, nil)]) == 780)
        #expect(DrinkHydration.total([]) == 0)
    }
}

@Suite("The drinks' pictures in the app")
struct DrinkLooksBundleTests {
    @Test("Every drink of the list has a look, and every picture is there, lowest level first")
    func bundled() {
        let looks = DrinkLooks.bundled
        #expect(!looks.looks.isEmpty)
        for key in DrinkListFixture.plain + Array(DrinkListFixture.alcohol.keys) { #expect(looks.keys[key].map { looks.looks[$0] != nil } == true, "\(key)") }
        for group in DrinkGroup.allCases { #expect(looks.look(key: "newer", group: group) != nil, "\(group)") }
        for (name, look) in looks.looks {
            #expect(!look.pictures.isEmpty && look.ground.count == 3 && look.base > look.top, "\(name)")
            #expect(zip(look.pictures, look.pictures.dropFirst()).allSatisfy { $0.place < $1.place && $0.surface > $1.surface }, "\(name)")
            for picture in look.pictures { #expect(Bundle.main.path(forResource: picture.file, ofType: "webp") != nil, "\(picture.file)") }
        }
    }

    @Test("No straw and no slice of orange stands in the words over the stage, on a small phone or a large one")
    func room() {
        let looks = DrinkLooks.bundled
        for size in [CGSize(width: 375, height: 168), CGSize(width: 402, height: 299), CGSize(width: 440, height: 380)] {
            let scene = DrinkScene(size: size)
            for (name, look) in looks.looks {
                let spot = scene.spot(0, look: look)
                #expect(look.crown != nil && spot.y + spot.height * CGFloat((look.crown ?? 0) - 0.5) >= 0, "\(name)")
                #expect(spot.y + spot.height * CGFloat(look.base - 0.5) <= size.height, "\(name)")
            }
        }
    }

    @Test("Every drink of the list, in every size, is one picture whose surface is where the amount says")
    func atRest() {
        let looks = DrinkLooks.bundled
        #expect(ShowcaseDrinkList.kinds.count == 86)
        for kind in ShowcaseDrinkList.kinds {
            guard let look = looks.look(key: kind.key, group: kind.group) else { Issue.record("no look: \(kind.key)"); continue }
            let level = DrinkLevel(sizes: kind.sizes)
            for ml in level.sizes {
                let place = level.place(of: ml)
                let half: Double = look.pictures.count > 1 ? 0.5 / Double(look.pictures.count - 1) : 1
                #expect(abs((look.nearest(place)?.place ?? 9) - place) <= half + 0.0001, "\(kind.key) \(ml)")
            }
        }
    }
}
