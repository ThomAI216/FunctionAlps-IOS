import SwiftUI

/// Recipes from the member's book, side by side: they already leave out what the member avoids.
struct CoachRecipesCard: View {
    let card: CoachRecipes

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title = CoachCardWords.recipesTitle(card) {
                Text(title)
                    .font(FATypography.sans(14, relativeTo: .footnote))
                    .foregroundStyle(HomeTheme.day.muted)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(card.recipes) { recipe in
                        CoachRecipeTile(recipe: recipe, nutrient: card.nutrient)
                    }
                }
                // Every tile as tall as the tallest.
                .fixedSize(horizontal: false, vertical: true)
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            // The strip runs on to the edge of the screen instead of stopping at the answer's column.
            .scrollClipDisabled()
        }
    }
}

/// A recipe as its photo with its name on it. The heart is a button of its own on top.
struct CoachRecipeTile: View {
    let recipe: RecipeSuggestion
    let nutrient: String?

    @Environment(AppRouter.self) private var router
    @Environment(AppDependencies.self) private var dependencies
    @State private var favourite: Bool
    @State private var saving = false

    init(recipe: RecipeSuggestion, nutrient: String?) {
        self.recipe = recipe
        self.nutrient = nutrient
        _favourite = State(initialValue: recipe.favourite)
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button { router.push(.recipe(recipe.id)) } label: { tile }
                .buttonStyle(.plain)
            heart
        }
        .frame(width: 236)
    }

    private var tile: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        return words
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 260, maxHeight: .infinity, alignment: .bottomLeading)
            .background {
                ZStack {
                    CoachPhoto(path: recipe.imagePath)
                    LinearGradient(colors: [Color.black.opacity(0.05), Color.black.opacity(0.3), Color.black.opacity(0.8)], startPoint: .top, endPoint: .bottom)
                }
                .allowsHitTesting(false)
            }
            .clipShape(shape)
            .contentShape(shape)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(recipe.title)
                .font(FATypography.display(20, relativeTo: .title3))
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
            Text(CoachCardWords.recipeFacts(recipe, nutrient: nutrient))
                .font(FATypography.sans(14, relativeTo: .footnote))
            if let home = CoachCardWords.atHome(recipe) {
                Text(home).font(FATypography.sans(14, relativeTo: .footnote)).opacity(0.85)
            }
        }
        .foregroundStyle(Color.white)
        .multilineTextAlignment(.leading)
        .padding(.top, 48)
    }

    private var heart: some View {
        let label: String = favourite
            ? String(localized: "food.meal.unfavorite.a11y", defaultValue: "Remove \(recipe.title) from favorites")
            : String(localized: "food.meal.favorite.a11y", defaultValue: "Add \(recipe.title) to favorites")
        return Button { toggle() } label: {
            Image(systemName: favourite ? "heart.fill" : "heart")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.white)
                .frame(width: 44, height: 44)
                .background(Color.black.opacity(0.28), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(saving)
        .padding(8)
        .accessibilityLabel(label)
    }

    /// Shown at once; a save that fails puts the heart back.
    private func toggle() {
        let wanted = !favourite
        favourite = wanted
        saving = true
        Task {
            defer { saving = false }
            do {
                try await dependencies.foodLife.setFavourite(recipe.id, on: wanted)
            } catch {
                favourite = !wanted
            }
        }
    }
}
