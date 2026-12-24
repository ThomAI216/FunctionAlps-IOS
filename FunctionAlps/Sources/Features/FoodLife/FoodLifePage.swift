import SwiftUI

/// The pages of "Food that fits your life", also their names in `functionalps://nutrition/life/<page>`.
enum FoodLifePage: String, Hashable, CaseIterable {
    case hub, day, week, talk, different, templates
    case work, sleep, sport, household, rhythm
    case prep, budget, menu
    case pantry, recipes
    case drinks
    /// A photo of the kitchen, a photo of a recipe.
    case fridge, recipePhoto = "recipe-photo"
}

struct FoodLifePageView: View {
    let page: FoodLifePage

    var body: some View {
        switch page {
        case .hub: LifeHubView()
        case .day: LifeDayView()
        case .week: LifeWeekView()
        case .talk: LifeTalkView()
        case .different: LifeDifferentView()
        case .templates: DayTemplatesView()
        case .work: LifeWorkView()
        case .sleep: LifeSleepView()
        case .sport: LifeSportView()
        case .household: LifeHouseholdView()
        case .rhythm: LifeRhythmView()
        case .prep: LifePrepView()
        case .budget: LifeBudgetView()
        case .menu: LifeMenuView()
        case .pantry: PantryView()
        case .recipes: RecipesView()
        case .drinks: DrinksPage()
        case .fridge: KitchenPhotoView(kind: .fridge)
        case .recipePhoto: KitchenPhotoView(kind: .recipe)
        }
    }
}
