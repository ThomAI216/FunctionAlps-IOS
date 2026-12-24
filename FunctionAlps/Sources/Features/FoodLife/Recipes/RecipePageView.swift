import SwiftUI

/// A recipe opened from the book or the pantry: the dish, what a portion holds, what it needs and what is missing, how to
/// cook it, then "I cooked this" and "I ate this".
struct RecipePageView: View {
    let recipeId: String
    @Environment(AppDependencies.self) private var dependencies
    @State private var model: RecipePageModel?
    @State private var capture = MealCaptureCoordinator()
    @State private var cooking = false
    @State private var asksTakeOut = false
    @State private var asksDelete = false
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss

    init(recipeId: String) { self.recipeId = recipeId }

    var body: some View {
        page
            .mealCaptureHost(capture) {}
            .sheet(isPresented: $cooking) {
                if let model {
                    CookedSheet(model: model)
                        .presentationDetents([.medium, .large])
                        .presentationDragIndicator(.visible)
                }
            }
            .task {
                if model == nil {
                    model = RecipePageModel(recipeId: recipeId, recipes: dependencies.mealPlan, life: dependencies.foodLife, auth: dependencies.auth)
                }
                guard model?.state.value == nil else { return }
                await model?.load()
            }
    }

    @ViewBuilder
    private var page: some View {
        if let model, let card = model.state.value {
            loaded(card, model: model)
        } else {
            FuelScene(title: String(localized: "recipe.page", defaultValue: "Recipe"), look: .energy) {} sheet: { waiting }
        }
    }

    @ViewBuilder
    private var waiting: some View {
        switch model?.state {
        case .failed(let error):
            KitchenProblem(title: String(localized: "recipe.error", defaultValue: "Couldn't load this recipe"), message: error.userMessage) {
                Task { await model?.load() }
            }
        case .empty:
            KitchenProblem(title: String(localized: "recipe.unavailable.title", defaultValue: "Recipe not available"),
                           message: String(localized: "recipe.unavailable.message", defaultValue: "This recipe can't be shown right now. Your practitioner can tell you how to make it."))
        default:
            FALoadingState().frame(height: 200)
        }
    }

    private func loaded(_ card: RecipeCard, model: RecipePageModel) -> some View {
        @Bindable var model = model
        return DishScene(path: model.listed?.imagePath ?? model.plannedImage, look: .recipe(tags: model.listed?.tags ?? [])) {
            if let basket = model.basket {
                RecipeBasketButton(on: basket.inList, busy: model.basketBusy) { tapBasket(basket, model: model) }
            }
            RecipeHeart(on: model.favourite) { model.toggleFavourite() }
        } hero: {
            hero(card, listed: model.listed)
        } sheet: {
            if let line = model.cookedLine { doneLine(line) }
            if let message = model.errorMessage {
                PlanNotice(message: message) { model.errorMessage = nil }
            }
            if let basket = model.basket, basket.inList { panel(basket, model: model) }
            if let blurb = card.description { KitchenNote(blurb) }
            // Calories only when the book gives them: the server leaves them out for a plan that hides them.
            RecipeNumbers(kcal: model.listed?.kcal, nutrition: card.nutrition)
            if let why = card.whyLine { RecipeWhy(text: why) }
            if let listed = model.listed { RecipeAtHome(recipe: listed) }
            RecipeIngredientList(card: card, servings: $model.servings)
            RecipeMethodList(steps: card.steps, part: $model.part)
            actions(card, model: model)
            RecipeCoverage(nutrition: card.nutrition)
            if model.isOwn { deleteButton(model) }
        }
        .confirmationDialog(String(localized: "basket.in", defaultValue: "On this week's groceries"), isPresented: $asksTakeOut, titleVisibility: .visible) {
            Button(String(localized: "basket.takeOut", defaultValue: "Take it out"), role: .destructive) { Task { await model.takeOutOfGroceries() } }
            Button(String(localized: "basket.open", defaultValue: "See the list")) { router.openGroceries() }
            Button(String(localized: "action.cancel", defaultValue: "Cancel"), role: .cancel) {}
        }
    }

    // MARK: This week's groceries

    /// The first press adds it; pressed again it says it is there and offers to take it out.
    private func tapBasket(_ basket: RecipeBasket, model: RecipePageModel) {
        if basket.inList { asksTakeOut = true } else { Task { await model.addToGroceries() } }
    }

    private func panel(_ basket: RecipeBasket, model: RecipePageModel) -> some View {
        RecipeBasketPanel(basket: basket, servings: model.servings, fresh: model.basketFresh, busy: model.basketBusy,
                          update: { Task { await model.addToGroceries() } },
                          takeOut: { Task { await model.takeOutOfGroceries() } },
                          openList: { router.openGroceries() })
    }

    // MARK: The member's own recipe

    private func deleteButton(_ model: RecipePageModel) -> some View {
        PlanPill(title: String(localized: "recipe.own.delete", defaultValue: "Delete my recipe"), filled: false, busy: model.deleting) { asksDelete = true }
            .confirmationDialog(String(localized: "recipe.own.delete.ask", defaultValue: "Delete this recipe for good?"), isPresented: $asksDelete, titleVisibility: .visible) {
                Button(String(localized: "recipe.own.delete", defaultValue: "Delete my recipe"), role: .destructive) {
                    Task { if await model.deleteOwn() { dismiss() } }
                }
                Button(String(localized: "action.cancel", defaultValue: "Cancel"), role: .cancel) {}
            }
    }

    @ViewBuilder
    private func hero(_ card: RecipeCard, listed: RecipeSuggestion?) -> some View {
        Text(card.title).font(FATypography.display(34, relativeTo: .largeTitle))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
        if let times = RecipeWords.times(prep: card.prepMinutes, cook: card.cookMinutes) {
            Text(times).font(FATypography.sans(15, relativeTo: .subheadline))
        }
        if let chf = listed?.chfPerPortion {
            Text(Kitchen.aboutPortion(chf)).font(FATypography.sans(15, relativeTo: .subheadline))
        }
    }

    private func doneLine(_ text: String) -> some View {
        Label(text, systemImage: "checkmark").font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.green)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Actions

    private func actions(_ card: RecipeCard, model: RecipePageModel) -> some View {
        VStack(spacing: 12) {
            FuelButton(title: String(localized: "cooked.button", defaultValue: "I cooked this")) { cooking = true }
            if model.logged {
                doneLine(String(localized: "plan.eaten", defaultValue: "Logged from your plan"))
            } else {
                PlanPill(title: String(localized: "plan.ateThis", defaultValue: "I ate this"), filled: false, busy: model.logging) { ate(card, model: model) }
            }
        }
    }

    /// On today's plan it is that meal; otherwise it goes through the same capture as a described meal.
    private func ate(_ card: RecipeCard, model: RecipePageModel) {
        if model.planned != nil {
            Task { await model.logPlanned() }
        } else {
            capture.begin(MealCaptureInput(description: String(localized: "recipe.logText", defaultValue: "1 portion of \(card.title)"), source: .text))
        }
    }
}

/// "3 of 5 at home", and what is left to buy.
private struct RecipeAtHome: View {
    let recipe: RecipeSuggestion

    var body: some View {
        if let home = Kitchen.atHome(recipe.atHome, of: recipe.needed), let have = recipe.atHome, let needed = recipe.needed {
            VStack(alignment: .leading, spacing: 10) {
                FuelHeading(home)
                FuelLine(fraction: Double(have) / Double(max(1, needed)), tint: .fibre, height: 6, onDeep: false)
                if let missing = recipe.missing, !missing.isEmpty {
                    let names = missing.formatted(.list(type: .and))
                    KitchenNote(String(localized: "recipe.missing", defaultValue: "Still to buy: \(names)."))
                }
            }
        }
    }
}

/// "I cooked this": how many portions, how many stay for later, where they go.
private struct CookedSheet: View {
    let model: RecipePageModel
    @Environment(\.dismiss) private var dismiss
    @State private var portions: Int
    @State private var kept: Int
    @State private var place: PantryItem.Place = .fridge

    init(model: RecipePageModel) {
        self.model = model
        _portions = State(initialValue: model.servings)
        _kept = State(initialValue: RecipesLogic.kept(cooked: model.servings, household: model.household))
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 24) {
                FuelHeading(String(localized: "cooked.title", defaultValue: "You cooked it"))
                row(String(localized: "cooked.portions", defaultValue: "Portions cooked"), value: portions, range: RecipeLogic.servingsRange) { value in
                    portions = value
                    kept = min(kept, value)
                }
                row(String(localized: "cooked.kept", defaultValue: "Kept for later"), value: kept, range: 0...portions) { kept = $0 }
                if kept > 0 {
                    HStack(spacing: 8) {
                        ForEach([PantryItem.Place.fridge, .freezer], id: \.self) { option in
                            FuelChip(title: Kitchen.place(option), on: place == option) { place = option }
                        }
                    }
                }
                KitchenNote(String(localized: "cooked.note", defaultValue: "The ingredients are taken off your kitchen."))
                if let message = model.errorMessage { PlanWarning(text: message) }
                FuelButton(title: String(localized: "action.save", defaultValue: "Save"), busy: model.saving) {
                    Task { if await model.cooked(portions: portions, kept: kept, place: place) { dismiss() } }
                }
            }
            .padding(24)
            .padding(.top, 12)
        }
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .preferredColorScheme(.light)
    }

    private func row(_ label: String, value: Int, range: ClosedRange<Int>, set: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 12) {
            Text(label).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            FuelStepper(label: label, value: "\(value)", canLess: value > range.lowerBound, canMore: value < range.upperBound,
                        less: { set(value - 1) }, more: { set(value + 1) })
        }
    }
}
