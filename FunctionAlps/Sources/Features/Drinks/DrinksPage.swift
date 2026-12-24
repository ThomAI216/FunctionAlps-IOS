import SwiftUI

/// A day's drinks: the drawing, each one with its time and amount, and about what was in them, as plain numbers.
struct DrinksPage: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var yesterday = false
    @State private var adding = false
    @State private var open: Drink?

    private var service: DrinksService { dependencies.drinks }
    private var key: String { yesterday ? service.yesterdayKey : service.todayKey }
    private var day: DrinkDay? { service.days[key] }

    var body: some View {
        FuelScene(title: DrinkWords.title, look: .drinks) {
            hero
        } sheet: {
            sheet
        }
        .task {
            await service.load()
            await service.loadPast()
        }
        .task(id: yesterday) { if yesterday { await service.loadDay(service.yesterdayKey) } }
        .fullScreenCover(isPresented: $adding) { DrinkPourScreen(service: service, day: key) }
        .fullScreenCover(item: $open) { drink in DrinkPourScreen(service: service, day: key, editing: drink) }
        #if DEBUG
        .task { if ShowcaseDrinks.opensSheet { adding = true } }
        #endif
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 8) {
                FuelChip(title: String(localized: "day.today", defaultValue: "Today"), on: !yesterday, onDeep: true) { yesterday = false }
                FuelChip(title: String(localized: "day.yesterday", defaultValue: "Yesterday"), on: yesterday, onDeep: true) { yesterday = true }
            }
            VStack(alignment: .leading, spacing: 18) {
                DrinkTotals(day: day, empty: yesterday ? String(localized: "drinks.empty.yesterday", defaultValue: "Nothing noted yesterday") : DrinkWords.empty)
                stream.frame(height: 210)
            }
        }
        .padding(.top, 10)
    }

    @ViewBuilder
    private var stream: some View {
        let points = DrinkLogic.points(day?.drinks ?? [])
        if yesterday { DrinkStream(points: points) } else { DrinkStreamToday(points: points, service: service) }
    }

    @ViewBuilder
    private var sheet: some View {
        switch service.phase {
        case .idle, .loading:
            KitchenNote(String(localized: "drinks.loading", defaultValue: "Reading your drinks…"))
        case .failed(let message):
            KitchenProblem(title: String(localized: "drinks.failed", defaultValue: "I couldn't read your drinks"), message: message) { Task { await service.load() } }
        case .unavailable:
            KitchenProblem(title: String(localized: "drinks.failed", defaultValue: "I couldn't read your drinks"), message: AppError.notFound.userMessage) { Task { await service.load() } }
        case .loaded:
            loaded
        }
    }

    @ViewBuilder
    private var loaded: some View {
        VStack(alignment: .leading, spacing: 10) {
            if yesterday {
                FuelButton(title: String(localized: "drinks.add", defaultValue: "Add a drink")) { adding = true }
            } else {
                DrinkQuickRow(service: service) { adding = true }
            }
            DrinkAddedLine(service: service)
        }
        if let day, !day.drinks.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(day.drinks) { drink in
                    DrinkRow(drink: drink) { open = drink }
                    if drink.id != day.drinks.last?.id { PlanHairline() }
                }
            }
            DrinkFigures(day: day)
        } else if day != nil {
            KitchenNote(String(localized: "drinks.page.empty", defaultValue: "Add what you drink, with its time. A coffee, a glass of water, anything."))
        }
    }
}

/// "07:30 · Cappuccino", its amount and its espressos.
struct DrinkRow: View {
    let drink: Drink
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Text(DialClock.text(DrinkLogic.minute(of: drink.takenAt))).font(.system(size: 20, weight: .light)).monospacedDigit()
                    .foregroundStyle(HomeTheme.day.ink)
                VStack(alignment: .leading, spacing: 2) {
                    Text(drink.name(french: Kitchen.french)).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    Text(DrinkWords.line(drink)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 10)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(String(localized: "drinks.row.hint", defaultValue: "Change the amount or the time, or remove it"))
    }
}

/// Caffeine, sugar and alcohol of the day, side by side in the same ink: what is not there is left out.
private struct DrinkFigures: View {
    let day: DrinkDay

    private struct Line: Identifiable { let id: String; let value: String }

    private var lines: [Line] {
        var out: [Line] = []
        if let shots = day.espressos, shots > 0 { out.append(Line(id: String(localized: "drinks.espressos.day", defaultValue: "Espressos"), value: DrinkWords.number(shots))) }
        if day.caffeineMg >= 1 { out.append(Line(id: String(localized: "drinks.caffeine", defaultValue: "Caffeine"), value: DrinkWords.aboutMg(day.caffeineMg))) }
        if day.sugarG >= 0.5 { out.append(Line(id: String(localized: "drinks.sugar", defaultValue: "Sugar"), value: DrinkWords.aboutG(day.sugarG))) }
        if day.alcoholG >= 0.5 { out.append(Line(id: String(localized: "pill.alcohol", defaultValue: "Alcohol"), value: DrinkWords.aboutG(day.alcoholG))) }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !lines.isEmpty || day.caffeineUnknown > 0 {
                FuelHeading(String(localized: "drinks.inside", defaultValue: "What was in them"))
                ForEach(lines) { line in
                    HStack(alignment: .firstTextBaseline) {
                        Text(line.id).font(FATypography.sans(17, relativeTo: .body))
                        Spacer(minLength: 12)
                        Text(line.value).font(.system(size: 20, weight: .light)).monospacedDigit()
                    }
                    .foregroundStyle(HomeTheme.day.ink)
                    .frame(minHeight: 40)
                    .accessibilityElement(children: .combine)
                }
                if day.caffeineUnknown > 0 { KitchenNote(DrinkWords.unknown(day.caffeineUnknown)) }
                Text(String(localized: "drinks.sources.studies", defaultValue: "Average figures from EFSA, the BfR, the USDA, CIQUAL and the Swiss food composition database; for maté, matcha and cold brew, from published studies. Your cup may hold more or less."))
                    .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
