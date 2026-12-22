import Observation
import SwiftUI

enum RecipeMethodPart: String, CaseIterable, Identifiable, Sendable {
    case preparation, cooking
    var id: String { rawValue }
    var title: String {
        switch self {
        case .preparation: String(localized: "recipe.preparation", defaultValue: "Preparation")
        case .cooking: String(localized: "recipe.cooking", defaultValue: "Cooking")
        }
    }
}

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

    func load(meal: PlannedMeal, canSwap: Bool, date: String) async {
        state = .loading
        do {
            if let card = try await service.recipe(id: meal.recipe.id) {
                state = .loaded(card)
                servings = RecipeLogic.defaultServings(meal: meal, recipe: card)
                part = RecipeLogic.method(steps: card.steps).preparation.isEmpty ? .cooking : .preparation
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
        .task(id: plan.meal(slotId: open.slotId, date: open.date)?.recipe.id) {
            guard let meal = plan.meal(slotId: open.slotId, date: open.date), let model else { return }
            await model.load(meal: meal, canSwap: planAllowsSwap, date: open.date)
        }
        .sheet(item: Binding(
            get: { plan.swapRequest?.origin == .card ? plan.swapRequest : nil },
            set: { if $0 == nil { plan.swapRequest = nil } }
        )) { request in
            SwapSheet(service: dependencies.mealPlan, request: request) { changed in
                plan.swapRequest = nil
                if changed { Task { await plan.load(refresh: true) } }
            }
            .presentationDetents([.large])
        }
    }

    private var recipeCard: RecipeCard? { model?.state.value }
    private var day: PlanDay? { plan.range?.days.first { $0.date == open.date } }
    private var planAllowsSwap: Bool { plan.canSwap(on: day) }
    private var isToday: Bool { open.date == plan.range?.from }
    private var showCalories: Bool { plan.summary(for: day)?.showCalories ?? false }

    @ViewBuilder
    private func content(_ meal: PlannedMeal, model: RecipeCardModel) -> some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    topBar
                    hero(meal)
                    if let why = (recipeCard?.whyLine ?? meal.note) { whyPane(why) }
                    recipeBody(meal, model: model)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            actions(meal)
        }
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.down").font(.system(size: 16, weight: .semibold)).foregroundStyle(HomeTheme.day.ink)
                    .frame(width: 44, height: 44)
                    .background(HomeTheme.day.chip, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "action.close", defaultValue: "Close"))
            Spacer()
        }
        .padding(.top, 8)
    }

    private func hero(_ meal: PlannedMeal) -> some View {
        let nutrition = recipeCard?.nutrition
        // Calories show only when the plan allows them.
        let kcal: Double? = showCalories ? (nutrition?.kcal ?? meal.recipe.kcalPerServing) : nil
        return VStack(alignment: .leading, spacing: 0) {
            if let path = meal.recipe.imagePath, RecipePhoto.canShow(path) {
                RecipePhotoBand(path: path, height: 200)
            }
            VStack(alignment: .leading, spacing: 10) {
                heroText(meal)
                if kcal != nil || nutrition != nil {
                    Text(String(localized: "recipe.nutrition", defaultValue: "Per serving"))
                        .font(FATypography.sans(13, relativeTo: .footnote)).opacity(0.75)
                        .padding(.top, 6)
                    PlanMacros(kcal: kcal, nutrition: nutrition, showsFibre: true)
                }
            }
            .padding(22)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fuelDeep(.kcal)
    }

    @ViewBuilder
    private func heroText(_ meal: PlannedMeal) -> some View {
        Text(slotLine(meal)).font(FATypography.sans(14, relativeTo: .subheadline)).opacity(0.75)
        Text(meal.recipe.title).font(FATypography.display(28, relativeTo: .title))
            .accessibilityAddTraits(.isHeader)
        if let blurb = recipeCard?.description {
            Text(blurb).font(FATypography.body).opacity(0.85)
        }
        if let times = timesLine(meal) {
            Text(times).font(FATypography.sans(13, relativeTo: .footnote)).opacity(0.75)
        }
        if meal.excluded {
            PlanWarning(text: String(localized: "plan.excluded", defaultValue: "This no longer fits your plan · swap it for another meal"), onDeep: true)
        }
    }

    private func slotLine(_ meal: PlannedMeal) -> String {
        guard isToday else { return meal.slotLabel }
        return meal.slotLabel + " · " + String(localized: "plan.recipe.today", defaultValue: "today")
    }

    private func timesLine(_ meal: PlannedMeal) -> String? {
        var parts: [String] = []
        if let prep = PlanLogic.minutesLabel(meal.recipe.prepMinutes) {
            parts.append(String(localized: "recipe.prepMeta", defaultValue: "Prep \(prep)"))
        }
        if let cook = PlanLogic.minutesLabel(meal.recipe.cookMinutes) {
            parts.append(String(localized: "recipe.cookMeta", defaultValue: "Cook \(cook)"))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func whyPane(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            paneTitle(String(localized: "recipe.why", defaultValue: "Why this meal"))
            Text(text).font(FATypography.body).foregroundStyle(HomeTheme.day.ink)
        }
        .fuelPane()
    }

    private func paneTitle(_ text: String) -> some View {
        Text(text).font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func recipeBody(_ meal: PlannedMeal, model: RecipeCardModel) -> some View {
        switch model.state {
        case .loading:
            FALoadingState().frame(height: 160)
        case .failed(let error):
            FAErrorState(title: String(localized: "recipe.error", defaultValue: "Couldn't load this recipe"), message: error.userMessage) {
                Task { await model.load(meal: meal, canSwap: planAllowsSwap, date: open.date) }
            }
            .frame(height: 240)
        case .empty:
            FAEmptyState(title: String(localized: "recipe.unavailable.title", defaultValue: "Recipe not available"),
                         message: String(localized: "recipe.unavailable.message", defaultValue: "This recipe can't be shown right now. Your practitioner can tell you how to make it."),
                         systemImage: "book.closed")
        case .loaded(let card):
            makeIt(meal, model: model)
            ingredients(card, model: model)
            method(card, model: model)
            coverageNote(card)
        }
    }

    // MARK: Make it…

    @ViewBuilder
    private func makeIt(_ meal: PlannedMeal, model: RecipeCardModel) -> some View {
        if planAllowsSwap, !model.versions.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                paneTitle(String(localized: "recipe.makeIt", defaultValue: "Make it…"))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(model.versions) { option in versionChip(option, meal: meal, model: model) }
                    }
                }
                Text(String(localized: "recipe.makeIt.note", defaultValue: "Approved versions only. Your practitioner will see the change, and your grocery list updates."))
                    .font(FATypography.caption).foregroundStyle(HomeTheme.day.muted)
                if let message = model.errorMessage {
                    PlanWarning(text: message)
                }
            }
            .fuelPane()
        }
    }

    private func versionChip(_ option: RecipeLogic.VersionOption, meal: PlannedMeal, model: RecipeCardModel) -> some View {
        Button {
            Task { if await model.apply(option, meal: meal, date: open.date) { await plan.load(refresh: true) } }
        } label: {
            HStack(spacing: 6) {
                if model.applyingVersion == option.recipeId { ProgressView().controlSize(.mini) }
                Text(option.label)
            }
            .font(FATypography.sans(14, .semibold, relativeTo: .subheadline))
            .foregroundStyle(HomeTheme.day.ink)
            .padding(.horizontal, 16).frame(minHeight: 44)
            .background(Color.white, in: Capsule())
            .overlay { Capsule().strokeBorder(HomeTheme.day.ink.opacity(0.1), lineWidth: 1) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(model.applyingVersion != nil)
    }

    // MARK: Ingredients

    private func ingredients(_ card: RecipeCard, model: RecipeCardModel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            paneTitle(String(localized: "recipe.ingredients", defaultValue: "Ingredients"))
            stepper(model)
            ForEach(card.ingredients) { line in
                ingredientRow(line, card: card, chosen: model.servings)
                if line.id != card.ingredients.last?.id { PlanHairline() }
            }
            if card.ingredients.isEmpty {
                Text(String(localized: "recipe.noIngredients", defaultValue: "No ingredient list for this recipe."))
                    .font(FATypography.callout).foregroundStyle(HomeTheme.day.muted)
            }
        }
        .fuelPane()
    }

    private func ingredientRow(_ line: RecipeIngredient, card: RecipeCard, chosen: Int) -> some View {
        let optional: String? = line.isOptional ? String(localized: "recipe.optional", defaultValue: "optional") : nil
        return HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(RecipeLogic.ingredientName(line)).font(FATypography.body).foregroundStyle(HomeTheme.day.ink)
                if let note = line.prepNote ?? optional {
                    Text(note).font(FATypography.caption).foregroundStyle(HomeTheme.day.muted)
                }
            }
            Spacer(minLength: 12)
            Text(RecipeLogic.quantityLabel(line, recipeServings: card.servings, chosen: chosen))
                .font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    private func stepper(_ model: RecipeCardModel) -> some View {
        HStack(spacing: 4) {
            Text(String(localized: "recipe.servings", defaultValue: "\(model.servings) servings"))
                .font(FATypography.sans(14, relativeTo: .subheadline)).monospacedDigit().foregroundStyle(HomeTheme.day.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            stepButton("minus", label: String(localized: "recipe.servings.less", defaultValue: "Fewer servings"),
                       disabled: model.servings <= RecipeLogic.servingsRange.lowerBound) {
                model.servings = max(RecipeLogic.servingsRange.lowerBound, model.servings - 1)
            }
            stepButton("plus", label: String(localized: "recipe.servings.more", defaultValue: "More servings"),
                       disabled: model.servings >= RecipeLogic.servingsRange.upperBound) {
                model.servings = min(RecipeLogic.servingsRange.upperBound, model.servings + 1)
            }
        }
        .padding(.vertical, 6)
    }

    private func stepButton(_ symbol: String, label: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(HomeTheme.day.ink)
                .frame(width: 44, height: 44)
                .background(Color.white, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
        .accessibilityLabel(label)
    }

    // MARK: Method

    @ViewBuilder
    private func method(_ card: RecipeCard, model: RecipeCardModel) -> some View {
        let m = RecipeLogic.method(steps: card.steps)
        if !m.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                paneTitle(String(localized: "recipe.method", defaultValue: "Steps"))
                if m.isSplit {
                    FASegmentedControl(options: RecipeMethodPart.allCases, selection: model.part, title: \.title) { model.part = $0 }
                }
                steps(shownSteps(m, part: model.part))
            }
            .fuelPane()
        }
    }

    private func shownSteps(_ m: RecipeLogic.Method, part: RecipeMethodPart) -> [String] {
        guard m.isSplit else { return m.all }
        return part == .preparation ? m.preparation : m.cooking
    }

    private func steps(_ list: [String]) -> some View {
        ForEach(Array(list.enumerated()), id: \.offset) { index, step in
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(verbatim: "\(index + 1)").font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
                    .frame(minWidth: 20, alignment: .trailing)
                Text(step).font(FATypography.body).foregroundStyle(HomeTheme.day.ink)
            }
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: Notes

    /// How much of the per-serving figures the ingredients' data could measure.
    @ViewBuilder
    private func coverageNote(_ card: RecipeCard) -> some View {
        if let n = card.nutrition, n.total > 0 {
            Text(String(localized: "recipe.coverage", defaultValue: "Measured for \(n.measured) of \(n.total) nutrients; \(n.wellCovered) are fully covered by the ingredients' data. A nutrient with no data is left out, never counted as zero."))
                .font(FATypography.caption).foregroundStyle(HomeTheme.day.muted)
                .padding(.horizontal, 6)
        }
    }

    // MARK: Actions

    @ViewBuilder
    private func actions(_ meal: PlannedMeal) -> some View {
        HStack(spacing: 10) {
            if meal.isLogged {
                Label(String(localized: "plan.eaten", defaultValue: "Logged from your plan"), systemImage: "checkmark.circle.fill")
                    .font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if isToday && !meal.excluded {
                PlanPill(title: String(localized: "plan.ateThis", defaultValue: "I ate this"), busy: plan.isBusy(meal.slotId)) {
                    plan.ateThis(meal, on: open.date)
                    dismiss()
                }
            }
            if planAllowsSwap && !meal.isLogged {
                PlanPill(title: String(localized: "plan.swap", defaultValue: "Swap"), filled: false) {
                    plan.askSwap(meal, on: open.date, from: .card)
                }
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 10)
    }
}
