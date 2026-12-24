import Foundation
import Observation

@MainActor
@Observable
final class RecipesViewModel {
    var filter = RecipeFilter()
    private(set) var state: Loadable<[RecipeSuggestion]> = .loading
    /// A search is running over the recipes already on screen.
    private(set) var searching = false
    /// Hearts tapped here, before the next read says the same.
    private var hearts: [String: Bool] = [:]
    var errorMessage: String?

    private let service: FoodLifeService
    private let auth: AuthService

    init(service: FoodLifeService, auth: AuthService) {
        self.service = service
        self.auth = auth
    }

    var own: [OwnRecipe] { service.ownRecipes ?? [] }

    /// The book is there without them: a failed read is only logged.
    func loadOwn() async {
        do { try await service.loadOwnRecipes() } catch {
            guard !Task.isCancelled else { return }
            Log.error(Kitchen.appError(error), in: Log.data, context: "recipes.own")
        }
    }

    func isFavourite(_ recipe: RecipeSuggestion) -> Bool { hearts[recipe.id] ?? recipe.favourite }

    /// More may exist when the page came back full.
    var hasMore: Bool { (state.value?.count ?? 0) >= filter.limit }

    /// Called for every new filter; `settle` waits for the typing to stop.
    func load(settle: Bool) async {
        let asked = filter
        if settle {
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
        }
        if state.value == nil { state = .loading }
        searching = true
        defer { searching = false }
        do {
            let list = try await service.recipes(asked.query)
            guard !Task.isCancelled, asked == filter else { return }
            state = list.isEmpty ? .empty : .loaded(list)
        } catch {
            guard !Task.isCancelled, asked == filter else { return }
            let app = Kitchen.appError(error)
            Log.error(app, in: Log.data, context: "recipes")
            if case .unauthorized = app { await auth.handleUnauthorized() }
            state = .failed(app)
        }
    }

    func toggleFavourite(_ recipe: RecipeSuggestion) {
        let on = !isFavourite(recipe)
        hearts[recipe.id] = on
        errorMessage = nil
        Task {
            do {
                try await service.setFavourite(recipe.id, on: on)
            } catch {
                hearts[recipe.id] = !on
                errorMessage = Kitchen.message(error)
            }
        }
    }
}
