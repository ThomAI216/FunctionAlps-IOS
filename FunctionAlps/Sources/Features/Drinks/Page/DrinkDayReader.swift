import SwiftUI

/// One day of drinks, read and kept up to date for whoever shows it: the page and the food card draw the same line. It asks for the drinks, the
/// days before, the usual night and the weight by itself, and looks at the clock every minute.
struct DrinkDayReader<Content: View>: View {
    var yesterday = false
    @ViewBuilder let content: (DrinkTimeline, [Drink]) -> Content
    @Environment(AppDependencies.self) private var dependencies
    @State private var kilos: Double?

    private var service: DrinksService { dependencies.drinks }
    private var key: String { yesterday ? service.yesterdayKey : service.todayKey }

    var body: some View {
        TimelineView(.everyMinute) { _ in
            let drinks = service.days[key]?.drinks ?? []
            content(timeline(drinks), drinks)
        }
        // Read again when the day turns at four.
        .task(id: service.todayKey) {
            await service.load()
            await service.loadPast()
        }
        .task(id: yesterday) { if yesterday { await service.loadDay(service.yesterdayKey) } }
        .task { _ = try? await dependencies.foodLife.loadLife() }
        .task { kilos = (try? await dependencies.members.currentMember())?.profile?.weightKg }
    }

    private func timeline(_ drinks: [Drink]) -> DrinkTimeline {
        let night = usualNight
        return DrinkTimeline(day: key, drinks: drinks, before: service.days[service.key(before: key)]?.drinks ?? [], now: service.now(), bed: night?.bed, wake: night?.wake, kilos: kilos)
    }

    /// As they told us, or as the server knows it from their questionnaire; nobody's night is guessed.
    private var usualNight: (bed: String, wake: String?)? {
        let life = dependencies.foodLife
        if let read = life.read, YourDay.told(read) {
            let weekday = YourDay.weekday(key)
            return (read.life.day(weekday: weekday).sleep, read.life.day(weekday: weekday % 7 + 1).wake)
        }
        return service.days[key]?.late.map { ($0.bedtime, nil) }
    }
}
