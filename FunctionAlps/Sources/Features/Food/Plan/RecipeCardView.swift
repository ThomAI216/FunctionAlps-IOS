import Observation
import SwiftUI

/// One recipe card: the recipe and its lines (RLS: only what the member may read), the stepper, and the approved
/// "Make it…" versions that fit this member.
@MainActor
@Observable
final class RecipeCardModel {
    var state: Loadable<RecipeCard> = .loading
    var servings = 1
    var part: RecipeMethodPart = .preparation
    var versions: [RecipeLogic.VersionOption] = []
    var applyingVersion: String?
    var errorMessage: String?

    private let service: MealPlanService

    init(service: MealPlanService) { self.service = service }

    /// `people` = who the plan cooks for, `household` = the portions the member said they cook.
    func load(meal: PlannedMeal, canSwap: Bool, date: String, people: Double?, household: Double?) async {
        state = .loading
        do {
            if let card = try await service.recipe(id: meal.recipe.id) {
                state = .loaded(card)
                servings = RecipesLogic.servings(planned: RecipeLogic.defaultServings(meal: meal, recipe: card), people: people, household: household)
                part = RecipeMethodPart.first(of: card)
            } else {
                state = .empty
            }
        } catch let error as AppError {
            state = .failed(error)
        } catch {
            state = .failed(.unknown(detail: String(describing: error)))
        }
        // The versions are a bonus: a failed read just hides the row.
        if canSwap, let list = try? await service.candidates(slotId: meal.slotId, date: date, anyMeal: false) {
            versions = RecipeLogic.versions(candidates: list, meal: meal)
        } else {
            versions = []
        }
    }

    func apply(_ option: RecipeLogic.VersionOption, meal: PlannedMeal, date: String) async -> Bool {
        guard applyingVersion == nil else { return false }
        applyingVersion = option.recipeId
        defer { applyingVersion = nil }
        do {
            _ = try await service.swap(slotId: meal.slotId, recipeId: option.recipeId, date: date)
            return true
        } catch let error as AppError {
            errorMessage = error.userMessage
        } catch {
            errorMessage = String(describing: error)
        }
        return false
    }
}

/// A planned meal, opened from the plan: the dish on top, then what it holds, what it needs and how to cook it.
struct RecipeCardView: View {
    @Bindable var plan: MealPlanViewModel
    let open: OpenMeal
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.dismiss) private var dismiss
    @State private var model: RecipeCardModel?

    var body: some View {
        ZStack {
            if let meal = plan.meal(slotId: open.slotId, date: open.date), let model {
                content(meal, model: model)
            } else {
                FALoadingState()
            }
        }
        .fuelSheet()
        .task {
            if model == nil { model = RecipeCardModel(service: dependencies.mealPlan) }
        }
        .task(id: loadKey) { await load() }
        .sheet(item: Binding(
            get: { plan.swapRequest?.origin == .card ? plan.swapRequest : nil },
            set: { if $0 == nil { plan.swapRequest = nil } }
        )) { request in
            SwapSheet(service: dependencies.mealPlan, life: dependencies.foodLife, request: request) { changed in
                plan.swapRequest = nil
                if changed { Task { await plan.load(refresh: true) } }
            }
            .presentationDetents([.large])
        }
    }

    /// The model is made by the first task: the read waits for it, and runs again when a swap changes the recipe.
    private var loadKey: String? {
        guard model != nil else { return nil }
        return plan.meal(slotId: open.slotId, date: open.date)?.recipe.id
    }

    private func load() async {
        guard let meal = plan.meal(slotId: open.slotId, date: open.date), let model else { return }
        await model.load(meal: meal, canSwap: planAllowsSwap, date: open.date, people: plan.summary(for: day)?.people,
                         household: dependencies.foodLife.life.household?.portions)
    }

    private var recipeCard: RecipeCard? { model?.state.value }
    private var day: PlanDay? { plan.range?.days.first { $0.date == open.date } }
    private var planAllowsSwap: Bool { plan.canSwap(on: day) }
    private var isToday: Bool { open.date == plan.range?.from }
    private var showCalories: Bool { plan.summary(for: day)?.showCalories ?? false }

    private func content(_ meal: PlannedMeal, model: RecipeCardModel) -> some View {
        DishScene(path: meal.recipe.imagePath, look: .meal(meal.mealType), height: 400, backSymbol: "chevron.down", topInset: 20, bottom: 24) {
            if planAllowsSwap && !meal.isLogged { swapButton(meal) }
        } hero: {
            hero(meal)
        } sheet: {
            if let blurb = recipeCard?.description { KitchenNote(blurb) }
            numbers(meal)
            if let why = recipeCard?.whyLine ?? meal.note { RecipeWhy(text: why) }
            recipeBody(meal, model: model)
        }
        .safeAreaInset(edge: .bottom) { actions(meal) }
    }

    private func swapButton(_ meal: PlannedMeal) -> some View {
        Button { plan.askSwap(meal, on: open.date, from: .card) } label: {
            Label(String(localized: "plan.swap", defaultValue: "Swap"), systemImage: "arrow.left.arrow.right")
                .font(FATypography.sans(15, .medium, relativeTo: .subheadline))
                .padding(.horizontal, 16).frame(minHeight: 44)
                .background(Color(hex: 0x14120E, opacity: 0.42), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func hero(_ meal: PlannedMeal) -> some View {
        Text(slotLine(meal)).font(FATypography.sans(15, relativeTo: .subheadline))
        Text(meal.recipe.title).font(FATypography.display(32, relativeTo: .largeTitle))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
        if let times = RecipeWords.times(prep: meal.recipe.prepMinutes, cook: meal.recipe.cookMinutes) {
            Text(times).font(FATypography.sans(15, relativeTo: .subheadline))
        }
        if let swapped = meal.swappedLabel { Text(swapped).font(FATypography.sans(14, relativeTo: .subheadline)) }
        if meal.excluded {
            PlanWarning(text: String(localized: "plan.excluded", defaultValue: "This no longer fits your plan · swap it for another meal"), onDeep: true)
        }
    }

    /// Calories show only when the plan allows them.
    private func numbers(_ meal: PlannedMeal) -> some View {
        let kcal: Double? = showCalories ? (recipeCard?.nutrition?.kcal ?? meal.recipe.kcalPerServing) : nil
        return RecipeNumbers(kcal: kcal, nutrition: recipeCard?.nutrition)
    }

    private func slotLine(_ meal: PlannedMeal) -> String {
        guard isToday else { return meal.slotLabel }
        return meal.slotLabel + " · " + String(localized: "plan.recipe.today", defaultValue: "today")
    }

    @ViewBuilder
    private func recipeBody(_ meal: PlannedMeal, model: RecipeCardModel) -> some View {
        @Bindable var model = model
        switch model.state {
        case .loading:
            FALoadingState().frame(height: 160)
        case .failed(let error):
            KitchenProblem(title: String(localized: "recipe.error", defaultValue: "Couldn't load this recipe"), message: error.userMessage) {
                Task { await load() }
            }
        case .empty:
            FAEmptyState(title: String(localized: "recipe.unavailable.title", defaultValue: "Recipe not available"),
                         message: String(localized: "recipe.unavailable.message", defaultValue: "This recipe can't be shown right now. Your practitioner can tell you how to make it."),
                         systemImage: "book.closed")
        case .loaded(let card):
            makeIt(meal, model: model)
            RecipeIngredientList(card: card, servings: $model.servings)
            RecipeMethodList(steps: card.steps, part: $model.part)
            RecipeCoverage(nutrition: card.nutrition)
        }
    }

    // MARK: Make it…

    @ViewBuilder
    private func makeIt(_ meal: PlannedMeal, model: RecipeCardModel) -> some View {
        if planAllowsSwap, !model.versions.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                FuelHeading(String(localized: "recipe.makeIt", defaultValue: "Make it…"))
                FuelFlow { ForEach(model.versions) { option in versionChip(option, meal: meal, model: model) } }
                Text(String(localized: "recipe.makeIt.note", defaultValue: "Approved versions only. Your practitioner will see the change, and your grocery list updates."))
                    .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                if let message = model.errorMessage { PlanWarning(text: message) }
            }
        }
    }

    private func versionChip(_ option: RecipeLogic.VersionOption, meal: PlannedMeal, model: RecipeCardModel) -> some View {
        HStack(spacing: 6) {
            FuelChip(title: option.label) {
                Task { if await model.apply(option, meal: meal, date: open.date) { await plan.load(refresh: true) } }
            }
            .disabled(model.applyingVersion != nil)
            if model.applyingVersion == option.recipeId { ProgressView().controlSize(.small) }
        }
    }

    // MARK: Actions

    @ViewBuilder
    private func actions(_ meal: PlannedMeal) -> some View {
        if meal.isLogged {
            Label(String(localized: "plan.eaten", defaultValue: "Logged from your plan"), systemImage: "checkmark.circle.fill")
                .font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(HomeTheme.day.sheetTop)
        } else if isToday && !meal.excluded {
            FuelButton(title: String(localized: "plan.ateThis", defaultValue: "I ate this"), busy: plan.isBusy(meal.slotId)) {
                plan.ateThis(meal, on: open.date)
                dismiss()
            }
            .padding(.horizontal, 20).padding(.vertical, 10)
            .background(HomeTheme.day.sheetTop)
        }
    }
}
