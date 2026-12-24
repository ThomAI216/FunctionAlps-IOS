import SwiftUI

/// Today's drinks on the day's page, under the quality of the plate (owner, 2026-12-25): the sums, each one with its time and size, and their
/// usual ones to add. A drink opens as on the drinks page, "More" opens that page. Nothing yet: one quiet line with the way to add.
struct TodayDrinksSection: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var adding = false
    @State private var open: Drink?

    private var service: DrinksService { dependencies.drinks }

    var body: some View {
        // Not known yet, or a server without drinks: nothing is claimed.
        VStack(alignment: .leading, spacing: 14) {
            if let day = service.today {
                MacroSectionHead(title: DrinkWords.title) { router.push(.foodLife(.drinks)) }
                if day.drinks.isEmpty { empty } else { filled(day) }
                DrinkAddedLine(service: service)
            }
        }
        .fullScreenCover(isPresented: $adding) { DrinkPourScreen(service: service, day: service.todayKey) }
        .fullScreenCover(item: $open) { drink in DrinkPourScreen(service: service, day: service.todayKey, editing: drink) }
    }

    private var empty: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                Text(DrinkWords.empty).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted).fixedSize()
                Spacer(minLength: 8)
                add.fixedSize()
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(DrinkWords.empty).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
                add
            }
        }
    }

    private var add: some View {
        Button { adding = true } label: {
            Text(String(localized: "drinks.add", defaultValue: "Add a drink")).font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.green)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func filled(_ day: DrinkDay) -> some View {
        sums(DrinkLogic.sums(day))
        VStack(alignment: .leading, spacing: 0) {
            ForEach(day.drinks) { drink in
                DrinkRow(drink: drink) { open = drink }
                if drink.id != day.drinks.last?.id { PlanHairline() }
            }
        }
        DrinkQuickRow(service: service) { adding = true }
    }

    private func sums(_ sums: DrinkLogic.Sums) -> some View {
        let words = DrinkWords.sums(sums)
        return VStack(alignment: .leading, spacing: 3) {
            if !words.isEmpty { Text(words).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink) }
            if sums.caffeineMg >= 1 {
                Text(DrinkWords.caffeine(sums.caffeineMg)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}
