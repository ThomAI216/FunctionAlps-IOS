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
    private func suggestion(_ id: String, missing: [String]) -> RecipeSuggestion {
        RecipeSuggestion(id: id, title: id, imagePath: nil, prepMinutes: 10, cookMinutes: 5, servings: 4, tags: [], kcal: nil, proteinG: nil, carbsG: nil, fatG: nil, fiberG: nil,
                         nutrientAmount: nil, atHome: nil, needed: nil, missing: missing, chfPerPortion: nil, favourite: false)
    }

    private func recipe(_ id: String, servings: Double, _ foods: [(String, Double, String?)]) -> RecipeCard {
        RecipeCard(id: id, title: id, bodyMd: "", steps: [], whyLine: nil, description: nil, servings: servings, prepMinutes: nil, cookMinutes: nil, yieldText: nil, variantKind: nil,
                   ingredients: foods.enumerated().map { RecipeIngredient(id: "\($0)", rawText: $1.0, qty: $1.1, unitCode: $1.2, isToTaste: false, isOptional: false, prepNote: nil) }, nutrition: nil)
    }

    private var list: OrbiShopping {
        let soup = OrbiRecipe(card: suggestion("soup", missing: ["Carrots", "Lemon"]), uses: ["Lentils"]), stew = OrbiRecipe(card: suggestion("stew", missing: ["Carrots"]))
        return OrbiShopping(recipes: [soup, stew], cards: ["soup": recipe("soup", servings: 4, [("Carrots", 400, "g"), ("Lemon", 1, nil), ("Red lentils", 200, "g")]),
                                                          "stew": recipe("stew", servings: 2, [("Carrots", 100, "g")])], people: 2)
    }

    @Test("From recipes: a food asked for twice is one line, amounts for so many people, what is there crossed")
    func fromRecipes() throws {
        var list = list
        #expect(list.stage == .proposed && list.dishes.map(\.id) == ["soup", "stew"])
        #expect(list.lines.map(\.name) == ["Carrots", "Lemon", "Lentils"])
        #expect(list.toBuy.map(\.name) == ["Carrots", "Lemon"] && list.lines[2].state == .atHome)
        // 100 g and 50 g for one, for two; half a lemon is one lemon.
        #expect(list.amount(list.lines[0]) == "300 g" && list.amount(list.lines[1]) == "1")
        list.setPeople(8)
        #expect(list.amount(list.lines[0]) == "1.2 kg" || list.amount(list.lines[0]) == "1,2 kg")
        #expect(list.amount(list.lines[1]) == "2")
        list.setPeople(99)
        #expect(list.people == 12)
    }

    @Test("A tick says it is at home on a proposal, and in the basket on the list")
    func ticks() {
        var draft = list
        draft.tick(draft.lines[0].id)
        #expect(draft.lines[0].state == .atHome)
        draft.tick(draft.lines[0].id)
        #expect(draft.lines[0].state == .toBuy)
        var week = OrbiShopping(stage: .list, lines: [OrbiShopping.Line(id: "a", name: "Milk"), OrbiShopping.Line(id: "b", name: "Eggs", state: .atHome)])
        week.tick("a")
        #expect(week.basket.map(\.name) == ["Milk"] && week.left.flatMap(\.lines).map(\.name) == ["Eggs"])
    }

    @Test("A line is added once, and removed")
    func own() {
        var list = list
        list.add("2 yogurts")
        list.add("carrots")
        #expect(list.lines.count == 4 && list.lines.last?.removable == true)
        list.remove(list.lines[3].id)
        #expect(list.lines.count == 3)
    }

    @Test("The week's list: ticked, at home, own lines; a food of the plan is never removed")
    func week() {
        func item(_ id: String, checked: Bool = false, have: Bool = false) -> GroceryItem {
            GroceryItem(foodItemId: id, name: id, qty: 200, unit: "g", buyCount: nil, buyUnit: nil, buyLabel: nil, approxPieces: nil, staple: false, toTaste: false, approx: false, excluded: false,
                        uses: [], insteadOf: [], checked: checked, have: have)
        }
        let list = OrbiShopping(list: GroceryList(planId: "p", periodStart: nil, periodEnd: nil, aisles: [GroceryAisle(code: "v", label: "Vegetables", items: [item("a"), item("b", checked: true), item("c", have: true)])],
                                                  custom: [GroceryCustomItem(id: "o", label: "Candles", qtyText: "2", aisleCode: nil, checked: false)]))
        #expect(list.lines.map(\.state) == [.toBuy, .inBasket, .atHome, .toBuy])
        #expect(list.lines.map(\.removable) == [false, false, false, true])
        #expect(list.aisles.map(\.title) == ["Vegetables", OrbiShopping.ownAisle])
        #expect(list.amount(list.lines[0]) == "200 g" && list.total == nil)
    }

    @Test("About what it costs: only when enough of it has a price, and for so many people")
    func price() {
        var list = OrbiShopping(stage: .proposed, lines: [OrbiShopping.Line(id: "a", name: "a", chf: 4, scales: true), OrbiShopping.Line(id: "b", name: "b", chf: 2), OrbiShopping.Line(id: "c", name: "c")], people: 2)
        #expect(list.total == 6)
        list.setPeople(4)
        #expect(list.total == 10)
        list.remove("a")
        #expect(list.total == 2)
        list.remove("b")
        #expect(list.total == nil)
    }
}
