import SwiftUI

/// The next meal of the member's plan, wide, and in the same card what today already holds (owner, 2026-12-22): the photo melts into
/// a warm brown, a tap on it opens the recipe, the round tick is "I ate this", the small camera is the scan. Nothing to scan under it.
struct HomeRecipeBlock: View {
    @Bindable var plan: MealPlanViewModel
    let meal: PlannedMeal
    let date: String
    let scanTitle: String
    let bars: [HomeFuel.Bar]
    /// Said beside the food, never counted in its bars. 0 = nothing to say.
    var supplementNutrients = 0
    let onScan: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    private var hasPhoto: Bool { RecipePhoto.canShow(meal.recipe.imagePath) }
    private var moment: FoodDayMeal? { plan.todayDay.flatMap { plan.moments(of: $0)[meal.slotId] } }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                dish
                if !bars.isEmpty { soFar }
            }
            .padding(.bottom, bars.isEmpty ? 14 : 24)
            .modifier(HomeDeepCard(look: .recipe))
            if let message = plan.errorMessage {
                PlanNotice(message: message) { plan.errorMessage = nil }
            }
        }
        .task(id: meal.recipe.id) { await plan.loadNutrition(recipe: meal.recipe.id) }
    }

    // MARK: The dish

    private var dish: some View {
        Button { plan.openMeal = OpenMeal(slotId: meal.slotId, date: date) } label: {
            words
                .frame(maxWidth: .infinity, minHeight: hasPhoto ? 268 : 168, alignment: .bottomLeading)
                .overlay(alignment: .topLeading) { time.padding(.horizontal, 20).padding(.top, 20) }
                .background { photo }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([when, meal.recipe.title, grams].compactMap { $0 }.joined(separator: ". "))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(String(localized: "plan.openRecipe.hint", defaultValue: "Opens the recipe"))
        .overlay(alignment: .topTrailing) { camera.padding(.top, 12).padding(.trailing, 16) }
        .overlay(alignment: .bottomTrailing) {
            DishRoundButton(symbol: "checkmark", label: String(localized: "plan.ateThis", defaultValue: "I ate this"), size: 52, busy: plan.isBusy(meal.slotId)) {
                plan.ateThis(meal, on: date)
            }
            .accessibilityHint(meal.recipe.title)
            .padding(.bottom, 8).padding(.trailing, 18)
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 6) {
            time.hidden().padding(.bottom, 30)   // its place, so large words never run into it
            Text(meal.recipe.title).font(FATypography.display(27, relativeTo: .title2)).padding(.trailing, 68)
            if let grams { Text(grams).font(FATypography.sans(15, relativeTo: .subheadline)).padding(.trailing, 68) }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 8)
    }

    private var time: some View {
        Text(when).font(FATypography.sans(16, relativeTo: .callout))
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.trailing, 60)   // the camera's corner
    }

    @ViewBuilder
    private var photo: some View {
        if let path = meal.recipe.imagePath, hasPhoto {
            // Clear until it arrives, and if it never does: the card's own brown shows, not a hole.
            Color.clear
                .overlay { RecipePhoto(path: path, waiting: .clear) }
                .overlay { LinearGradient(stops: Self.shade, startPoint: .top, endPoint: .bottom) }
                .clipped()
                .mask { LinearGradient(stops: [.init(color: .black, location: 0.52), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private static let shade: [Gradient.Stop] = [
        .init(color: Color(hex: 0x14100C, opacity: 0.6), location: 0),
        .init(color: Color(hex: 0x14100C, opacity: 0.12), location: 0.34),
        .init(color: Color(hex: 0x18130E, opacity: 0.62), location: 0.7),
        .init(color: Color(hex: 0x18130E, opacity: 0.62), location: 1),
    ]

    private var camera: some View {
        Button(action: onScan) {
            Image(systemName: "camera").font(.system(size: 18, weight: .medium)).foregroundStyle(Color.white)
                .frame(width: 44, height: 44)
                .background(Color(hex: 0x14100C, opacity: 0.42), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(scanTitle)
    }

    /// "16:30, before training"; without a known time, the meal's own name.
    private var when: String { [moment?.at ?? meal.slotLabel, PlanWords.role(moment)].compactMap { $0 }.joined(separator: ", ") }

    private var grams: String? {
        switch HomeFood.grams(plan.nutrition[meal.recipe.id], portions: meal.portions, role: moment?.role) {
        case .carbsFat(let carbs, let fat): String(localized: "home.recipe.carbsFat", defaultValue: "\(carbs) g of carbs, \(fat) g of fat")
        case .proteinCarbs(let protein, let carbs): String(localized: "home.recipe.proteinCarbs", defaultValue: "\(protein) g of protein, \(carbs) g of carbs")
        case nil: nil
        }
    }

    // MARK: So far today

    private var soFar: some View {
        let rows = HomeFood.rows(bars, columns: typeSize >= .xxxLarge ? 1 : 2)
        return NavigationLink(value: Route.macros) {
            VStack(alignment: .leading, spacing: 18) {
                Text(String(localized: "food.soFar", defaultValue: "So far today"))
                    .font(FATypography.sans(15, relativeTo: .subheadline)).opacity(0.85)
                    .padding(.bottom, -6)
                ForEach(rows, id: \.first?.id) { row in
                    HStack(alignment: .top, spacing: 22) {
                        ForEach(row) { HomeFuelBar(item: $0, wide: true) }
                    }
                }
                if supplementNutrients > 0 { HomeSupplementsLine(count: supplementNutrients, size: 14) }
            }
            .padding(.horizontal, 20).padding(.top, 18)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
