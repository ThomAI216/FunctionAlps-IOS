import SwiftUI

/// Meal cards under one another, in the order given, one unfolded at a time. Each card is worked out only when it comes on the page.
struct MealCardList: View {
    let meals: [MealLog]
    let profile: MemberProfile?
    /// `YYYY-MM-DD`
    let today: String
    let felt: (MealLog) -> MealFeltWord?
    /// What the list adds to a card's long press; nothing on Trends.
    var more: (MealLog) -> MealCardMore? = { _ in nil }

    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pageScroll) private var pageScroll
    @State private var open: String?

    var body: some View {
        LazyVStack(spacing: 12) {
            ForEach(meals) { meal in card(meal).id(Self.anchor(meal.id)) }
        }
        #if DEBUG
        .onAppear { if Showcase.opensMeal, open == nil { open = meals.first(where: \.isAnalysed)?.id } }
        #endif
    }

    private func card(_ meal: MealLog) -> some View {
        MealCard(
            content: MealCardContent(meal: meal, felt: felt(meal), profile: profile, today: today),
            open: open == meal.id,
            more: more(meal),
            onToggle: { toggle(meal.id) },
            onPage: { router.push(.meal(meal.id)) },
            onReact: { react(meal.id) }
        )
    }

    private static func anchor(_ id: String) -> String { "meal.card.\(id)" }

    private var motion: Animation? { reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.88) }

    private func toggle(_ id: String) {
        let before = open
        withAnimation(motion) { open = before == id ? nil : id }
        // What folded above took its height away: the page goes with the card that was touched.
        guard let above = meals.firstIndex(where: { $0.id == before }), let touched = meals.firstIndex(where: { $0.id == id }),
              above < touched, let pageScroll else { return }
        Task { @MainActor in
            withAnimation(motion) { pageScroll.scrollTo(Self.anchor(id), anchor: UnitPoint(x: 0.5, y: 0.14)) }
        }
    }

    /// The meal's page, at "How did it go?".
    private func react(_ id: String) {
        router.pendingRateMealId = id
        router.push(.meal(id))
    }
}
