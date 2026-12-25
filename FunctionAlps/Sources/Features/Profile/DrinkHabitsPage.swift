import SwiftUI

/// "What I drink", from Profile: alcohol and caffeine, each with two choices, and quietly where the present answer comes from.
struct DrinkHabitsPage: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var saving = false

    private var service: DrinksService { dependencies.drinks }

    var body: some View {
        let habits = service.habits
        QuietPage {
            QuietTop(title: String(localized: "drinks.habits.title", defaultValue: "What I drink"), backLabel: String(localized: "tab.profile", defaultValue: "Profile"),
                     intro: String(localized: "drinks.habits.intro", defaultValue: "What you don't drink is not offered to you. Something you add all the same is shown as any other drink."))
            VStack(alignment: .leading, spacing: 30) {
                question(DrinkWords.group(.alcohol), habits.alcohol, habits.alcoholFrom, yes: String(localized: "drinks.alcohol.yes", defaultValue: "I drink alcohol"), no: DrinkWords.noAlcohol) { await service.say(alcohol: $0) }
                question(String(localized: "drinks.caffeine", defaultValue: "Caffeine"), habits.caffeine, habits.caffeineFrom, yes: String(localized: "drinks.caffeine.yes", defaultValue: "I take caffeine"),
                         no: String(localized: "drinks.caffeine.no", defaultValue: "I don't take caffeine")) { await service.say(caffeine: $0) }
                if let message = service.message { PlanWarning(text: message) }
            }
            .padding(.top, 28)
        }
        .task { await service.loadHabits() }
    }

    private func question(_ title: String, _ answer: DrinkHabits.Answer?, _ from: DrinkHabits.Source?, yes: String, no: String, say: @escaping (DrinkHabits.Answer) async -> Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            FuelHeading(title)
            FuelFlow {
                FuelChip(title: yes, on: answer == .drinks) { choose(.drinks, say) }
                FuelChip(title: no, on: answer == DrinkHabits.Answer.none) { choose(.none, say) }
            }
            .disabled(saving)
            Text(origin(answer, from)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func choose(_ answer: DrinkHabits.Answer, _ say: @escaping (DrinkHabits.Answer) async -> Bool) {
        saving = true
        Task {
            _ = await say(answer)
            saving = false
        }
    }

    private func origin(_ answer: DrinkHabits.Answer?, _ from: DrinkHabits.Source?) -> String {
        guard answer != nil, let from else { return String(localized: "drinks.habits.unknown", defaultValue: "Not said yet") }
        return switch from {
        case .member: String(localized: "drinks.habits.member", defaultValue: "You told us")
        case .practice: String(localized: "drinks.habits.practice", defaultValue: "From your practice")
        case .questionnaire: String(localized: "drinks.habits.questionnaire", defaultValue: "From your questionnaire")
        }
    }
}
