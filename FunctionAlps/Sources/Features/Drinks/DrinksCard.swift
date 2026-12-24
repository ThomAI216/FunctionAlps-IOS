import SwiftUI

/// "Drinks" on the food page: the day so far as one moving card, their usual ones one tap away, and "+" for any other.
struct DrinksCard: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var choosing = false

    private var service: DrinksService { dependencies.drinks }

    var body: some View {
        VStack(spacing: 0) {
            if service.phase != .unavailable { card }
        }
        .task {
            await service.load()
            await service.loadPast()
        }
        .fullScreenCover(isPresented: $choosing) { DrinkPourScreen(service: service, day: service.todayKey).offGround() }
    }

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        return VStack(alignment: .leading, spacing: 16) {
            NavigationLink(value: Route.foodLife(.drinks)) { day }
                .buttonStyle(.plain)
            foot
        }
        .foregroundStyle(Color.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { FuelGround(.drinks) }
        .clipShape(shape)
        .contentShape(shape)
    }

    private var day: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(DrinkWords.title).font(FATypography.display(26, relativeTo: .title2)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold))
            }
            DrinkTotals(day: service.today, size: 48)
            DrinkStreamToday(points: DrinkLogic.points(service.today?.drinks ?? []), service: service)
                .frame(height: 132)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(DrinkWords.title + ". " + DrinkWords.spoken(service.today))
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var foot: some View {
        if case .failed(let message) = service.phase {
            VStack(alignment: .leading, spacing: 10) {
                PlanWarning(text: message, onDeep: true)
                PlanPill(title: String(localized: "action.retry", defaultValue: "Try again"), filled: false, onDeep: true) { Task { await service.load() } }
                    .frame(maxWidth: 200)
            }
        } else {
            DrinkQuickRow(service: service, onDeep: true) { choosing = true }
            DrinkAddedLine(service: service, onDeep: true)
        }
    }
}

/// The day's amount in a big thin number. Caffeine is spoken of only when it was late (owner, 2026-12-23: the hour matters, not the milligrams).
struct DrinkTotals: View {
    let day: DrinkDay?
    var size: CGFloat = 56
    var empty = DrinkWords.empty

    var body: some View {
        if let day, !day.drinks.isEmpty {
            let total = DrinkWords.amount(day.totalMl)
            VStack(alignment: .leading, spacing: 2) {
                FuelNumber(value: total.value, unit: total.unit, size: size)
                if let late = DrinkWords.late(day) {
                    Text(late).font(FATypography.sans(15, relativeTo: .subheadline)).fixedSize(horizontal: false, vertical: true)
                }
            }
        } else {
            Text(empty).font(FATypography.sans(16, relativeTo: .body))
        }
    }
}

/// Their usual drinks, one tap each, and the way to any other.
struct DrinkQuickRow: View {
    let service: DrinksService
    var onDeep = false
    var via: DrinkDraft.Via = .app
    let onMore: () -> Void

    var body: some View {
        FuelFlow {
            ForEach(service.quick, id: \.self) { usual in
                let name = DrinkWords.usual(usual, kind: service.kind(usual.key), french: Kitchen.french)
                FuelChip(title: name, onDeep: onDeep) { Task { await service.add(usual, via: via) } }
                    .opacity(service.adding == usual ? 0.5 : 1)
                    .accessibilityLabel(String(localized: "drinks.a11y.add", defaultValue: "Add \(name)"))
            }
            Button(action: onMore) {
                Image(systemName: "plus").font(.system(size: 17, weight: .medium))
                    .foregroundStyle(onDeep ? HomeTheme.day.ink : Color.white)
                    .frame(width: 44, height: 44)
                    .background(onDeep ? Color.white : HomeTheme.day.button, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "drinks.add", defaultValue: "Add a drink"))
        }
        .disabled(service.adding != nil)
    }
}

/// "Espresso added · Undo" or "3 × Espresso added · Undo", for a few seconds; or what went wrong.
struct DrinkAddedLine: View {
    let service: DrinksService
    var onDeep = false

    var body: some View {
        if let message = service.message {
            PlanWarning(text: message, onDeep: onDeep)
        } else if let drink = service.justAdded.last {
            let ids = service.justAdded.map(\.id)
            let name = (ids.count > 1 ? "\(ids.count) × " : "") + drink.name(french: Kitchen.french)
            HStack(spacing: 14) {
                Text(String(localized: "drinks.added", defaultValue: "\(name) added")).font(FATypography.sans(15, relativeTo: .subheadline))
                Button { Task { await service.undo() } } label: {
                    Text(String(localized: "food.relog.undo", defaultValue: "Undo")).font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                        .underline()
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .foregroundStyle(onDeep ? Color.white : HomeTheme.day.ink)
            .task(id: ids) {
                try? await Task.sleep(for: .seconds(8))
                if !Task.isCancelled { service.forgetAdded(ids) }
            }
        }
    }
}
