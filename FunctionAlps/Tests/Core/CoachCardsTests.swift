import Foundation
import Testing
@testable import FunctionAlps

/// The cards under Orbi's answers, as `nutrition-coach/cards.ts` sends them.
@Suite("Coach cards")
struct CoachCardsTests {
    private func reply(_ cards: String, kind: String = "answer") throws -> CoachReply {
        try JSON.decode(CoachReply.self, from: Data(#"{"answer":"Eggs.","suggestions":["More?"],"kind":"\#(kind)","cards":\#(cards)}"#.utf8))
    }

    private func card(_ json: String) throws -> CoachCard { try #require(try reply("[\(json)]").cards.first) }

    @Test func anAnswerWithoutCardsStillReads() throws {
        let old = try JSON.decode(CoachReply.self, from: Data(#"{"answer":"Eggs.","suggestions":[],"kind":"answer"}"#.utf8))
        #expect(old == CoachReply(answer: "Eggs.", suggestions: [], kind: .answer))
        #expect(try reply("null").cards.isEmpty)
        #expect(try reply(#""x""#).cards.isEmpty)
    }

    @Test func whatIsNotUnderstoodIsLeftOut() throws {
        let mixed = try reply(#"[{"type":"hologram"},7,null,{"type":"macro"},{"type":"day","date":"2026-12-22","day":null,"usual":null},{"type":"log_meal"}]"#)
        #expect(mixed.cards == [.logMeal])
        #expect(mixed.answer == "Eggs.")
    }

    @Test func twoCardsAtMostAndNoneUnderAReferral() throws {
        let three = #"[{"type":"log_meal"},{"type":"menu_scan"},{"type":"log_meal"}]"#
        #expect(try reply(three).cards == [.logMeal, .menuScan])
        #expect(try reply(three, kind: "referral").cards.isEmpty)
        #expect(try reply(three, kind: "emergency").cards.isEmpty)
    }

    @Test func recipes() throws {
        let json = """
        {"type":"recipes","meal":"dinner","max_minutes":20,"nutrient":"magnesium_mg","pantry_first":false,"recipes":[
          {"id":"r-1","title":"Lentil soup","image_path":null,"prep_minutes":5,"cook_minutes":15,"servings":2,"tags":["vegan"],"kcal":null,"protein_g":29.4,"carbs_g":66,"fat_g":13,
           "fiber_g":9,"nutrient_amount":88,"at_home":2,"needed":5,"missing":["Lemon"],"chf_per_portion":2.6,"favourite":true}]}
        """
        guard case .recipes(let recipes) = try card(json) else { Issue.record("not recipes"); return }
        let recipe = try #require(recipes.recipes.first)
        #expect(recipe.favourite && recipe.totalMinutes == 20 && recipe.atHome == 2)
        #expect(CoachCardWords.recipeFacts(recipe, nutrient: recipes.nutrient).contains("88 mg"))
        #expect(CoachCardWords.recipeFacts(recipe, nutrient: nil).contains("29 g"))
        #expect(CoachCardWords.atHome(recipe) != nil)
    }

    @Test func numbers() throws {
        guard case .macro(let macro) = try card(#"{"type":"macro","key":"protein","amount":51,"target":95}"#) else { Issue.record("not a macro"); return }
        #expect(macro.fraction == 51.0 / 95.0)
        guard case .today(let today) = try card(#"{"type":"today","meals":2,"macros":[{"key":"carbs","amount":null,"target":200}]}"#) else { Issue.record("not today"); return }
        #expect(today.macros[0].fraction == nil)
        #expect(CoachCardWords.macroLine(today.macros[0]) == CoachCardWords.noData)
        guard case .nutrient(let nutrient) = try card(#"{"type":"nutrient","key":"iron","amount":null,"meals_with":0,"meals_total":2,"week_average":null,"week_days":0}"#) else { Issue.record("not a nutrient"); return }
        #expect(nutrient.amount == nil && nutrient.mealsTotal == 2)
        #expect(CoachCardWords.nutrientWeek(nutrient, unit: "mg") == nil)
    }

    @Test func thePlan() throws {
        let next = try card(#"{"type":"next_meal","date":"2026-12-22","slot_id":"s3","meal_type":"snack","recipe_id":"r-3","title":"Yoghurt","image_path":null,"minutes":5,"can_swap":true}"#)
        #expect(next == .nextMeal(CoachNextMeal(date: "2026-12-22", slotId: "s3", mealType: "snack", recipeId: "r-3", title: "Yoghurt", imagePath: nil, minutes: 5, canSwap: true)))
        guard case .swap(let swap) = try card(#"{"type":"swap","date":"2026-12-22","slot_id":"s4","title":"Salmon","options":[{"recipe_id":"r-9","title":"Curry","image_path":null,"minutes":25}]}"#) else { Issue.record("not a swap"); return }
        #expect(swap.options.map(\.id) == ["r-9"])
    }

    @Test func theKitchen() throws {
        guard case .pantry(let pantry) = try card(#"{"type":"pantry","count":7,"items":[{"id":"a","name":"Spinach","name_fr":"Épinards","days_left":2},{"id":"b","name":"Rice","name_fr":null,"days_left":null}]}"#) else { Issue.record("not a pantry"); return }
        #expect(CoachCardWords.pantryName(pantry.items[0], language: "fr") == "Épinards")
        #expect(CoachCardWords.pantryName(pantry.items[1], language: "fr") == "Rice")
        #expect(CoachCardWords.daysLeft(pantry.items[1].daysLeft) == nil)
        let list = try card(#"{"type":"groceries","period_start":"2026-12-22","period_end":"2026-12-28","total":4,"got":2,"next":["Pears"]}"#)
        #expect(list == .groceries(CoachGroceries(periodStart: "2026-12-22", periodEnd: "2026-12-28", total: 4, got: 2, next: ["Pears"])))
        guard case .budget(let budget) = try card(#"{"type":"budget","weekly_chf":180,"estimate_chf":204.2,"spent_chf":62.5,"swap":{"title":"Soup","from_title":"Salmon","saves_chf":20.4}}"#) else { Issue.record("not a budget"); return }
        #expect(budget.swap?.fromTitle == "Salmon" && budget.weeklyChf == 180)
        guard case .prep(let prep) = try card(#"{"type":"prep","day":"2026-12-27","minutes":60,"dishes":[{"recipe_id":"r-2","title":"Soup","image_path":null,"portions":4}]}"#) else { Issue.record("not a prep"); return }
        #expect(prep.dishes.first?.portions == 4)
    }

    @Test func theDay() throws {
        let day = """
        {"type":"day","date":"2026-12-22","usual":null,"day":{"date":"2026-12-22","weekday":2,"wake":"06:45","sleep":"22:45","work":null,"target":null,"base":null,"notes":[],"change":null,
          "training":[{"kind":"strength","at":"18:00","minutes":60,"effort":"medium"}],"meals":[{"slot":"lunch","at":"12:30","role":null}],
          "limits":{"last_coffee":"13:45","dinner_by":"20:15","lights_low":"21:45"}}}
        """
        guard case .day(let worked) = try card(day) else { Issue.record("not a day"); return }
        #expect(worked.day?.training.first?.kind == .strength)
        let usual = try card(#"{"type":"day","date":"2026-12-22","day":null,"usual":{"weekday":2,"wake":"06:45","sleep":"22:45","work":null,"training":[],"meals":[{"slot":"lunch","at":"12:30"}]}}"#)
        guard case .day(let plain) = usual else { Issue.record("not a day"); return }
        #expect(plain.usual?.meals.first?.at == "12:30")
        guard case .training(let training) = try card(#"{"type":"training","date":null,"today":false,"training":null,"before":null,"after":null}"#) else { Issue.record("not a training"); return }
        #expect(training.training == nil)
    }

    @Test func everyMacroOpensItsOwnPage() {
        #expect(CoachCardWords.macroRoute("fibre") == .macro("fibre"))
        #expect(CoachCardWords.macroRoute("protein") == .macro("protein"))
    }

    /// Cards are for the eyes: they are never sent back with the conversation.
    @Test func historyCarriesOnlyWords() {
        let turns = [CoachTurn(role: .user, text: "Dinner?"), CoachTurn(role: .assistant, text: "Eggs.", cards: [.logMeal])]
        #expect(CoachLogic.history(turns) == [CoachMessage(role: .user, text: "Dinner?"), CoachMessage(role: .assistant, text: "Eggs.")])
    }
}
