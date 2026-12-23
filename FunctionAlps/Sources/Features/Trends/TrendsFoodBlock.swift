import SwiftUI

/// What the member ate and how it sat, newest first: the Food tab's own meal cards (owner, 2026-12-23), made from the meals Trends already read.
struct TrendsFoodBlock: View {
    let page: TrendsEngine.Page
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.groundInk) private var ground
    /// The targets the signs and the instruments are read against. The member is kept by the app: no read of its own.
    @State private var profile: MemberProfile?
    @State private var showAll = false

    private static let firstMeals = 4

    var body: some View {
        let plates: [TrendsEngine.FoodMeal] = page.food.flatMap { Array($0.meals.reversed()) }
        let meals: [MealLog] = plates.compactMap(\.log)
        let felt = Self.words(plates)
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "trends.food.title", defaultValue: "What you ate, and how you felt"))
            if meals.isEmpty {
                Text(String(localized: "trends.food.empty", defaultValue: "No meals logged in this period yet."))
                    .font(FATypography.sans(14, relativeTo: .callout)).foregroundStyle(ground.muted)
                    .groundShade().padding(.horizontal, ground.inset)
            }
            MealCardList(meals: showAll ? meals : Array(meals.prefix(Self.firstMeals)), profile: profile, today: page.today, felt: { felt[$0.id] })
            if meals.count > Self.firstMeals { earlier }
        }
        .task { profile = try? await dependencies.members.currentMember().profile }
    }

    private static func words(_ plates: [TrendsEngine.FoodMeal]) -> [String: MealFeltWord] {
        var out: [String: MealFeltWord] = [:]
        for plate in plates { out[plate.id] = MealFeltWord(words: plate.words, tones: plate.tones) }
        return out
    }

    private var earlier: some View {
        TrendTextLink(title: showAll
            ? String(localized: "trends.food.fewerMeals", defaultValue: "Show fewer meals")
            : String(localized: "trends.food.moreMeals", defaultValue: "Show earlier meals"), chevron: false) { showAll.toggle() }
            .groundShade().padding(.horizontal, ground.inset)
    }
}

/// How a meal sat, in a line: the member's own words behind a dot. The word is always there, so the colour is never the only sign.
struct TrendFelt: View {
    let meal: TrendsEngine.FoodMeal

    private var tone: ReactionTone {
        for tone in [ReactionTone.strong, .mild, .positive] where meal.tones.contains(tone) { return tone }
        return .neutral
    }

    private var tint: Color {
        switch tone {
        case .positive: Color(hex: 0x37714A)
        case .mild: Color(hex: 0xD98324)
        case .strong: Color(hex: 0xD9483B)
        case .neutral: HomeTheme.day.muted.opacity(0.4)
        }
    }

    private var words: String {
        meal.words.isEmpty ? String(localized: "trends.meal.noReaction", defaultValue: "no reaction logged") : meal.words.prefix(2).joined(separator: ", ")
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Circle().fill(tint).frame(width: 8, height: 8).accessibilityHidden(true)
            Text(words).font(FATypography.sans(13, relativeTo: .footnote))
                .foregroundStyle(HomeTheme.day.ink2)
                .multilineTextAlignment(.leading)
                .lineLimit(2).minimumScaleFactor(0.8)
        }
    }
}
