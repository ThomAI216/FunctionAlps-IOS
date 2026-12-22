import Observation
import SwiftUI

/// The swap candidates for one planned meal on one day. The server lists only recipes that fit this member
/// (their allergies and avoid list are a hard filter), same meal type first; "Any meal" widens it.
@MainActor
@Observable
final class SwapListModel {
    var state: Loadable<[SwapCandidate]> = .loading
    var anyMeal = false
    var applyingId: String?
    var errorMessage: String?
    /// The same dishes as the recipe book lists them: energy, price, what is at home. They arrive after the list.
    private(set) var listed: [String: RecipeSuggestion] = [:]

    private let service: MealPlanService
    private let life: FoodLifeService
    let meal: PlannedMeal
    let date: String

    init(service: MealPlanService, life: FoodLifeService, meal: PlannedMeal, date: String) {
        self.service = service
        self.life = life
        self.meal = meal
        self.date = date
    }

    func load() async {
        state = .loading
        do {
            let list = try await service.candidates(slotId: meal.slotId, date: date, anyMeal: anyMeal)
            let others = list.filter { !$0.isCurrent }
            state = others.isEmpty ? .empty : .loaded(others)
        } catch let error as AppError {
            state = .failed(error)
        } catch {
            state = .failed(.unknown(detail: String(describing: error)))
        }
    }

    /// A bonus: without it the rows only miss a line.
    func loadListed() async {
        let slot: String? = anyMeal ? nil : PlanRhythm.slot(meal.mealType)?.rawValue
        guard let found = try? await life.recipes(RecipeQuery(meal: slot, pantryFirst: true, limit: 60)) else { return }
        for recipe in found { listed[recipe.id] = recipe }
    }

    func setAnyMeal(_ on: Bool) {
        anyMeal = on
        Task { await load(); await loadListed() }
    }

    /// Applies the swap; true when the plan changed.
    func apply(_ candidate: SwapCandidate) async -> Bool {
        guard applyingId == nil else { return false }
        applyingId = candidate.recipeId
        defer { applyingId = nil }
        do {
            _ = try await service.swap(slotId: meal.slotId, recipeId: candidate.recipeId, date: date)
            return true
        } catch let error as AppError {
            errorMessage = error.userMessage
        } catch {
            errorMessage = String(describing: error)
        }
        return false
    }
}

/// "Tonight, instead of roast salmon": the meal in force on top, the dishes that can take its place under it.
struct SwapSheet: View {
    @State private var model: SwapListModel
    private let origin: SwapRequest.Origin
    let onDone: (Bool) -> Void
    @Environment(AppRouter.self) private var router

    init(service: MealPlanService, life: FoodLifeService, request: SwapRequest, onDone: @escaping (Bool) -> Void) {
        _model = State(initialValue: SwapListModel(service: service, life: life, meal: request.meal, date: request.date))
        origin = request.origin
        self.onDone = onDone
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                top
                KitchenSheet(bottom: 32) {
                    options
                    list
                    if origin == .list { fridge }
                }
            }
        }
        .ignoresSafeArea(edges: .top)
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .preferredColorScheme(.light)
        .task { await model.load() }
        .task { await model.loadListed() }
    }

    private var top: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Spacer()
                Button { onDone(false) } label: {
                    Image(systemName: "xmark").font(.system(size: 16, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .background(Color(hex: 0x14120E, opacity: 0.42), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "action.close", defaultValue: "Close"))
            }
            Spacer(minLength: 24)
            Text(String(localized: "swap.instead", defaultValue: "Instead of \(model.meal.recipe.title)")).font(FATypography.sans(15, relativeTo: .subheadline))
            Text(String(localized: "swap.title", defaultValue: "Swap \(model.meal.mealType.localizedName.lowercased())"))
                .font(FATypography.display(34, relativeTo: .largeTitle))
                .accessibilityAddTraits(.isHeader)
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 56)
        .frame(maxWidth: .infinity, minHeight: 270, alignment: .leading)
        .background { DishGround(path: model.meal.recipe.imagePath, look: .meal(model.meal.mealType)) }
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 12) {
            KitchenNote(String(localized: "swap.intro", defaultValue: "All of these fit your plan. Your practitioner will see the swap, and your grocery list updates."))
            Toggle(String(localized: "swap.anyMeal", defaultValue: "Any meal"), isOn: Binding(get: { model.anyMeal }, set: { model.setAnyMeal($0) }))
                .font(FATypography.sans(17, relativeTo: .body))
                .foregroundStyle(HomeTheme.day.ink)
                .tint(HomeTheme.day.button)
                .frame(minHeight: 44)
            if let message = model.errorMessage { PlanWarning(text: message) }
        }
    }

    @ViewBuilder
    private var list: some View {
        switch model.state {
        case .loading:
            FALoadingState().frame(height: 200)
        case .failed(let error):
            KitchenProblem(title: String(localized: "swap.error", defaultValue: "Couldn't load the options"), message: error.userMessage) {
                Task { await model.load() }
            }
        case .empty:
            KitchenProblem(title: String(localized: "swap.empty.title", defaultValue: "No other options"),
                           message: String(localized: "swap.empty.message", defaultValue: "Nothing else in the recipe library fits this meal right now."))
        case .loaded(let candidates):
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 14, alignment: .top)], alignment: .leading, spacing: 26) {
                ForEach(candidates) { candidate in
                    SwapDish(candidate: candidate, listed: model.listed[candidate.recipeId], look: .meal(model.meal.mealType),
                             busy: model.applyingId == candidate.recipeId, disabled: model.applyingId != nil) {
                        Task { if await model.apply(candidate) { onDone(true) } }
                    }
                }
            }
        }
    }

    /// The page behind the sheet can open the kitchen once the sheet is gone.
    private var fridge: some View {
        Button {
            onDone(false)
            router.push(.foodLife(.pantry))
        } label: {
            HStack(spacing: 14) {
                FAOrbMark(size: 84)
                VStack(alignment: .leading, spacing: 6) {
                    Text(String(localized: "swap.fridge", defaultValue: "Something else in mind?")).font(FATypography.display(23, relativeTo: .title3)).foregroundStyle(HomeTheme.day.ink)
                    Text(String(localized: "swap.fridge.line", defaultValue: "Tell me what is in your fridge")).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A dish that can take the meal's place.
private struct SwapDish: View {
    let candidate: SwapCandidate
    let listed: RecipeSuggestion?
    let look: FuelGround.Look
    let busy: Bool
    let disabled: Bool
    let onUse: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Color.clear
                .frame(height: 150)
                .overlay { picture }
                .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(candidate.title).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink).padding(.top, 6)
                ForEach(lines, id: \.self) { line in
                    Text(line).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            PlanPill(title: String(localized: "swap.use", defaultValue: "Use"), filled: false, busy: busy, disabled: disabled && !busy, action: onUse)
                .padding(.top, 6)
                .accessibilityHint(candidate.title)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var picture: some View {
        if let path = candidate.imagePath, RecipePhoto.canShow(path) { RecipePhoto(path: path) } else { FuelGround(look) }
    }

    private var lines: [String] {
        var out: [String] = []
        switch candidate.source {
        case .alternative: out.append(String(localized: "swap.source.alternative", defaultValue: "Suggested by your practitioner"))
        case .variant: if let version = RecipeLogic.versionLabel(candidate.variantKind) { out.append(version) }
        case .mine: out.append(String(localized: "swap.source.mine", defaultValue: "Your recipe"))
        case .prescribed, .library: break
        }
        var food: [String] = []
        if let kcal = listed?.kcal { food.append(String(localized: "plan.kcal", defaultValue: "\(Int(kcal.rounded())) kcal")) }
        if let protein = listed?.proteinG {
            let grams = Kitchen.whole(protein)
            food.append(String(localized: "recipes.protein", defaultValue: "\(grams) g protein"))
        }
        if !food.isEmpty { out.append(food.joined(separator: ", ")) }
        let time: [String?] = [PlanLogic.minutesLabel(candidate.totalMinutes), listed?.chfPerPortion.map(Kitchen.about)]
        let known = time.compactMap { $0 }
        if !known.isEmpty { out.append(known.joined(separator: ", ")) }
        if let home = Kitchen.atHome(listed?.atHome, of: listed?.needed) { out.append(home) }
        return out
    }
}
