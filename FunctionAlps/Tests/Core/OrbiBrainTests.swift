import Foundation
import Testing
@testable import FunctionAlps

private func reply(_ acts: String) throws -> OrbiReply {
    try JSON.decode(OrbiReply.self, from: Data(#"{"say":"Here.","ask":null,"acts":[\#(acts)],"fixed":null,"referral":false,"looked":["recipes","budget"]}"#.utf8))
}

private let recipe = #"{"id":"r1","title":"Bean chili","image_path":null,"prep_minutes":10,"cook_minutes":15,"servings":2,"tags":["dinner"],"kcal":null,"protein_g":35,"carbs_g":45,"fat_g":18,"fiber_g":8,"nutrient_amount":null,"at_home":6,"needed":7,"missing":["Lime"],"chf_per_portion":2.9,"favourite":false,"uses":["Haricots rouges"],"reasons":["at_home","budget"],"why":"Environ 2.90 CHF la portion.","plan":{"slot_id":"s1","date":"2026-12-21","recipe_id":"r0","title":"Lentil soup"}}"#

@Suite("Orbi's newer acts, as the server sends them")
struct OrbiPayloadTests {
    @Test("Recipes from the kitchen: the card, what goes in it, why, and the planned meal it may replace")
    func kitchen() throws {
        let read = try reply(#"{"type":"kitchen","slot":"dinner","date":"2026-12-21","portions":2,"budget":{"weekly_chf":140,"estimate_chf":null,"spent_chf":62},"recipes":[\#(recipe)]}"#)
        guard case .kitchen(let kitchen) = read.acts.first?.payload else { Issue.record("no kitchen"); return }
        let first = try #require(kitchen.recipes.first)
        #expect(first.card.totalMinutes == 25 && first.missing == ["Lime"] && first.uses == ["Haricots rouges"])
        #expect(first.plan == OrbiPlanOffer(slotId: "s1", date: "2026-12-21", recipeId: "r0", title: "Lentil soup"))
        #expect(kitchen.budget?.spentChf == 62 && kitchen.budget?.estimateChf == nil && kitchen.portions == 2)
        #expect(read.looked == ["recipes", "budget"])
    }

    @Test("Pantry, list, money, days, answer, photo, menu")
    func others() throws {
        let read = try reply(#"""
        {"type":"pantry","add":[{"name":"œufs","en":"eggs","qty":"6"}],"remove":[{"id":"i1","name":"Lait"}]},{"type":"groceries","add":[{"name":"lait","qty":"1 l"}]},
        {"type":"spent","chf":84.5,"label":"Migros"},{"type":"day_change","kind":"guests","from":"2026-12-26","to":"2026-12-26","people":6},
        {"type":"answer","words":"Most people slow down then.","articles":["light"],"moments":[{"kind":"caffeine","at":"08:40","name":"Espresso"}]},
        {"type":"seen","of":"fridge"},{"type":"seen","of":"passport"},
        {"type":"menu","picks":[{"name":"Truite","price":"28.-","fit":"best","marks":["protein"],"avoid":false,"why":"Un bon apport en protéines."}],"dishes":[],"nothing_noted":true}
        """#)
        #expect(read.acts.map(\.type) == [.pantry, .groceries, .spent, .dayChange, .answer, .seen, .seen, .menu])
        #expect(read.acts[0].payload == .pantry(OrbiPantryChange(add: [OrbiFood(name: "œufs", qty: "6")], remove: [.init(id: "i1", name: "Lait")])))
        #expect(read.acts[2].payload == .spent(OrbiSpent(chf: 84.5, label: "Migros")))
        #expect(read.acts[3].payload == .days(OrbiDays(kind: .guests, from: "2026-12-26", to: "2026-12-26", at: nil, people: 6)))
        #expect(read.acts[5].payload == .seen(OrbiSeen(of: .fridge)) && read.acts[6].payload == .seen(OrbiSeen(of: .other)))
        guard case .menu(let menu) = read.acts[7].payload else { Issue.record("no menu"); return }
        #expect(menu.picks.first?.dish.fit == .best && menu.nothingNoted == true)
    }

    @Test("An act whose content cannot be read is skipped, never the reply")
    func broken() throws {
        let read = try reply(#"{"type":"kitchen","slot":"dinner"},{"type":"day_change","kind":"wedding","from":"2026-12-26","to":"2026-12-26"},{"type":"spent"},{"type":"meal","words":"soup"}"#)
        #expect(read.acts.map(\.type) == [.meal])
    }

    @Test("The request says which acts this build knows, and carries a photo and a kitchen's foods under the server's names")
    func request() throws {
        var request = OrbiRequest(text: "hi", locale: "fr", timeZone: "Europe/Zurich", page: "home", menu: nil, history: [], drinks: [], actions: [], supplements: [], recent: [])
        request.image = "abc"
        request.photoOf = "menu"
        request.kitchenSeen = [OrbiKitchenFood(name: "Courgettes", foodItemId: "f1")]
        let url = try #require(URL(string: "https://example.test"))
        let body = try #require(HTTPRequest.json(.post, url, body: request).body)
        let sent = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(sent["acts_version"] as? Int == 4 && sent["photo_of"] as? String == "menu" && sent["image"] as? String == "abc")
        let foods = try #require(sent["kitchen_seen"] as? [[String: Any]])
        #expect(foods.first?["food_item_id"] as? String == "f1")
    }
}

@Suite("Orbi's newer acts: the rules on the phone")
struct OrbiRulesTests {
    @Test("Every date of a trip, two weeks at most, over a month's end")
    func dates() {
        #expect(OrbiDays(kind: .travelling, from: "2026-12-30", to: "2027-01-02").dates == ["2026-12-30", "2026-12-31", "2027-01-01", "2027-01-02"])
        #expect(OrbiDays(kind: .travelling, from: "2026-12-01", to: "2027-02-01").dates.count == OrbiDays.most)
        #expect(OrbiDays(kind: .travelling, from: "2026-12-10", to: "2026-12-01").dates.isEmpty)
    }

    private func block(_ id: String, _ position: Int, sets: Int) -> TrainingBlock {
        TrainingBlock(id: id, position: position, mode: "reps", reps: 8, sets: sets, restSec: 60, exercise: TrainingExercise(id: "x" + id, name: id))
    }

    private func short(_ blocks: [(String, Int)]) -> OrbiShortSession {
        OrbiShortSession(wanted: 20, sessionId: "S1", entryId: "e1", title: "Strength", at: nil, minutes: 19, fullMinutes: 45, blocks: blocks.map {
            OrbiShortSession.Block(id: $0.0, name: $0.0, nameFr: nil, mode: "reps", reps: 8, workSec: nil, sets: $0.1, fullSets: 4)
        })
    }

    @Test("The shorter session is the practice's own: never a set more, and none at all once it has changed")
    func shorter() throws {
        let full = TrainingSession(id: "s1", title: "Strength", estMinutes: 45, blocks: [block("a", 1, sets: 1), block("b", 2, sets: 4), block("c", 3, sets: 4)])
        let kept = try #require(short([("a", 1), ("b", 2)]).session(from: full))
        #expect(kept.blocks.map(\.id) == ["a", "b"] && kept.blocks.map(\.sets) == [1, 2] && kept.estMinutes == 19 && kept.id == "s1")
        #expect(kept.blocks[1].restSec == 60 && kept.blocks[1].reps == 8)
        #expect(short([("b", 9)]).session(from: full)?.blocks.first?.sets == 4)
        #expect(short([("a", 1), ("gone", 2)]).session(from: full) == nil)
        #expect(short([("a", 1)]).session(from: TrainingSession(id: "other", title: "", blocks: full.blocks)) == nil)
    }

    @Test("A letter is signed once")
    func letter() {
        #expect(OrbiLetter.signed("Bonjour,\nje pars.\n", name: "Léa") == "Bonjour,\nje pars.\nLéa")
        #expect(OrbiLetter.signed("Merci, Léa", name: "Léa") == "Merci, Léa")
        #expect(OrbiLetter.signed("Merci", name: nil) == "Merci")
    }

    @Test("His answer is part of the conversation; what is at home never goes back with the next words")
    func conversation() {
        var talk = OrbiConversation()
        talk.said("why am I tired?")
        _ = talk.received(OrbiReply(say: "The dip is ordinary.", acts: [OrbiAct(type: .answer, words: "Most people slow down.", payload: .answer(OrbiAnswer(words: "Most people slow down.")))]))
        talk.said("I bought caviar")
        _ = talk.received(OrbiReply(acts: [OrbiAct(type: .pantry, payload: .pantry(OrbiPantryChange(add: [OrbiFood(name: "caviar")])))]))
        talk.set("c2", state: .done, result: .pantry(added: ["caviar"], gone: []))
        #expect(talk.history.map(\.text).contains("Most people slow down."))
        #expect(talk.recent.map(\.type) == ["answer", "pantry"])
        #expect(talk.recent.last?.about == "")
    }

    @Test("A food keeps what the kitchen's service knew of it")
    func draft() {
        let food = OrbiFood(name: "Lait", qty: nil, grams: 1000, place: "fridge", foodItemId: "f1", sure: true)
        #expect(food.draft(source: "hand") == PantryDraft(name: "Lait", grams: 1000, qtyText: nil, place: .fridge, foodItemId: "f1", source: "hand"))
        #expect(OrbiFood(name: "x", place: "garage").draft(source: "voice").place == nil)
    }
}

@Suite("Orbi: the last 24 hours")
struct OrbiLogTests {
    private let now = Date(timeIntervalSince1970: 1_798_000_000)

    private func entry(_ said: String?, hoursAgo: Double, reply: String? = nil) -> OrbiLog.Entry {
        OrbiLog.Entry(id: UUID(), at: now.addingTimeInterval(-hoursAgo * 3600), said: said, photo: nil, reply: reply)
    }

    private func store() -> OrbiLogStore {
        OrbiLogStore(url: FileManager.default.temporaryDirectory.appending(path: "orbi-\(UUID().uuidString)").appending(path: "day.json"))
    }

    @Test("Older than a day is gone; the newest comes first")
    func prune() {
        var log = OrbiLog(userId: "u")
        log.add(entry("old", hoursAgo: 25), now: now)
        log.add(entry("morning", hoursAgo: 8), now: now)
        log.add(entry("now", hoursAgo: 0), now: now)
        #expect(log.entries.map(\.said) == ["morning", "now"])
        #expect(log.shown(now: now).map(\.said) == ["now", "morning"])
        #expect(log.shown(now: now.addingTimeInterval(20 * 3600)).map(\.said) == ["now"])
    }

    @Test("The end of the day's earlier talk goes with the first words of a new one, never this one's own")
    func turns() {
        var log = OrbiLog(userId: "u")
        log.add(entry("two coffees", hoursAgo: 5, reply: "Noted."), now: now)
        log.add(entry(nil, hoursAgo: 4, reply: "I see a menu."), now: now)
        log.add(entry("just now", hoursAgo: 0), now: now)
        let turns = log.turns(before: now.addingTimeInterval(-60), now: now, limit: 8)
        #expect(turns.map(\.text) == ["two coffees", "Noted.", "I see a menu."])
        #expect(log.turns(before: now, now: now, limit: 1).map(\.text) == ["I see a menu."])
        #expect(log.turns(before: now, now: now, limit: -2).isEmpty)
    }

    @Test("Kept on the phone, read by its own account only, swept without Orbi being opened")
    func file() throws {
        let store = store()
        var log = OrbiLog(userId: "me")
        log.add(entry("hello", hoursAgo: 23), now: now)
        store.write(log)
        #expect(store.read(userId: "me", now: now) == log)
        // Nobody signed in reads nothing and erases nothing.
        #expect(store.read(userId: "", now: now).entries.isEmpty)
        #expect(store.read(userId: "me", now: now) == log)
        store.sweep(now: now.addingTimeInterval(2 * 3600))
        #expect(!FileManager.default.fileExists(atPath: store.url.path))
        store.write(log)
        #expect(store.read(userId: "somebody else", now: now).entries.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: store.url.path))
    }

    @Test("What stays of a card: nothing of an ache but its kind, nothing of a failure")
    func words() {
        var form = OrbiAche(area: .neck)
        form.since = .today
        let ache = OrbiLogWords.done(OrbiCard(ref: "c1", act: OrbiAct(type: .discomfort, words: "my neck", area: "neck"), state: .done, result: .ache(form)))
        #expect(ache == OrbiLog.Done(kind: "discomfort", title: OrbiTitles.kind(.discomfort)))
        #expect(OrbiLogWords.done(OrbiCard(ref: "c2", act: OrbiAct(type: .drink), state: .failed("x"))) == nil)
        #expect(OrbiLogWords.done(OrbiCard(ref: "c3", act: OrbiAct(type: .seen), state: .done, result: .seen(OrbiSeen(of: .menu)))) == nil)
        let taken = OrbiLogWords.done(OrbiCard(ref: "c4", act: OrbiAct(type: .seen), state: .undone, result: .meal(id: "m", row: nil)))
        #expect(taken?.kind == "meal" && taken?.undone == true)
        #expect(OrbiLogWords.photo(OrbiReply(acts: [OrbiAct(type: .seen, payload: .seen(OrbiSeen(of: .meal)))]), sent: true) == "meal")
        #expect(OrbiLogWords.photo(OrbiReply(), sent: false) == nil)
    }
}
