import SwiftUI

/// "Drinks" on the food page and on the day's page: the same timeline, smaller, with the counters and the four buttons. A touch on it opens the page.
struct DrinksCard: View {
    /// On the day's page it waits until the day is known: nothing is claimed before.
    var waits = false
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var pour: DrinkOpening?

    private var service: DrinksService { dependencies.drinks }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 36, style: .continuous) }

    var body: some View {
        DrinkDayReader { timeline, drinks in
            VStack(spacing: 0) {
                if service.phase != .unavailable, !waits || service.today != nil { card(timeline, drinks) }
            }
        }
        .fullScreenCover(item: $pour) { what in DrinkPourScreen(service: service, day: service.todayKey, first: what.first).offGround() }
    }

    private func card(_ timeline: DrinkTimeline, _ drinks: [Drink]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // One button as large as what it shows; the four under it are their own.
            Button { router.push(.foodLife(.drinks)) } label: { day(timeline, drinks) }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(DrinkWords.title + ". " + (drinks.isEmpty ? DrinkWords.empty : DrinkWords.counted(DrinkCounts(drinks))))
                .accessibilityAddTraits(.isButton)
            foot(timeline)
        }
        .foregroundStyle(Color.white)
        .padding(.top, 20)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { FuelGround(.drinks) }
        .clipShape(shape)
        .contentShape(shape)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private func day(_ timeline: DrinkTimeline, _ drinks: [Drink]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .bottom, spacing: 12) {
                    title.fixedSize()
                    Spacer(minLength: 0)
                    counters(drinks)
                }
                VStack(alignment: .leading, spacing: 10) {
                    title
                    counters(drinks)
                }
            }
            .padding(.horizontal, 20)
            DrinkTimelineView(timeline: timeline, service: service, small: true, chosen: .constant(nil)).padding(.horizontal, 8)
                .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
    }

    private var title: some View { Text(DrinkWords.title).font(FATypography.display(27, relativeTo: .title2)) }

    @ViewBuilder
    private func counters(_ drinks: [Drink]) -> some View {
        if service.today != nil { DrinkCounters(drinks: drinks, service: service) }
    }

    @ViewBuilder
    private func foot(_ timeline: DrinkTimeline) -> some View {
        if case .failed(let message) = service.phase {
            VStack(alignment: .leading, spacing: 10) {
                PlanWarning(text: message, onDeep: true)
                PlanPill(title: String(localized: "action.retry", defaultValue: "Try again"), filled: false, onDeep: true) { Task { await service.load() } }
                    .frame(maxWidth: 200)
            }
            .padding(.horizontal, 20)
        } else {
            DrinkButtonsRow(service: service) { pour = DrinkOpening(first: $0) }
                .padding(.horizontal, 12)
            DrinkAddedLine(service: service).padding(.horizontal, 20)
            // Wherever the course of alcohol is drawn, this stands under it.
            if !timeline.alcohol.isEmpty {
                Text(DrinkEffectWords.driving).font(FATypography.sans(12.5, relativeTo: .footnote)).opacity(0.92)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 20)
            }
        }
    }
}

/// "Espresso added · Undo" or "3 × Espresso added · Undo", for a few seconds; or what went wrong.
struct DrinkAddedLine: View {
    let service: DrinksService

    var body: some View {
        if let message = service.message {
            PlanWarning(text: message, onDeep: true)
        } else if let drink = service.justAdded.last {
            let ids = service.justAdded.map(\.id)
            let name = (ids.count > 1 ? "\(ids.count) × " : "") + drink.name(french: Kitchen.french)
            HStack(spacing: 14) {
                Text(String(localized: "drinks.added", defaultValue: "\(name) added")).font(FATypography.sans(15, relativeTo: .subheadline))
                Button { Task { await service.undo() } } label: {
                    Text(String(localized: "food.relog.undo", defaultValue: "Undo")).font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                        .underline()
                        .fixedSize()
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .foregroundStyle(Color.white)
            .task(id: ids) {
                try? await Task.sleep(for: .seconds(8))
                if !Task.isCancelled { service.forgetAdded(ids) }
            }
        }
    }
}
