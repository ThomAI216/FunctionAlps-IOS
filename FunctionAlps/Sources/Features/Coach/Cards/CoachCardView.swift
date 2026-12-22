import SwiftUI

/// One of Orbi's cards inside the conversation: a calm surface that leads to the page behind it. Writing (the heart,
/// "I ate this", a swap) happens only on the member's own tap, through the services.
struct CoachCardView: View {
    let card: CoachCard

    var body: some View {
        switch card {
        case .recipes(let recipes): CoachRecipesCard(card: recipes)
        case .nutrient(let nutrient): CoachNutrientCard(card: nutrient)
        case .macro(let macro): CoachMacroCard(macro: macro)
        case .today(let today): CoachTodayCard(card: today)
        case .nextMeal(let meal): CoachNextMealCard(card: meal)
        case .swap(let swap): CoachSwapCard(card: swap)
        case .pantry(let pantry): CoachPantryCard(card: pantry)
        case .groceries(let list): CoachGroceriesCard(card: list)
        case .day(let day): CoachDayCard(card: day)
        case .training(let training): CoachTrainingCard(card: training)
        case .budget(let budget): CoachBudgetCard(card: budget)
        case .prep(let prep): CoachPrepCard(card: prep)
        case .logMeal: CoachQuickCard(kind: .logMeal)
        case .menuScan: CoachQuickCard(kind: .menuScan)
        }
    }
}

/// A card on the moving colour, white on it. The whole card is one button.
struct CoachColourCard<Content: View>: View {
    let look: FuelGround.Look
    let action: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        Button(action: action) {
            content
                .foregroundStyle(Color.white)
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background { FuelGround(look) }
                .clipShape(shape)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
    }
}

/// A card on white glass. The whole card is one button.
struct CoachPaneCard<Content: View>: View {
    let action: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        Button(action: action) {
            content
                .foregroundStyle(HomeTheme.day.ink)
                .fuelPane(radius: 28, padding: 18)
        }
        .buttonStyle(.plain)
    }
}

/// A card's name with the small arrow that says it opens something.
struct CoachCardTitle: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(text)
                .font(FATypography.display(20, relativeTo: .title3))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .opacity(0.6)
                .accessibilityHidden(true)
        }
    }
}

/// A name on the left and what is known about it on the right.
struct CoachCardLine: View {
    let name: String
    let detail: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(name)
                .font(FATypography.sans(15, relativeTo: .subheadline))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let detail {
                Text(detail)
                    .font(FATypography.sans(14, relativeTo: .footnote))
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .opacity(0.75)
            }
        }
    }
}

/// A recipe's photo filling its frame, or the food pages' green when there is none.
struct CoachPhoto: View {
    let path: String?

    var body: some View {
        Color.clear
            .overlay {
                if let path, RecipePhoto.canShow(path) { RecipePhoto(path: path) } else { FuelGround(.green) }
            }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// A dish in a short list: its picture, its name, one fact.
struct CoachDishRow: View {
    let dish: CoachDish
    let detail: String?

    var body: some View {
        HStack(spacing: 12) {
            CoachPhoto(path: dish.imagePath)
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(dish.title)
                    .font(FATypography.sans(15, .medium, relativeTo: .subheadline))
                    .lineLimit(2)
                if let detail {
                    Text(detail)
                        .font(FATypography.sans(13, relativeTo: .footnote))
                        .foregroundStyle(HomeTheme.day.muted)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
    }
}
