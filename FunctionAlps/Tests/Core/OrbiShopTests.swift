import Foundation
import Testing
@testable import FunctionAlps

/// What the server answers to "a shopping list for tomorrow, for four, with milk and dish soap" (its own test's member).
private let made = #"{"type":"shopping","do":"make","ask":{"from":"2026-12-22","days":1,"slots":["lunch","dinner"],"meals":true,"people":4,"max_minutes":null,"cheap":false,"dishes":[],"without":[],"have":[],"add":[{"name":"lait","en":"milk","qty":"1 l","grams":null},{"name":"liquide vaisselle","en":"dish soap","qty":null,"grams":null}],"recipes":[],"not":[],"skip":[],"dropped":[]},"recipes":[{"id":"r-fish","title":"Baked salmon","date":"2026-12-22","slot":"lunch","portions":4,"to_add":4,"planned":false,"image_path":"r-fish.jpg","minutes":25,"chf_per_portion":4.2},{"id":"r-chili","title":"Bean chili","date":"2026-12-22","slot":"dinner","portions":4,"to_add":4,"planned":false,"image_path":"r-chili.jpg","minutes":25,"chf_per_portion":4.2}],"own":[{"name":"lait","qty":"1 l","grams":1000,"food_item_id":"f-milk"},{"name":"liquide vaisselle"}],"at_home":["Sel"],"dropped":[],"not_found":[],"aisles":[{"code":"produce","label":"Fruits et légumes","items":[{"id":"f-tom","name":"Tomates","qty":600,"unit":"g","approx_pieces":6,"chf":6,"for":["Bean chili"]}]},{"code":"meat_fish","label":"Viande et poisson","items":[{"id":"f-salmon","name":"Saumon","qty":600,"unit":"g","chf":6,"for":["Baked salmon"]}]},{"code":"grains_pasta","label":"Pâtes, riz et céréales","items":[{"id":"f-rice","name":"Riz","qty":300,"unit":"g","chf":3,"for":["Baked salmon"]}]},{"code":"tins_jars","label":"Conserves et légumineuses","items":[{"id":"f-bean","name":"Haricots rouges","buy_count":4,"buy_label":"boîte (400 g)","chf":8,"for":["Bean chili"]}]}],"total_chf":33}"#

private func shop(_ json: String) throws -> OrbiShop {
    let act = try JSON.decode(OrbiAct.self, from: Data(json.utf8))
    guard case .shopping(let shop) = act.payload else { throw AppError.notFound }
    return shop
}

private func sent(_ request: OrbiRequest) throws -> [String: Any] {
    let url = try #require(URL(string: "https://example.test"))
    let body = try #require(HTTPRequest.json(.post, url, body: request).body)
    return try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
}

@Suite("Shopping inside Orbi")
struct OrbiShopTests {
    @Test("The proposal: dishes, lines by aisle as one buys them, the member's own things, what is at home, about what it costs")
    func proposal() throws {
        let list = try #require(try shop(made).list)
        #expect(list.recipes.map(\.id) == ["r-fish", "r-chili"] && list.recipes.allSatisfy { $0.toAdd == 4 && !$0.planned })
        #expect(list.aisles.map(\.label).first == "Fruits et légumes" && list.count == 6 && !list.isThere)
        #expect(list.aisles[3].items[0].amount == "4 × boîte (400 g)")
        #expect(list.own.map(\.line) == [OwnRecipeLine(name: "lait", grams: 1000, foodItemId: "f-milk"), OwnRecipeLine(name: "liquide vaisselle", grams: nil, foodItemId: nil)])
        #expect(list.atHome == ["Sel"] && list.totalChf == 33)
    }

    @Test("An amount nobody can weigh stays in the words of the line")
    func words() {
        #expect(OrbiShopList.Own(name: "Lait", qty: "3 briques").line == OwnRecipeLine(name: "Lait, 3 briques", grams: nil, foodItemId: nil))
    }

    @Test("Changed by touch, and sent back whole with the dishes that stand")
    func changed() throws {
        var list = try #require(try shop(made).list)
        list.ask.apply(.people(6))
        list.ask.apply(.drop("f-tom"))
        list.ask.apply(.drop("f-rice"))
        list.ask.apply(.keep("f-rice"))
        list.ask.apply(.skip(list.recipes[0]))
        list.ask.apply(.another(list.recipes[1]))
        list.ask.apply(.removeOwn("lait"))
        list.ask.apply(.add(name: " Savon ", qty: nil))
        #expect(list.ask.people == 6 && list.ask.dropped == ["f-tom"] && list.ask.skip == ["2026-12-22 lunch"] && list.ask.not == ["r-chili"])
        #expect(list.ask.add.map(\.name) == ["liquide vaisselle", "Savon"])
        var request = OrbiRequest(text: "", locale: "fr", timeZone: "Europe/Zurich", page: "home", menu: nil, history: [], drinks: [], actions: [], supplements: [], recent: [])
        request.proposal = OrbiProposal(ref: "c1", list: list)
        request.recount = true
        let proposal = try #require(try sent(request)["proposal"] as? [String: Any]), ask = try #require(proposal["ask"] as? [String: Any])
        #expect(ask["from"] as? String == "2026-12-22" && ask["people"] as? Int == 6 && ask["meals"] as? Bool == true)
        #expect((proposal["picks"] as? [[String: Any]])?.first?["slot"] as? String == "lunch")
        #expect(try sent(request)["recount"] as? Bool == true)
    }

    @Test("A dish they named goes by its name, a meal by its day")
    func namedDish() throws {
        let json = made.replacingOccurrences(of: #""slot":"lunch","portions""#, with: #""slot":"dish","asked":"lasagnes","portions""#).replacingOccurrences(of: #""dishes":[]"#, with: #""dishes":[{"name":"lasagnes","en":"lasagna"}]"#)
        var list = try #require(try shop(json).list)
        list.ask.apply(.skip(list.recipes[0]))
        #expect(list.ask.dishes.isEmpty && list.ask.skip.isEmpty)
    }

    @Test("What is done with the list that is there")
    func live() throws {
        let read = try shop(#"{"type":"shopping","do":"read","left":2,"done":1,"names":{"f-tom":"Tomates"}}"#)
        #expect(read.step == .read && read.names == ["f-tom": "Tomates"])
        let off = try shop(#"{"type":"shopping","do":"remove","items":[{"how":"line","id":"l1","recipe_id":"own1","name":"Lait","food_item_id":"f-milk","grams":1000},{"how":"tick","target":"food","id":"f-tom","name":"Tomates"}],"not_found":["beurre"]}"#)
        #expect(off.lines.map(\.how) == [.line, .tick] && off.lines[1].grocery == .food("f-tom") && off.lines[0].recipeId == "own1" && off.notFound == ["beurre"])
        #expect(try shop(#"{"type":"shopping","do":"yes","ref":"c1"}"#).step == .yes)
    }

    @Test("The model is told how a list stands, never what is on it")
    func about() throws {
        var card = OrbiCard(ref: "c1", act: OrbiAct(type: .shopping, payload: .shopping(try shop(made))))
        card.state = .asks
        card.result = .shopList(try #require(try shop(made).list))
        let open = OrbiConversation.about(card)
        #expect(open.contains("proposed") && open.contains("4 people") && !open.contains("salmon"))
        card.state = .done
        #expect(!OrbiConversation.about(card).contains("proposed"))
    }

    @Test("A yes said by words leaves the list as it was made")
    func yesByWords() throws {
        var talk = OrbiConversation()
        let ref = try #require(talk.received(OrbiReply(acts: [OrbiAct(type: .shopping, payload: .shopping(try shop(made)))])).first?.ref)
        let work = talk.received(OrbiReply(acts: [OrbiAct(type: .shopping, ref: ref, payload: .shopping(OrbiShop(step: .yes)))]))
        #expect(work.first?.isUpdate == true)
        guard case .shopping(let kept) = talk.card(ref)?.act.payload else { Issue.record("no list"); return }
        #expect(kept.list?.recipes.count == 2)
    }

    @Test("A small list of the member's own is no recipe, in both languages")
    func ownList() {
        #expect(OrbiOwnList.isList(OrbiOwnList.title(french: true, day: "25 déc.")) && OrbiOwnList.isList(OrbiOwnList.title(french: false, day: "25 Dec")) && !OrbiOwnList.isList("Liste de Schindler"))
    }

    @Test("What they tell about their home changes only that")
    func household() {
        var life = FoodLife.standard
        life.cooking = CookingTime(weekdayMinutes: 20, weekendMinutes: 60, prepWeekday: 7, prepMinutes: 90)
        let told = OrbiHousehold(adults: 2, children: 1, cookWeekday: 40, budgetChf: 150).applied(to: life)
        #expect(told.household == .usual(adults: 2, children: 1) && told.budget?.weeklyChf == 150)
        #expect(told.cooking == CookingTime(weekdayMinutes: 40, weekendMinutes: 60, prepWeekday: 7, prepMinutes: 90) && told.days == life.days)
        #expect(OrbiHousehold(children: 2).applied(to: told).household?.adults == 2)
    }
}
