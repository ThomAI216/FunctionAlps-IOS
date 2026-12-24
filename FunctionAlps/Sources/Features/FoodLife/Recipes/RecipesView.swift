import SwiftUI

/// The recipe book: search, what one feels like, then the dishes as wide photo cards.
struct RecipesView: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var model: RecipesViewModel?

    var body: some View {
        FuelScene(title: String(localized: "recipes.title", defaultValue: "Recipes"), look: .energy) {
            Text(String(localized: "food.recipes.line", defaultValue: "Something good, with what you have")).font(FATypography.sans(16, relativeTo: .body))
            KitchenSteam().frame(height: 96)
            KitchenPhotoLink(title: String(localized: "kitchen.photo.recipe", defaultValue: "Photograph a recipe"), page: .recipePhoto)
        } sheet: {
            if let model { RecipeBook(model: model) } else { FALoadingState().frame(height: 200) }
        }
        .task {
            if model == nil { model = RecipesViewModel(service: dependencies.foodLife, auth: dependencies.auth) }
        }
        .task { await dependencies.foodLife.learnPhotos() }
    }
}

private struct RecipeBook: View {
    @Bindable var model: RecipesViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            RecipeSearchField(text: $model.filter.text, busy: model.searching)
            filters
            if let message = model.errorMessage {
                PlanNotice(message: message) { model.errorMessage = nil }
            }
            if model.filter.isOpen, !model.own.isEmpty { own }
            results
        }
        .task { await model.loadOwn() }
        .task(id: model.filter) { await model.load(settle: !model.filter.text.isEmpty) }
    }

    // MARK: Filters

    private var filters: some View {
        VStack(alignment: .leading, spacing: 10) {
            row {
                ForEach([LifeMeal.Slot.breakfast, .lunch, .dinner, .snack], id: \.self) { slot in
                    FuelChip(title: DayWords.meal(slot), on: model.filter.meal == slot) {
                        model.filter.meal = model.filter.meal == slot ? nil : slot
                    }
                }
            }
            row {
                FuelChip(title: String(localized: "recipes.filter.home", defaultValue: "At home first"), on: model.filter.homeFirst) { model.filter.homeFirst.toggle() }
                FuelChip(title: String(localized: "recipes.filter.quick", defaultValue: "Under 20 minutes"), on: model.filter.quick) { model.filter.quick.toggle() }
                FuelChip(title: String(localized: "recipes.filter.vegetarian", defaultValue: "Vegetarian"), on: model.filter.vegetarian) { model.filter.vegetarian.toggle() }
                FuelChip(title: String(localized: "recipes.filter.children", defaultValue: "For children"), on: model.filter.children) { model.filter.children.toggle() }
                FuelChip(title: String(localized: "recipes.filter.ahead", defaultValue: "To cook ahead"), on: model.filter.ahead) { model.filter.ahead.toggle() }
            }
            Text(String(localized: "recipes.richIn", defaultValue: "Rich in")).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                .padding(.top, 6)
            row {
                ForEach(RecipesLogic.nutrients) { nutrient in
                    FuelChip(title: nutrient.name, on: model.filter.nutrient == nutrient.key) {
                        model.filter.nutrient = model.filter.nutrient == nutrient.key ? nil : nutrient.key
                    }
                }
            }
        }
    }

    /// One line that scrolls to the screen's edges.
    private func row(@ViewBuilder _ chips: () -> some View) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) { chips() }.padding(.horizontal, 20)
        }
        .padding(.horizontal, -20)
    }

    // MARK: The member's own

    private var own: some View {
        VStack(alignment: .leading, spacing: 4) {
            FuelHeading(String(localized: "recipes.own", defaultValue: "Your own recipes"))
            ForEach(model.own) { recipe in
                KitchenLink(title: recipe.title, line: line(recipe), route: .recipe(recipe.id))
                if recipe.id != model.own.last?.id { PlanHairline() }
            }
        }
    }

    private func line(_ recipe: OwnRecipe) -> String {
        [PlanLogic.minutesLabel(recipe.cookMinutes), recipe.servings.map(Kitchen.portionsText)].compactMap { $0 }.joined(separator: ", ")
    }

    // MARK: Results

    @ViewBuilder
    private var results: some View {
        switch model.state {
        case .loading:
            FALoadingState().frame(height: 200)
        case .failed(let error):
            KitchenProblem(title: String(localized: "recipes.error", defaultValue: "I can't open the recipes"), message: error.userMessage) {
                Task { await model.load(settle: false) }
            }
        case .empty:
            nothing
        case .loaded(let recipes):
            list(recipes)
        }
    }

    @ViewBuilder
    private var nothing: some View {
        if model.filter.isOpen {
            KitchenProblem(title: String(localized: "recipes.empty.title", defaultValue: "No recipes yet"),
                           message: String(localized: "recipes.empty.line", defaultValue: "They appear here once your practitioner opens the recipe book for you."))
        } else {
            KitchenProblem(title: String(localized: "recipes.none.title", defaultValue: "Nothing like that"),
                           message: String(localized: "recipes.none.line", defaultValue: "Try fewer filters, or another word."))
            PlanPill(title: String(localized: "recipes.none.clear", defaultValue: "Clear the filters"), filled: false) { model.filter = RecipeFilter() }
        }
    }

    @ViewBuilder
    private func list(_ recipes: [RecipeSuggestion]) -> some View {
        // The member's own stand in their list, not a second time in the book.
        let mine: Set<String> = model.filter.isOpen ? Set(model.own.map(\.id)) : []
        let recipes = recipes.filter { !mine.contains($0.id) }
        let loved: [RecipeSuggestion] = model.filter.isOpen ? recipes.filter { model.isFavourite($0) } : []
        let others: [RecipeSuggestion] = loved.isEmpty ? recipes : recipes.filter { !model.isFavourite($0) }
        if !loved.isEmpty { section(String(localized: "recipes.favourites", defaultValue: "Your favourites"), loved) }
        if !others.isEmpty {
            section(model.filter.isOpen ? String(localized: "pantry.allRecipes", defaultValue: "All recipes") : nil, others)
        }
        if model.hasMore {
            PlanPill(title: String(localized: "recipes.more", defaultValue: "Show more"), filled: false, busy: model.searching) {
                model.filter.limit += RecipeFilter.page
            }
        }
    }

    private func section(_ title: String?, _ recipes: [RecipeSuggestion]) -> some View {
        LazyVStack(alignment: .leading, spacing: 14) {
            if let title { FuelHeading(title) }
            ForEach(recipes) { recipe in
                RecipeSuggestionCard(recipe: recipe, nutrient: model.filter.nutrient, height: 210)
                    .overlay(alignment: .topTrailing) { heart(recipe) }
            }
        }
    }

    private func heart(_ recipe: RecipeSuggestion) -> some View {
        RecipeHeart(on: model.isFavourite(recipe)) { model.toggleFavourite(recipe) }.padding(14)
    }
}

/// The search line of the book.
private struct RecipeSearchField: View {
    @Binding var text: String
    let busy: Bool
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .regular)).foregroundStyle(HomeTheme.day.green)
                .accessibilityHidden(true)
            TextField(String(localized: "recipes.search", defaultValue: "A dish or a food"), text: $text)
                .font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                .focused($focused)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if busy {
                ProgressView().controlSize(.small)
            } else if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(HomeTheme.day.muted)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "recipes.search.clear", defaultValue: "Clear the search"))
            }
        }
        .padding(.leading, 20).padding(.trailing, 10)
        .frame(minHeight: 56)
        .modifier(HomeGlass(theme: .day, radius: 28))
        .contentShape(Capsule())
        .onTapGesture { focused = true }
    }
}

/// A heart on a photo.
struct RecipeHeart: View {
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: on ? "heart.fill" : "heart").font(.system(size: 18, weight: .medium)).foregroundStyle(Color.white)
                .frame(width: 44, height: 44)
                .background(Color(hex: 0x14120E, opacity: 0.42), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "recipes.heart", defaultValue: "Favourite"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A recipe of the book, opened by a tap: photo, name, minutes and protein, what is at home, about what it costs.
struct RecipeSuggestionCard: View {
    let recipe: RecipeSuggestion
    /// The catalogue key asked for, whose amount shows on the card.
    var nutrient: String? = nil
    var height: CGFloat = 180

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 36, style: .continuous) }

    var body: some View {
        NavigationLink(value: Route.recipe(recipe.id)) {
            VStack(alignment: .leading, spacing: 4) {
                Spacer(minLength: 48)
                Text(recipe.title).font(FATypography.display(24, relativeTo: .title2))
                ForEach(lines, id: \.self) { line in
                    Text(line).font(FATypography.sans(15, relativeTo: .subheadline)).opacity(0.94)
                }
            }
            .multilineTextAlignment(.leading)
            .foregroundStyle(Color.white)
            .padding(20)
            .frame(maxWidth: .infinity, minHeight: height, alignment: .bottomLeading)
            .background { DishGround(path: recipe.imagePath, look: .recipe(tags: recipe.tags)) }
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityHint(String(localized: "plan.openRecipe.hint", defaultValue: "Opens the recipe"))
    }

    private var lines: [String] {
        var first: [String] = []
        if let minutes = PlanLogic.minutesLabel(recipe.totalMinutes) { first.append(minutes) }
        if let amount = nutrientText {
            first.append(amount)
        } else if let protein = recipe.proteinG {
            let grams = Kitchen.whole(protein)
            first.append(String(localized: "recipes.protein", defaultValue: "\(grams) g protein"))
        }
        var second: [String] = []
        if let home = Kitchen.atHome(recipe.atHome, of: recipe.needed) { second.append(home) }
        if let chf = recipe.chfPerPortion { second.append(Kitchen.aboutPortion(chf)) }
        return [first, second].filter { !$0.isEmpty }.map { $0.joined(separator: ", ") }
    }

    private var nutrientText: String? {
        guard let key = nutrient, let amount = recipe.nutrientAmount, let asked = RecipesLogic.nutrients.first(where: { $0.key == key }) else { return nil }
        let digits = amount < 10 ? 1 : 0
        let number = GroceryLogic.number(amount, maxFraction: digits)
        return "\(asked.name) \(number) \(RecipesLogic.unit(of: asked.field))"
    }
}
