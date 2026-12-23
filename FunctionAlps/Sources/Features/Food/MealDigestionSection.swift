import SwiftUI

/// "Estimated digestion profile" (owner, 2026-12-23): the food day's drawing for one meal, what in it makes it slower or lighter, and what
/// the member said after similar meals. Absent while the server has no profile for the meal.
struct MealDigestionSection: View {
    let meal: MealLog
    @Environment(AppDependencies.self) private var dependencies
    @State private var profile: MealDigestionProfile?

    static let anchor = "meal.digestion"

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let profile {
                FuelHeading(MealDigestionCopy.title)
                MealDigestionCard(profile: profile, start: meal.loggedAt)
                Text(profile.partial ? MealDigestionCopy.basisPartial : MealDigestionCopy.basis)
                    .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                    .fixedSize(horizontal: false, vertical: true)
                let reasons = profile.reasons.compactMap(MealDigestionCopy.reason)
                if !reasons.isEmpty { words(reasons.joined(separator: " ")) }
                ForEach(profile.own, id: \.part) { MealOwnAnswers(own: $0) }
                if profile.asksAboutDip { words(MealDigestionCopy.dip) }
            }
        }
        .animation(.easeInOut(duration: 0.4), value: profile)
        .id(Self.anchor)
        .task(id: meal) { profile = await dependencies.meals.digestion(mealId: meal.id) }
    }

    private func words(_ text: String) -> some View {
        Text(text).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
            .lineSpacing(4).fixedSize(horizontal: false, vertical: true)
    }
}

struct MealDigestionCard: View {
    let profile: MealDigestionProfile
    let start: Date
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 34

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(MealDigestionCopy.hours(profile)).font(.system(size: size, weight: .light)).tracking(-0.6).monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
            MealDigestionDrawing(digestion: drawing).frame(height: 224).padding(.horizontal, -20)
            legend.padding(.top, 14)
        }
        .fuelGroundCard(.foodDay, padding: 20, radius: 36)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(MealDigestionCopy.title): \(MealDigestionCopy.hours(profile))")
    }

    private var drawing: MealDigestion {
        let clock = Calendar.current.dateComponents([.hour, .minute], from: start)
        let grams = profile.grams
        return MealDigestion(start: Double(clock.hour ?? 12) + Double(clock.minute ?? 0) / 60, drawnMinutes: profile.drawnMinutes, stepMinutes: profile.stepMinutes,
                             digestion: profile.digestion, protein: profile.protein, carbs: profile.carbs, fat: profile.fat, grams: (grams.protein, grams.carbs, grams.fat))
    }

    private var legend: some View {
        FlowLayout(spacing: 9) {
            key(FoodDayInk.meal, String(localized: "meal.digestion.meal", defaultValue: "Meal"))
            key(FoodDayInk.digestion, SignalText.title(.digestion))
            key(FoodDayInk.protein, String(localized: "macros.protein", defaultValue: "Protein"))
            key(FoodDayInk.carbs, String(localized: "macros.carbs", defaultValue: "Carbs"))
            key(FoodDayInk.fat, String(localized: "macros.fats", defaultValue: "Fats"))
        }
    }

    private func key(_ colour: FoodDayInk.RGB, _ word: String) -> some View {
        HStack(spacing: 5) {
            Capsule().fill(FoodDayInk.color(colour)).frame(width: 12, height: 3)
            Text(word).font(FATypography.sans(12, relativeTo: .caption))
        }
    }
}

/// Their own answers, counted: one dot per meal while they can be counted at a glance, then the sentence alone.
private struct MealOwnAnswers: View {
    let own: MealDigestionProfile.Own

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            if own.of <= 7 {
                HStack(spacing: 5) { ForEach(0..<own.of, id: \.self) { dot(filled: $0 < own.times) } }.accessibilityHidden(true)
            }
            Text(MealDigestionCopy.own(own)).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(HomeTheme.day.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func dot(filled: Bool) -> some View {
        if filled {
            Circle().fill(LinearGradient(colors: [Color(hex: 0x4FAE6A), Color(hex: 0x1F6A4C)], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 15, height: 15)
        } else {
            Circle().strokeBorder(HomeTheme.day.muted, lineWidth: 1.5).frame(width: 15, height: 15)
        }
    }
}
