import Foundation
import Observation
import SwiftUI

/// The member's meal plan on Home. It is the Food tab's own `MealPlanViewModel`, with the toast that follows "I ate this" there.
@MainActor
@Observable
final class HomePlanModel {
    let plan: MealPlanViewModel
    private(set) var toast: FoodViewModel.RelogToast?

    private let meals: MealService
    /// A planned meal was logged (its id), or taken back (nil): Home reads the day again.
    private let onMealsChanged: @MainActor (String?) async -> Void
    @ObservationIgnored private var toastTask: Task<Void, Never>?

    init(_ dependencies: AppDependencies, onMealsChanged: @escaping @MainActor (String?) async -> Void) {
        plan = MealPlanViewModel(service: dependencies.mealPlan, life: dependencies.foodLife, meals: dependencies.meals, members: dependencies.members, auth: dependencies.auth)
        meals = dependencies.meals
        self.onMealsChanged = onMealsChanged
        plan.onLogged = { [weak self] id, name, kcal in self?.logged(id, name: name, kcal: kcal) }
        plan.onMealsChanged = { Task { await onMealsChanged(nil) } }
    }

    /// The first read is still on its way.
    var isReading: Bool {
        if case .loading = plan.plan { return true }
        return false
    }

    /// Read again behind the page: a failed read keeps what is there and says nothing, Home stands without a plan.
    func refresh() async {
        let message = plan.errorMessage
        await plan.load(refresh: true)
        plan.errorMessage = message
    }

    func undo() {
        guard let toast = dismissToast() else { return }
        Task {
            await meals.deleteRelogged(id: toast.mealId)
            await refresh()
            await onMealsChanged(nil)
        }
    }

    /// Takes the toast away and hands it over: "Adjust" opens its meal.
    @discardableResult
    func dismissToast() -> FoodViewModel.RelogToast? {
        toastTask?.cancel()
        defer { toast = nil }
        return toast
    }

    private func logged(_ id: String, name: String, kcal: Double?) {
        toastTask?.cancel()
        toast = FoodViewModel.RelogToast(mealId: id, name: name, kcal: kcal)
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
        Task { await onMealsChanged(id) }
    }
}

/// What the plan shows over Home: the recipe, as on the Food tab, and the toast with Undo.
struct HomePlanHost: ViewModifier {
    let plan: HomePlanModel?
    @Environment(AppRouter.self) private var router

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) { toast }
            .animation(.spring(duration: 0.35, bounce: 0.15), value: plan?.toast)
            .sheet(item: Binding(get: { plan?.plan.openMeal }, set: { plan?.plan.openMeal = $0 })) { open in
                if let plan { RecipeCardView(plan: plan.plan, open: open) }
            }
    }

    @ViewBuilder
    private var toast: some View {
        if let plan, let toast = plan.toast {
            RelogToast(name: toast.name, kcal: toast.kcal) {
                if let meal = plan.dismissToast() { router.push(.meal(meal.mealId)) }
            } onUndo: {
                plan.undo()
            }
            .padding(.horizontal, 16)
            .padding(.bottom, FASpacing.navBarClearance)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
