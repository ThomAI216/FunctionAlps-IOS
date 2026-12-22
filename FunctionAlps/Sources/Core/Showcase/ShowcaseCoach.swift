#if DEBUG
import Foundation

/// The coach's screenshots, without any network: a recipe card, a nutrient card and the day's dial in one conversation.
/// `-FAShowcase coach` opens it; so does `-FAPage coach/talk`, which can also show its end (`-FABottom 1`).
enum NutritionCoachSample {
    @MainActor static var isShown: Bool {
        Showcase.screen == .coach || (Showcase.screen == .nutritionPage && Showcase.nutritionPage == "coach/talk")
    }

    static var turns: [CoachTurn] {
        [
            CoachTurn(role: .user, text: String(localized: "coach.sample.ask.dinner", defaultValue: "Dinner in 30 minutes with what I have?")),
            CoachTurn(role: .assistant, text: dinner, cards: [recipes]),
            CoachTurn(role: .user, text: String(localized: "coach.sample.ask.magnesium", defaultValue: "And how is my magnesium?")),
            CoachTurn(role: .assistant, text: String(localized: "coach.sample.answer.magnesium", defaultValue: "You have logged 168 mg so far today. Pumpkin seeds, spinach and wholegrains are easy ways to add some."),
                      cards: [magnesium]),
            CoachTurn(role: .user, text: String(localized: "coach.sample.ask.day", defaultValue: "When should I eat today?")),
            CoachTurn(role: .assistant, text: String(localized: "coach.sample.answer.day", defaultValue: "You train at 18:00, so a snack before and dinner after both fit well."), cards: [day]),
        ]
    }

    private static var dinner: String {
        String(localized: "coach.sample.answer.dinner", defaultValue: "Fish or lentils with a green vegetable make a quick, filling dinner. Start with what is already in your fridge.")
    }

    private static let recipes = CoachCard.recipes(CoachRecipes(meal: "dinner", maxMinutes: nil, nutrient: nil, pantryFirst: true, recipes: Array(ShowcaseFoodLife.recipes.prefix(4))))
    private static let magnesium = CoachCard.nutrient(CoachNutrient(key: "magnesium", amount: 168, mealsWith: 2, mealsTotal: 2, weekAverage: 245, weekDays: 6,
                                                                       fromSupplements: CoachFromSupplements(amount: 120, unit: "mg", from: ["Magnesium bisglycinate"])))

    private static var day: CoachCard {
        let today = ShowcaseFoodLife.days(count: 1, life: ShowcaseFoodLife.life).days[0]
        return .day(CoachDay(date: today.date, day: today, usual: nil))
    }

    static var suggestions: [String] {
        [String(localized: "coach.start.protein.foods", defaultValue: "Which foods would add protein?")]
    }

    static var reply: CoachReply { CoachReply(answer: dinner, suggestions: suggestions, kind: .answer, cards: [recipes]) }
}

extension ShowcaseBackend {
    func askCoach(_ request: CoachRequest) async throws -> CoachReply { NutritionCoachSample.reply }
}
#endif
