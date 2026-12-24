import Foundation
import Testing
@testable import FunctionAlps

private let en = Locale(identifier: "en_US")

private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T { try JSON.decode(T.self, from: Data(json.utf8)) }

@Suite("Kitchen photo")
struct KitchenPhotoTests {
    private func read() throws -> FridgeRead {
        try decode(FridgeRead.self, """
        {"items":[{"name":"milk","food_item_id":"f1","place":"fridge","grams":1000,"count":1,"unit":"bottle","sure":true},
                  {"name":"eggs","place":"fridge","count":6,"unit":"piece","sure":true},
                  {"name":"lentils","food_item_id":"f3","place":"cupboard","count":2,"unit":"tin","sure":true},
                  {"name":"a white box","food_item_id":"f4","place":"fridge","sure":false}]}
        """)
    }

    @Test func whatIsUnclearIsNotTicked() throws {
        let rows = KitchenPhotoLogic.rows(try read())
        #expect(rows.map(\.on) == [true, true, true, false])
        #expect(KitchenPhotoLogic.drafts(rows).map(\.name) == ["milk", "eggs", "lentils"])
    }

    @Test func aWeightWinsOverACountAndACountStaysInWords() throws {
        let drafts = KitchenPhotoLogic.drafts(KitchenPhotoLogic.rows(try read())) { "\($0) \($1.rawValue)" }
        #expect(drafts[0] == PantryDraft(name: "milk", grams: 1000, qtyText: nil, place: .fridge, foodItemId: "f1", source: "hand"))
        #expect(drafts[1] == PantryDraft(name: "eggs", grams: nil, qtyText: "6 piece", place: .fridge, foodItemId: nil, source: "hand"))
        #expect(drafts[2].qtyText == "2 tin")
        #expect(drafts[2].place == .cupboard)
    }

    @Test func anotherNameIsAnotherFood() throws {
        var row = KitchenPhotoLogic.rows(try read())[3]
        row.on = true
        row.name = "ricotta"
        #expect(row.foodItemId == nil)
        #expect(KitchenPhotoLogic.drafts([row]).first?.name == "ricotta")
        row.name = "  "
        #expect(KitchenPhotoLogic.drafts([row]).isEmpty)
    }

    @Test func noMoreThanTheKitchenTakesAtOnce() {
        let many = (0..<80).map { FridgeRow(id: $0, find: FridgeFind(name: "food \($0)", foodItemId: nil, place: .fridge, grams: 10, count: nil, unit: nil, sure: true)) }
        #expect(KitchenPhotoLogic.drafts(many).count == PantryParser.maxItems)
    }

    @Test func weightsMoveInRoundSteps() {
        #expect(KitchenPhotoLogic.moved(180, up: true) == 190)
        #expect(KitchenPhotoLogic.moved(300, up: true) == 350)
        #expect(KitchenPhotoLogic.moved(300, up: false) == 290)
        #expect(KitchenPhotoLogic.moved(100, up: false) == 95)
        #expect(KitchenPhotoLogic.moved(5, up: false) == 5)
    }
}

@Suite("Photographed recipe")
struct RecipeFormTests {
    private func form() throws -> RecipeForm {
        RecipeForm(try decode(RecipeRead.self, """
        {"title":" Leek tart ","portions":null,"minutes":50,"ingredients":[{"name":"leeks","food_item_id":"f1","grams":600},{"name":"nutmeg"}],"steps":["Slice.","  "]}
        """))
    }

    @Test func thePortionsAreAskedWhenThePageDoesNotSay() throws {
        var form = try form()
        #expect(form.draft == nil)
        form.movePortions(up: true)
        #expect(form.portions == 2)
        let draft = try #require(form.draft)
        #expect(draft.title == "Leek tart")
        #expect(draft.steps == ["Slice."])
        #expect(draft.ingredients == [OwnRecipeLine(name: "leeks", grams: 600, foodItemId: "f1"), OwnRecipeLine(name: "nutmeg", grams: nil, foodItemId: nil)])
    }

    @Test func aRenamedIngredientIsLookedUpAgainAndAnEmptyOneIsLeftOut() throws {
        var form = try form()
        form.portions = 4
        form.lines[0].name = "onions"
        let id = form.addLine()
        #expect(Set(form.lines.map(\.id)).count == 3)
        #expect(form.lines.last?.id == id)
        #expect(form.draft?.ingredients.map(\.name) == ["onions", "nutmeg"])
        #expect(form.draft?.ingredients.first?.foodItemId == nil)
        form.lines.removeAll()
        #expect(form.draft == nil)
    }

    @Test func minutesMoveByFive() throws {
        var form = try form()
        form.minutes = 47
        form.moveMinutes(up: true)
        #expect(form.minutes == 50)
        form.moveMinutes(up: false)
        #expect(form.minutes == 45)
        form.minutes = nil
        form.moveMinutes(up: false)
        #expect(form.minutes == 5)
    }

    @Test func theServerGetsItsOwnNames() throws {
        var form = try form()
        form.portions = 4
        let url = try #require(URL(string: "https://example.com"))
        let draft = try #require(form.draft)
        let request = try HTTPRequest.json(.post, url, body: draft)
        let data = try #require(request.body)
        let sent = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(sent["portions"] as? Int == 4)
        let lines = try #require(sent["ingredients"] as? [[String: Any]])
        #expect(lines[0]["food_item_id"] as? String == "f1")
        #expect(lines[1]["grams"] == nil)
    }
}

@Suite("A recipe on the groceries")
struct RecipeBasketTests {
    private func list() throws -> GroceryList {
        try decode(MealPlanWire.Grocery.self, """
        {"plan_id":null,"period_start":"2026-12-23","period_end":"2026-12-29",
         "aisles":[{"code":"produce","label":"Produce","items":[{"food_item_id":"f1","name":"Leeks","qty":600,"unit":"g","for":[{"recipe":"Leek tart"}],"checked":false}]}],
         "custom":[],
         "extras":[{"recipe_id":"r1","title":"Leek tart","portions":4,"at_home":3,"to_buy":2,"chf":8.4}],
         "loose":[{"id":"l1","label":"sumac","recipe":"Leek tart","checked":false}]}
        """).model
    }

    @Test func theListKnowsItsRecipes() throws {
        let list = try list()
        #expect(list.planId == nil)
        #expect(list.extras.first?.title == "Leek tart")
        #expect(list.loose.first?.recipe == "Leek tart")
        #expect(GroceryLogic.counts(list) == GroceryLogic.Counts(total: 2, inBasket: 0))
        let leeks = try #require(list.aisles.first?.items.first)
        #expect(GroceryLogic.context(leeks) == "Leek tart")
    }

    @Test func aTickKeepsTheRecipes() throws {
        let food = GroceryLogic.setting(.food("f1"), checked: true, in: try list())
        #expect(food.extras.count == 1)
        #expect(food.loose.count == 1)
        let both = GroceryLogic.setting(.loose("l1"), checked: true, in: food)
        #expect(both.loose.first?.checked == true)
        #expect(both.aisles.first?.items.first?.checked == true)
        #expect(GroceryLogic.counts(both).toBuy == 0)
        #expect(GroceryLogic.sections(both, scope: .stillToBuy).isEmpty)
        #expect(GroceryLogic.sections(both, scope: .whole).count == 2)
    }

    @Test func aListOfOnlyRecipesIsNotEmpty() throws {
        let list = try decode(MealPlanWire.Grocery.self, #"{"aisles":[],"custom":[],"extras":[{"recipe_id":"r1","title":"Tart","portions":2,"at_home":5,"to_buy":0}]}"#).model
        #expect(!list.isEmpty)
        // A list without the new keys reads as before.
        #expect(try decode(MealPlanWire.Grocery.self, #"{"aisles":[],"custom":[]}"#).model.isEmpty)
    }

    @Test func thePriceIsAboutAndIsLeftOutWhenUnknown() throws {
        #expect(BasketWords.about(8.37, locale: en) == "about CHF 8.40")
        let known = try decode(RecipeBasket.self, #"{"in_list":true,"portions":4,"at_home":3,"to_buy":2,"chf":8.4}"#)
        #expect(BasketWords.line(known)?.hasSuffix("3 things are already at home") == true)
        #expect(BasketWords.line(known)?.hasPrefix("About CHF 8") == true)
        #expect(BasketWords.line(RecipeBasket(inList: true, portions: 2, atHome: 0, toBuy: 4)) == nil)
        #expect(BasketWords.line(RecipeBasket(inList: true, portions: 2, atHome: 4, toBuy: 0, chf: 0)) == "Everything it needs is at home already")
        #expect(try decode(RecipeBasket.self, #"{"in_list":false}"#) == RecipeBasket(inList: false))
    }
}

@MainActor
@Suite("Consent before a kitchen photo")
struct KitchenPhotoConsentTests {
    private func defaults() throws -> UserDefaults { try #require(UserDefaults(suiteName: "kitchen-photo-" + UUID().uuidString)) }

    @Test func theButtonsWaitForAYesAndASignOutForgetsIt() async throws {
        let service = FoodLifeService(backend: ShowcaseBackend(), defaults: try defaults())
        #expect(service.photosOn == nil)
        await service.learnPhotos()
        #expect(service.photosOn == true)
        #expect(service.photoConsent != nil)
        service.reset()
        #expect(service.photosOn == nil)
        #expect(service.photoConsent == nil)
    }

    @Test func nothingIsSentWithoutTheAgreement() async throws {
        let service = FoodLifeService(backend: ShowcaseBackend(), defaults: try defaults())
        await #expect(throws: KitchenPhotoError.choiceRequired) { try await service.readFridge([Data()]) }
        await service.learnPhotos()
        #expect(!service.photoAgreed)
        await #expect(throws: KitchenPhotoError.choiceRequired) { try await service.readRecipe([Data()]) }
    }
}

@Suite("Bold words in a legal text")
struct LegalMarkdownRunsTests {
    @Test func boldWordsLoseTheirStars() {
        #expect(LegalMarkdown.runs("**What is sent.** The photo.") == [.init(text: "What is sent.", bold: true), .init(text: " The photo.", bold: false)])
        #expect(LegalMarkdown.runs("Never **the photo**, only **the list**") == [
            .init(text: "Never ", bold: false), .init(text: "the photo", bold: true), .init(text: ", only ", bold: false), .init(text: "the list", bold: true),
        ])
    }

    @Test func aTextWithoutPairsStaysAsItIs() {
        for text in ["No marks here.", "Two ** alone", "2 * 3 * 4", ""] { #expect(LegalMarkdown.runs(text) == [.init(text: text, bold: false)]) }
    }
}
