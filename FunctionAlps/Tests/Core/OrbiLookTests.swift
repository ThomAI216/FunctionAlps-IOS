import Foundation
import Testing
@testable import FunctionAlps

/// Orbi's page (docs/orbi.md, "The page"): white words that read on every ground, what he hears while they talk, what he offers when he opens, and
/// how a conversation is laid out.
@Suite("Orbi's page: its colours")
struct OrbiColoursTests {
    private let white = SignalRGB(r: 1, g: 1, b: 1)

    @Test("White words read on the ground of every kind of card")
    func cards() {
        for tone in OrbiTone.allCases {
            let g = tone.ground
            for color in [g.from, g.through, g.to] { #expect(MealInk.contrast(white, color) >= 4.5, "\(tone)") }
            // Words end where the light of the drawing's corner is half gone.
            #expect(MealInk.contrast(white, g.through.mixed(with: g.light, g.lightShare / 2)) >= 4.5, "\(tone) light \(MealInk.contrast(white, g.through.mixed(with: g.light, g.lightShare / 2)))")
            #expect(MealInk.contrast(white, g.through.mixed(with: g.under, g.underShare)) >= 4.5, "\(tone) under \(MealInk.contrast(white, g.through.mixed(with: g.under, g.underShare)))")
        }
    }

    /// What Home's ground is painted with at one hour, and its strongest shade by day or light by night (`LivingGroundTests`).
    private func grounds(_ hour: Double) -> [SignalRGB] {
        let sky = LivingSky.at(hour)
        return [sky.deep, sky.middle, sky.low]
    }

    @Test("On Home's ground the words he understood read as large words, and his drawings are seen, at every hour")
    func onHome() {
        for hour in stride(from: 0.0, to: 24, by: 0.25) {
            let dark = LivingHour.isDark(hour)
            for tone in OrbiTone.allCases {
                for ground in grounds(hour) {
                    #expect(MealInk.contrast(tone.word(dark: dark), ground) >= 4.5, "\(tone) \(hour)")
                    #expect(MealInk.contrast(tone.tint(dark: dark), ground) >= 3, "\(tone) \(hour)")
                }
            }
        }
    }

    @Test("A stroke for each kind, all six for a check-in, one quiet one for a turn that did nothing")
    func strokes() {
        #expect(OrbiTone.marks(kinds: ["drink", "workout", "drink"], dark: true) == [OrbiTone.drink.mark, OrbiTone.move.mark])
        #expect(OrbiTone.marks(kinds: ["checkin"], dark: true).count == 6)
        #expect(OrbiTone.marks(kinds: [], dark: false).count == 1 && OrbiTone.marks(kinds: ["levitate"], dark: true).count == 1)
    }
}

@Suite("Orbi's page: what he hears")
struct OrbiEarTests {
    private func heard(_ words: String, french: Bool) -> [(String, OrbiEar.Kind)] {
        OrbiEar.marks(in: words, french: french).map { (String(words[$0.range]), $0.kind) }
    }

    @Test("Foods take the meal's colour, accents, apostrophes and commas left where they are")
    func meal() {
        let found = heard("J’ai mangé un saumon, avec du riz et des Œufs", french: true)
        #expect(found.map(\.0) == ["saumon", "riz", "Œufs"])
        #expect(found.allSatisfy { $0.1 == .meal })
    }

    @Test("Several things in one breath, each its kind, in their order")
    func several() {
        let marks = OrbiEar.marks(in: "Deux cafés, une marche de 20 minutes et j'ai bien dormi", french: true)
        #expect(OrbiEar.kinds(marks) == [.drink, .move, .signal(.sleep)])
        #expect(OrbiEar.kinds(OrbiEar.marks(in: "Two coffees, a walk and I slept well", french: false)) == [.drink, .move, .signal(.sleep)])
    }

    @Test("The small words that say how belong to it")
    func signals() {
        let found = heard("J'ai bien dormi, je suis en forme, de bonne humeur", french: true)
        #expect(found.map(\.0) == ["bien dormi", "en forme", "de bonne humeur"])
        #expect(OrbiEar.signals(OrbiEar.marks(in: "J'ai bien dormi, je suis en forme, de bonne humeur", french: true)) == [.sleep, .energy, .mood])
    }

    @Test("Words about nothing he knows stay white; the French tea is no English article")
    func nothing() {
        #expect(heard("the day was long and the train was late", french: false).isEmpty)
        #expect(heard("un thé vert", french: true).map(\.0) == ["thé"])
        #expect(OrbiEar.marks(in: "", french: true).isEmpty)
    }
}

@Suite("Orbi's page: the opening")
struct OrbiOpeningTests {
    @Test("Four things at most, those of the page first, none twice, at any hour")
    func tries() {
        for hour in stride(from: 0.0, to: 24, by: 0.5) {
            for page in ["home", "food", "workouts", "trends", "messages", "library", "day", "recipes", "settings"] {
                let tries = OrbiOpening.tries(hour: hour, page: page)
                #expect(tries.count == OrbiOpening.most && Set(tries).count == tries.count, "\(hour) \(page)")
            }
        }
        #expect(OrbiOpening.tries(hour: 12, page: "home") == [.meal, .menu, .short, .dip])
        #expect(OrbiOpening.tries(hour: 12, page: "workouts").first == .short)
        #expect(OrbiOpening.tries(hour: 12, page: "food").prefix(2) == [.cook, .meal])
    }

    @Test("The greeting has two lines, and does without a name")
    func greeting() {
        #expect(OrbiOpening.greeting(hour: 11.5, name: "Léa").contains("Léa.\n"))
        #expect(!OrbiOpening.greeting(hour: 11.5, name: " ").contains(","))
        #expect(OrbiOpening.greeting(hour: 9, name: nil) != OrbiOpening.greeting(hour: 21, name: nil))
    }
}

@Suite("Orbi's page: the cards")
struct OrbiCardLogicTests {
    @Test("A turn is what was said, his sentence, then its cards; a dish taken from a menu puts the menu away")
    func exchanges() {
        var talk = OrbiConversation()
        talk.said("two teas")
        _ = talk.received(OrbiReply(say: "Noted.", acts: [OrbiAct(type: .drink, id: "tea", count: 2)]))
        talk.said("this menu")
        let menu = OrbiMenu(picks: [], dishes: [], nothingNoted: true)
        _ = talk.received(OrbiReply(say: "Here.", acts: [OrbiAct(type: .menu)]))
        talk.set("c2", state: .done, result: .menu(menu))
        #expect(talk.exchanges.map(\.said) == ["two teas", "this menu"])
        #expect(talk.exchanges.map { $0.words?.say } == ["Noted.", "Here."])
        #expect(talk.exchanges.map { $0.cards.map(\.ref) } == [["c1"], ["c2"]])
        #expect(!talk.card("c2").map(talk.gaveWay)!)
        _ = talk.received(OrbiReply(acts: [OrbiAct(type: .meal, words: "trout")]))
        #expect(talk.card("c2").map(talk.gaveWay)! && !talk.card("c1").map(talk.gaveWay)!)
        #expect(talk.exchanges.count == 2 && talk.exchanges[1].cards.map(\.ref) == ["c2", "c3"])
    }

    @Test("A photo waits to be named until it is, and no longer")
    func seen() {
        var talk = OrbiConversation()
        talk.said("Photo")
        _ = talk.received(OrbiReply(acts: [OrbiAct(type: .seen)]))
        talk.set("c1", state: .done, result: .seen(OrbiSeen(of: .menu)))
        #expect(talk.exchanges.last?.seen?.ref == "c1")
        talk.set("c1", state: .declined)
        #expect(talk.exchanges.last?.seen == nil)
    }

    @Test("Sets, repetitions and seconds of a shorter session")
    func blocks() {
        func block(_ mode: String, reps: Int? = nil, work: Int? = nil, sets: Int) -> String {
            OrbiCardWords.block(OrbiShortSession.Block(id: "a", name: "a", nameFr: nil, mode: mode, reps: reps, workSec: work, sets: sets, fullSets: 4))
        }
        #expect(block("reps", reps: 8, sets: 3) == "3 × 8" && block("reps", reps: 10, sets: 1) == "10")
        #expect(block("time", work: 40, sets: 3) == "3 × 40 s" && block("time", work: 180, sets: 1).hasPrefix("3"))
    }

    @Test("A dish shows only the signs its marks speak of")
    func signs() {
        #expect(OrbiCardWords.signs(["protein", "vegetables", "carbs_before", "carbs_after", "rich"]) == [.protein, .plants, .carbs])
        #expect(OrbiCardWords.signs(["light_evening", "fried"]).isEmpty)
    }

    @Test("The day's line: general, with the member's hours on it and now among them")
    func rhythm() {
        let dots = OrbiRhythm.dots([.init(kind: "meal", at: "12:35", name: "Lunch"), .init(kind: "wake", at: "06:50"), .init(kind: "caffeine", at: "08:40", name: "Coffee"), .init(kind: "meal", at: "soon")])
        #expect(dots.map(\.words) == ["Coffee, 08:40", "Lunch, 12:35"])
        #expect(OrbiRhythm.place(OrbiRhythm.start) == 0 && OrbiRhythm.place(30) == 1)
        // Up in the morning, a dip, up again.
        #expect(OrbiRhythm.height(10.6) > OrbiRhythm.height(15) && OrbiRhythm.height(18.6) > OrbiRhythm.height(15))
        let labels = OrbiRhythm.labels(now: 15.17)
        #expect(labels.filter(\.now).map(\.words) == ["15:10"] && labels.allSatisfy { $0.now || abs($0.hour - 15.17) >= 1.8 })
        #expect(OrbiRhythm.labels(now: 23.5).filter(\.now).isEmpty)
    }

    @Test("The last 24 hours: today without a name, the evening before with one, what came of it in words")
    func dayPage() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Zurich"))
        let now = Date(timeIntervalSince1970: 1_798_020_000)
        func entry(_ hours: Double, _ done: [OrbiLog.Done], said: String? = "x", photo: String? = nil) -> OrbiLog.Entry {
            OrbiLog.Entry(id: UUID(), at: now.addingTimeInterval(-hours * 3600), said: said, photo: photo, reply: "An answer.", done: done)
        }
        let start = calendar.startOfDay(for: now), today = now.timeIntervalSince(start) / 3600
        let parts = OrbiDayPage.parts([entry(0, []), entry(today + 1, [])], now: now, calendar: calendar)
        #expect(parts.map(\.entries.count) == [1, 1] && parts[0].title == nil && parts[1].title != nil)
        #expect(OrbiDayPage.became(entry(0, [OrbiLog.Done(kind: "drink", title: "Tea"), OrbiLog.Done(kind: "workout", title: "Walk")])) == "Tea, Walk")
        #expect(OrbiDayPage.became(entry(0, [])) == "An answer.")
        #expect(OrbiDayPage.said(entry(0, [], said: nil, photo: "menu")).contains(OrbiTitles.subject(.menu).lowercased()))
    }
}

@Suite("Orbi's page: the shopping list")
struct OrbiShoppingTests {
    @Test("A proposal: his amounts, their own things to remove, what they took off to put back, what is at home only said")
    func proposal() {
        let ask = OrbiShopAsk(recipes: ["soup"], people: 3, day: "2026-12-24")
        let shop = OrbiShopList(
            ask: ask, recipes: [.init(id: "soup", title: "Soup", date: "2026-12-24", slot: "dish", portions: 3, toAdd: 3, planned: false)],
            aisles: [.init(code: "produce", label: "Vegetables", items: [.init(id: "f1", name: "Carrots", qty: 450, unit: "g", approxPieces: 5, chf: 1.4), .init(id: "f2", name: "Beans", buyCount: 2, buyLabel: "tin")])],
            own: [.init(name: "Dish soap")], atHome: ["Salt"], dropped: [.init(id: "f3", name: "Rice")], totalChf: 4.2, notFound: [])
        let list = OrbiShopping(shop)
        #expect(list.stage == .proposed && list.people == 3 && list.total == 4.2 && list.dishes.map(\.id) == ["soup"])
        #expect(list.lines.map(\.name) == ["Carrots", "Beans", "Dish soap", "Rice", "Salt"] && list.toBuy.count == 3)
        #expect(list.lines[0].amount.hasPrefix("450 g") && list.lines[1].amount == "2 × tin" && list.lines[2].amount.isEmpty)
        #expect(list.lines.map(\.removable) == [false, false, true, false, false])
        #expect(list.lines[3].id == "f3" && list.lines[4].id == OrbiShopping.homeId + "Salt")
        #expect(OrbiShopping(shop, proposed: false).stage == .list)
    }

    @Test("The week's list: ticked, at home, own lines, names in their language; a food of a dish is never removed")
    func week() {
        func item(_ id: String, checked: Bool = false, have: Bool = false) -> GroceryItem {
            GroceryItem(foodItemId: id, name: id, qty: 200, unit: "g", buyCount: nil, buyUnit: nil, buyLabel: nil, approxPieces: nil, staple: false, toTaste: false, approx: false, excluded: false,
                        uses: [], insteadOf: [], checked: checked, have: have)
        }
        var week = GroceryList(planId: "p", periodStart: nil, periodEnd: nil, aisles: [GroceryAisle(code: "v", label: "Vegetables", items: [item("a"), item("b", checked: true), item("c", have: true)])],
                               custom: [GroceryCustomItem(id: "o", label: "Candles", qtyText: "2", aisleCode: nil, checked: false)])
        week.loose = [GroceryLooseItem(id: "l1", label: "Soap", recipe: OrbiOwnList.title(french: false, day: "24 Dec"), qtyText: nil, checked: false),
                      GroceryLooseItem(id: "l2", label: "Lasagne sheets", recipe: "Lasagne", qtyText: "250 g", checked: false)]
        let list = OrbiShopping(list: week, names: ["a": "Carottes"])
        #expect(list.lines.map(\.state) == [.toBuy, .inBasket, .atHome, .toBuy, .toBuy, .toBuy])
        #expect(list.lines.map(\.removable) == [false, false, false, true, true, false] && list.lines[0].name == "Carottes")
        #expect(list.aisles.map(\.title) == ["Vegetables", OrbiShopping.ownAisle] && list.basket.count == 1)
        #expect(list.lines[0].amount == "200 g" && list.total == nil && list.lines[4].target == .loose("l1"))
    }
}
