import SwiftUI

/// Drinks on Home, in one line and one row: what today holds, their usual ones one tap away. It stands on Home's sheet, by day
/// and in the evening. Not placed yet: `HomeDrinksRow(theme: theme)` belongs under the day card (docs/FOOD_LIFE.md, "Drinks").
struct HomeDrinksRow: View {
    let theme: HomeTheme
    @Environment(AppDependencies.self) private var dependencies
    @State private var choosing = false

    private var service: DrinksService { dependencies.drinks }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if service.phase == .loaded {
                NavigationLink(value: Route.foodLife(.drinks)) { line }
                    .buttonStyle(.plain)
                DrinkQuickRow(service: service, onDeep: theme.dark, via: .home) { choosing = true }
                DrinkAddedLine(service: service, onDeep: theme.dark)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task { await service.load() }
        .fullScreenCover(isPresented: $choosing) { DrinkPourScreen(service: service, day: service.todayKey, via: .home) }
    }

    private var line: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(DrinkWords.title).font(FATypography.display(23, relativeTo: .title3)).foregroundStyle(theme.ink)
            Text(DrinkWords.spoken(service.today)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(theme.muted)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.green)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
