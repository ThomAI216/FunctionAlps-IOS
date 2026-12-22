import SwiftUI

/// The member's day as the 24 hour dial.
struct CoachDayCard: View {
    let card: CoachDay
    @Environment(AppRouter.self) private var router

    private var dial: DialDay? {
        if let day = card.day { return DialDay(day) }
        return card.usual.map { DialDay($0) }
    }

    private var meals: [(slot: LifeMeal.Slot, at: String)] {
        if let day = card.day { return day.meals.map { (slot: $0.slot, at: $0.at) } }
        return (card.usual?.meals ?? []).map { (slot: $0.slot, at: $0.at) }
    }

    var body: some View {
        if let dial {
            CoachColourCard(look: .night) { router.push(.foodLife(.day)) } content: {
                VStack(alignment: .leading, spacing: 14) {
                    CoachCardTitle(text: String(localized: "coach.card.day", defaultValue: "Your 24 hours"))
                    // Under 200 points the dial is a still picture, so the card keeps its one tap.
                    DayDial(day: dial, size: 180)
                        .allowsHitTesting(false)
                        .frame(maxWidth: .infinity)
                    VStack(spacing: 6) {
                        ForEach(Array(meals.enumerated()), id: \.offset) { _, meal in
                            CoachCardLine(name: DayWords.meal(meal.slot), detail: meal.at)
                        }
                    }
                    // The dial already says the meals in words.
                    .accessibilityHidden(true)
                }
            }
        }
    }
}

/// The next training with the meals around it, or the way to add one.
struct CoachTrainingCard: View {
    let card: CoachTraining
    @Environment(AppRouter.self) private var router

    var body: some View {
        CoachColourCard(look: .energy) { router.push(.foodLife(.sport)) } content: {
            if let training = card.training { session(training) } else { none }
        }
    }

    private func session(_ training: LifeTraining) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(CoachCardWords.trainingDay(card)).font(FATypography.sans(14, relativeTo: .footnote)).opacity(0.85)
                CoachCardTitle(text: DayWords.training(training))
                if training.isPractice { Text(DayWords.fromPractice).font(FATypography.sans(14, relativeTo: .footnote)).opacity(0.85) }
            }
            if let before = card.before {
                CoachCardLine(name: String(localized: "coach.card.training.before", defaultValue: "Before: \(DayWords.meal(before.slot))"), detail: before.at)
            }
            CoachCardLine(name: DialWords.kind(.training), detail: training.at + " · " + DialWords.duration(training.minutes))
            if let after = card.after {
                CoachCardLine(name: String(localized: "coach.card.training.after", defaultValue: "After: \(DayWords.meal(after.slot))"), detail: after.at)
            }
        }
    }

    private var none: some View {
        VStack(alignment: .leading, spacing: 6) {
            CoachCardTitle(text: String(localized: "coach.card.training.none", defaultValue: "When do you train?"))
            Text(String(localized: "coach.card.training.add", defaultValue: "Add it to your week and your meals follow."))
                .font(FATypography.sans(15, relativeTo: .subheadline)).multilineTextAlignment(.leading)
        }
    }
}

/// A quick way to do what was asked: log a meal, or read a restaurant menu.
struct CoachQuickCard: View {
    enum Kind { case logMeal, menuScan }
    let kind: Kind
    @Environment(AppRouter.self) private var router

    var body: some View {
        CoachColourCard(look: .green, action: open) {
            VStack(alignment: .leading, spacing: 6) {
                CoachCardTitle(text: title)
                Text(detail).font(FATypography.sans(15, relativeTo: .subheadline)).multilineTextAlignment(.leading)
            }
        }
    }

    private var title: String {
        switch kind {
        case .logMeal: return String(localized: "home.logMeal", defaultValue: "Log a meal")
        case .menuScan: return String(localized: "coach.card.menu", defaultValue: "Scan the menu")
        }
    }

    private var detail: String {
        switch kind {
        case .logMeal: return String(localized: "coach.card.log.detail", defaultValue: "A photo, your voice or a few words.")
        case .menuScan: return String(localized: "coach.card.menu.detail", defaultValue: "Take a photo of it and see what suits your day.")
        }
    }

    private func open() {
        switch kind {
        case .logMeal:
            router.tab = .food
            router.foodPath = []
        case .menuScan:
            router.push(.foodLife(.menu))
        }
    }
}
